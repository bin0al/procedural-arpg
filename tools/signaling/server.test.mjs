// Run with `npm test` (node --test). Uses Node's built-in WebSocket client (Node 22+).
import { test } from "node:test";
import assert from "node:assert/strict";
import { startSignalingServer } from "./server.mjs";

/** A client that queues incoming messages so tests can await them in order. */
async function connect(port) {
  const ws = new WebSocket(`ws://127.0.0.1:${port}`);
  const inbox = [];
  const waiters = [];
  ws.addEventListener("message", (event) => {
    const message = JSON.parse(event.data);
    const waiter = waiters.shift();
    if (waiter) waiter(message);
    else inbox.push(message);
  });
  await new Promise((resolve, reject) => {
    ws.addEventListener("open", resolve, { once: true });
    ws.addEventListener("error", reject, { once: true });
  });
  return {
    ws,
    send: (message) => ws.send(JSON.stringify(message)),
    next: () => (inbox.length > 0 ? Promise.resolve(inbox.shift()) : new Promise((resolve) => waiters.push(resolve))),
    closed: () => new Promise((resolve) => ws.addEventListener("close", resolve, { once: true })),
  };
}

test("host, join, relay and close", async () => {
  const server = await startSignalingServer({ port: 0 });
  try {
    const host = await connect(server.port);
    host.send({ type: "host" });
    const hosted = await host.next();
    assert.equal(hosted.type, "hosted");
    assert.equal(hosted.id, 1);
    assert.match(hosted.lobby, /^[A-Z2-9]{6}$/);

    const a = await connect(server.port);
    a.send({ type: "join", lobby: hosted.lobby.toLowerCase() });
    const joined = await a.next();
    assert.equal(joined.type, "joined");
    assert.ok(joined.id >= 2);
    assert.deepEqual(await host.next(), { type: "peer_joined", id: joined.id });

    host.send({ type: "offer", to: joined.id, sdp: "v=0" });
    assert.deepEqual(await a.next(), { type: "offer", sdp: "v=0", from: 1 });
    a.send({ type: "candidate", to: 1, media: "0", index: 0, name: "candidate:1" });
    assert.deepEqual(await host.next(), { type: "candidate", media: "0", index: 0, name: "candidate:1", from: joined.id });

    const b = await connect(server.port);
    b.send({ type: "join", lobby: hosted.lobby });
    const joinedB = await b.next();
    await host.next();
    b.send({ type: "offer", to: joined.id, sdp: "x" });
    assert.equal((await b.next()).type, "error", "joiners can't signal each other");

    b.ws.close();
    assert.deepEqual(await host.next(), { type: "peer_left", id: joinedB.id });

    const aClosed = a.closed();
    host.ws.close();
    assert.deepEqual(await a.next(), { type: "lobby_closed" });
    await aClosed;
  } finally {
    await server.close();
  }
});

test("rejects unknown lobbies and duplicate codes", async () => {
  const server = await startSignalingServer({ port: 0 });
  try {
    const host = await connect(server.port);
    host.send({ type: "host", lobby: "TEST" });
    assert.equal((await host.next()).lobby, "TEST");
    const other = await connect(server.port);
    other.send({ type: "host", lobby: "test" });
    assert.equal((await other.next()).type, "error");
    other.send({ type: "join", lobby: "NOPE" });
    assert.equal((await other.next()).type, "error");
    other.send({ type: "nonsense" });
    assert.equal((await other.next()).type, "error");
    host.ws.close();
    other.ws.close();
  } finally {
    await server.close();
  }
});
