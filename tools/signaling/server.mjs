// WebRTC signaling server for browser online play (Q7), written for the E2 transport
// spike. It never carries game traffic: it only introduces peers. A host opens a lobby
// and gets a code; joiners send the code and are given a peer id. Offers, answers and
// ICE candidates are then relayed between the host and each joiner (star topology,
// matching Godot's WebRTCMultiplayerPeer client/server mode).
//
// Protocol (JSON text frames):
//   client -> server  {type:"host", lobby?}            -> {type:"hosted", lobby, id:1}
//   client -> server  {type:"join", lobby}             -> {type:"joined", lobby, id}
//                                                        host gets {type:"peer_joined", id}
//   client -> server  {type:"offer"|"answer"|"candidate", to, ...}
//                                                     -> target gets the same with `from`
//   server -> host    {type:"peer_left", id}
//   server -> joiner  {type:"lobby_closed"} when the host leaves
//   server -> client  {type:"error", message}
//
// Usage: node server.mjs [--port=24600] [--host=127.0.0.1] [--quiet]
// GET / answers with a small JSON status, for health checks.

import http from "node:http";
import { randomInt } from "node:crypto";
import { pathToFileURL } from "node:url";
import { WebSocketServer } from "ws";

const HOST_ID = 1;
const MAX_PEER_ID = 2 ** 31 - 1;
const MAX_PEERS_PER_LOBBY = 16;
const MAX_MESSAGE_BYTES = 64 * 1024;
const HEARTBEAT_MS = 30_000;
// No 0/O or 1/I, so codes survive being read aloud.
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const CODE_LENGTH = 6;
const RELAYED = new Set(["offer", "answer", "candidate"]);

/**
 * Starts a signaling server. Resolves once it is listening.
 * @param {{port?: number, host?: string, log?: (line: string) => void}} options
 */
export function startSignalingServer({ port = 24600, host = "127.0.0.1", log = () => {} } = {}) {
  /** @type {Map<string, {code: string, members: Map<number, import("ws").WebSocket>}>} */
  const lobbies = new Map();
  const stats = { connections: 0, messages: 0, bytesIn: 0, bytesOut: 0 };

  const httpServer = http.createServer((req, res) => {
    let peers = 0;
    for (const lobby of lobbies.values()) peers += lobby.members.size;
    res.writeHead(200, { "content-type": "application/json" });
    res.end(JSON.stringify({ lobbies: lobbies.size, peers, ...stats }));
  });
  const wss = new WebSocketServer({ server: httpServer, maxPayload: MAX_MESSAGE_BYTES });

  function send(ws, message) {
    const text = JSON.stringify(message);
    stats.bytesOut += Buffer.byteLength(text);
    ws.send(text);
  }

  function newCode() {
    for (;;) {
      let code = "";
      for (let i = 0; i < CODE_LENGTH; i++) code += CODE_ALPHABET[randomInt(CODE_ALPHABET.length)];
      if (!lobbies.has(code)) return code;
    }
  }

  function newPeerId(lobby) {
    for (;;) {
      const id = randomInt(2, MAX_PEER_ID + 1);
      if (!lobby.members.has(id)) return id;
    }
  }

  function leave(ws) {
    const lobby = ws.lobby;
    if (!lobby) return;
    ws.lobby = null;
    lobby.members.delete(ws.peerId);
    if (ws.peerId === HOST_ID) {
      lobbies.delete(lobby.code);
      for (const member of lobby.members.values()) {
        member.lobby = null;
        send(member, { type: "lobby_closed" });
        member.close(1000, "lobby closed");
      }
      log(`lobby ${lobby.code} closed`);
    } else {
      const hostWs = lobby.members.get(HOST_ID);
      if (hostWs) send(hostWs, { type: "peer_left", id: ws.peerId });
      log(`lobby ${lobby.code}: peer ${ws.peerId} left`);
    }
  }

  function handle(ws, message) {
    if (message.type === "host") {
      if (ws.lobby) return send(ws, { type: "error", message: "already in a lobby" });
      let code = typeof message.lobby === "string" && message.lobby !== "" ? message.lobby.toUpperCase() : newCode();
      if (lobbies.has(code)) return send(ws, { type: "error", message: `lobby ${code} already exists` });
      const lobby = { code, members: new Map([[HOST_ID, ws]]) };
      lobbies.set(code, lobby);
      ws.lobby = lobby;
      ws.peerId = HOST_ID;
      log(`lobby ${code} opened`);
      return send(ws, { type: "hosted", lobby: code, id: HOST_ID });
    }
    if (message.type === "join") {
      if (ws.lobby) return send(ws, { type: "error", message: "already in a lobby" });
      const lobby = lobbies.get(String(message.lobby ?? "").toUpperCase());
      if (!lobby) return send(ws, { type: "error", message: `no lobby ${message.lobby}` });
      if (lobby.members.size >= MAX_PEERS_PER_LOBBY) return send(ws, { type: "error", message: "lobby is full" });
      const id = newPeerId(lobby);
      lobby.members.set(id, ws);
      ws.lobby = lobby;
      ws.peerId = id;
      log(`lobby ${lobby.code}: peer ${id} joined`);
      send(ws, { type: "joined", lobby: lobby.code, id });
      return send(lobby.members.get(HOST_ID), { type: "peer_joined", id });
    }
    if (RELAYED.has(message.type)) {
      if (!ws.lobby) return send(ws, { type: "error", message: "not in a lobby" });
      // Star topology: joiners only talk to the host; the host talks to anyone.
      const to = Number(message.to);
      if (ws.peerId !== HOST_ID && to !== HOST_ID) return send(ws, { type: "error", message: "joiners can only signal the host" });
      const target = ws.lobby.members.get(to);
      if (!target) return send(ws, { type: "error", message: `no peer ${to}` });
      const { to: _to, ...rest } = message;
      return send(target, { ...rest, from: ws.peerId });
    }
    send(ws, { type: "error", message: `unknown message type ${message.type}` });
  }

  wss.on("connection", (ws) => {
    stats.connections++;
    ws.lobby = null;
    ws.peerId = 0;
    ws.alive = true;
    ws.on("pong", () => { ws.alive = true; });
    ws.on("message", (data, isBinary) => {
      stats.messages++;
      stats.bytesIn += data.length;
      let message;
      try {
        message = JSON.parse(isBinary ? "" : data.toString());
      } catch {
        return send(ws, { type: "error", message: "messages are JSON text" });
      }
      if (message === null || typeof message !== "object") {
        return send(ws, { type: "error", message: "messages are JSON objects" });
      }
      handle(ws, message);
    });
    ws.on("close", () => leave(ws));
    ws.on("error", () => leave(ws));
  });

  // Drops connections that stopped answering pings (a browser tab that was killed).
  const heartbeat = setInterval(() => {
    for (const ws of wss.clients) {
      if (!ws.alive) {
        ws.terminate();
        continue;
      }
      ws.alive = false;
      ws.ping();
    }
  }, HEARTBEAT_MS);

  return new Promise((resolve, reject) => {
    httpServer.once("error", reject);
    httpServer.listen(port, host, () => {
      const address = httpServer.address();
      resolve({
        port: address.port,
        stats,
        close() {
          clearInterval(heartbeat);
          for (const ws of wss.clients) ws.terminate();
          wss.close();
          return new Promise((done) => httpServer.close(() => done()));
        },
      });
    });
  });
}

function parseArgs(argv) {
  const args = {};
  for (const arg of argv) {
    const match = /^--([^=]+)(?:=(.*))?$/.exec(arg);
    if (match) args[match[1]] = match[2] ?? "true";
  }
  return args;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const args = parseArgs(process.argv.slice(2));
  const quiet = args.quiet === "true";
  const log = (line) => { if (!quiet) console.log(`${new Date().toISOString()} ${line}`); };
  const server = await startSignalingServer({
    port: Number(args.port ?? 24600),
    host: args.host ?? "127.0.0.1",
    log,
  });
  console.log(`signaling on ws://${args.host ?? "127.0.0.1"}:${server.port}`);
  const shutdown = async () => {
    console.log(`stats ${JSON.stringify(server.stats)}`);
    await server.close();
    process.exit(0);
  };
  process.on("SIGINT", shutdown);
  process.on("SIGTERM", shutdown);
}
