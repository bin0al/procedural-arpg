// The project the editor works on: the repository folder, opened with the File System
// Access API (Chromium), so rooms save straight into content/rooms/ and the tile sets
// come from data/tiles/ as they are on disk. Elsewhere, rooms are opened as files and
// saved as downloads.
import { decodePng, encodePng } from './png.js';
import { parseTileSet, roomFromFiles, roomRgba, serializeSidecar, sidecarPalette, sharedPalette, suggestColor } from './format.js';
import { findConnectors } from './connectors.js';

const DB_NAME = 'room-editor';

function database() {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, 1);
    request.onupgradeneeded = () => request.result.createObjectStore('handles');
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

async function remember(key, value) {
  const db = await database();
  await new Promise((resolve, reject) => {
    const tx = db.transaction('handles', 'readwrite');
    tx.objectStore('handles').put(value, key);
    tx.oncomplete = resolve;
    tx.onerror = () => reject(tx.error);
  });
}

async function recall(key) {
  const db = await database();
  return new Promise((resolve) => {
    const request = db.transaction('handles').objectStore('handles').get(key);
    request.onsuccess = () => resolve(request.result || null);
    request.onerror = () => resolve(null);
  });
}

async function child(dir, path, kind) {
  let handle = dir;
  const parts = path.split('/');
  for (let i = 0; i < parts.length; i++) {
    const last = i === parts.length - 1;
    handle = last && kind === 'file' ? await handle.getFileHandle(parts[i]) : await handle.getDirectoryHandle(parts[i]);
  }
  return handle;
}

async function readText(dir, name) {
  return (await (await dir.getFileHandle(name)).getFile()).text();
}

async function readBytes(dir, name) {
  return new Uint8Array(await (await (await dir.getFileHandle(name)).getFile()).arrayBuffer());
}

async function write(dir, name, data) {
  const file = await dir.getFileHandle(name, { create: true });
  const stream = await file.createWritable();
  await stream.write(data);
  await stream.close();
}

function download(name, data, type) {
  const url = URL.createObjectURL(new Blob([data], { type }));
  const link = Object.assign(document.createElement('a'), { href: url, download: name });
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

export class Project {
  constructor() {
    /** 'folder' (File System Access) or 'files' (opened files, saved as downloads). */
    this.mode = null;
    this.name = '';
    this.root = null;
    this.tileSets = [];
    /** Tile ID -> tile, and its position in the registry. */
    this.tiles = new Map();
    this.tileOrder = new Map();
    /** Set name -> room names, sorted. */
    this.rooms = new Map();
    /** Room ID -> {sidecar text, png bytes} as last read or saved. */
    this.files = new Map();
    /** Colours chosen this session for tiles no room used yet: "set|tile|connector" -> colour. */
    this.chosen = new Map();
    this._connectorCache = new Map();
  }

  static get canOpenFolders() {
    return typeof window !== 'undefined' && 'showDirectoryPicker' in window;
  }

  static async lastFolder() {
    try {
      return await recall('project');
    } catch {
      return null;
    }
  }

  /** Opens the repository folder (a handle from the picker or from lastFolder()). */
  async openFolder(handle) {
    if ((await handle.queryPermission({ mode: 'readwrite' })) !== 'granted') {
      if ((await handle.requestPermission({ mode: 'readwrite' })) !== 'granted') throw new Error('The editor needs permission to read and write that folder.');
    }
    let tilesDir, roomsDir;
    try {
      tilesDir = await child(handle, 'data/tiles', 'dir');
      roomsDir = await child(handle, 'content/rooms', 'dir');
    } catch {
      throw new Error(`"${handle.name}" has no data/tiles and content/rooms: pick the repository's top folder.`);
    }
    this.mode = 'folder';
    this.name = handle.name;
    this.root = handle;
    this._tilesDir = tilesDir;
    this._roomsDir = roomsDir;
    await this.reload();
    remember('project', handle).catch(() => {});
  }

  /** Opens loose files instead: tile set JSONs plus room PNGs and sidecars. */
  async openFiles(fileList) {
    this.mode = 'files';
    this.name = 'opened files';
    this.files.clear();
    this.rooms.clear();
    const texts = [];
    const pngs = new Map();
    for (const file of fileList) {
      if (file.name.endsWith('.png')) pngs.set(file.name.slice(0, -4), new Uint8Array(await file.arrayBuffer()));
      else if (file.name.endsWith('.json')) texts.push([file.name, await file.text()]);
    }
    const tileSets = [];
    const sidecars = new Map();
    for (const [name, text] of texts) {
      let data = null;
      try {
        data = JSON.parse(text);
      } catch {
        /* Not ours to judge here. */
      }
      if (data && data.tiles && data.set) tileSets.push(parseTileSet(name, text));
      else sidecars.set(name.slice(0, -5), text);
    }
    this._setTileSets(tileSets);
    const set = tileSets[0]?.name || 'rooms';
    const names = [...new Set([...pngs.keys(), ...sidecars.keys()])].sort();
    this.rooms.set(set, names);
    for (const name of names) this.files.set(`${set}/${name}`, { sidecar: sidecars.get(name) ?? null, png: pngs.get(name) ?? null });
  }

  /** Reads the tile sets and the room list again (folder mode). */
  async reload() {
    const tileSets = [];
    for await (const [name, entry] of this._tilesDir.entries()) {
      if (entry.kind === 'file' && name.endsWith('.json')) tileSets.push(parseTileSet(name, await readText(this._tilesDir, name)));
    }
    tileSets.sort((a, b) => (a.file < b.file ? -1 : 1));
    this._setTileSets(tileSets);
    this.rooms.clear();
    this.files.clear();
    for await (const [set, dir] of this._roomsDir.entries()) {
      if (dir.kind !== 'directory') continue;
      const names = new Set();
      for await (const [file, entry] of dir.entries()) {
        if (entry.kind === 'file' && /\.(png|json)$/.test(file)) names.add(file.replace(/\.(png|json)$/, ''));
      }
      this.rooms.set(set, [...names].sort());
      for (const name of names) {
        let sidecar = null;
        try {
          sidecar = await readText(dir, name + '.json');
        } catch {
          /* A PNG without a sidecar: the validator says so. */
        }
        this.files.set(`${set}/${name}`, { sidecar, png: null });
      }
    }
    this.rooms = new Map([...this.rooms.entries()].sort((a, b) => (a[0] < b[0] ? -1 : 1)));
    this._connectorCache.clear();
  }

  _setTileSets(tileSets) {
    this.tileSets = tileSets;
    this.tiles.clear();
    this.tileOrder.clear();
    for (const set of tileSets) {
      for (const tile of set.tiles) {
        this.tileOrder.set(tile.id, this.tiles.size);
        this.tiles.set(tile.id, { ...tile, set: set.name });
      }
    }
  }

  get sets() {
    return [...this.rooms.keys()];
  }

  async _pngBytes(set, name) {
    const files = this.files.get(`${set}/${name}`);
    if (files?.png) return files.png;
    if (this.mode !== 'folder') return null;
    try {
      const bytes = await readBytes(await this._roomsDir.getDirectoryHandle(set), name + '.png');
      if (files) files.png = bytes;
      return bytes;
    } catch {
      return null;
    }
  }

  async loadRoom(set, name) {
    const png = await this._pngBytes(set, name);
    if (!png) throw new Error(`${set}/${name}.png is missing.`);
    const sidecar = this.files.get(`${set}/${name}`)?.sidecar ?? null;
    return roomFromFiles(name, set, await decodePng(png), sidecar);
  }

  /** "tile|connector" -> colour, as the set's rooms use them. */
  shared(set) {
    const texts = [];
    for (const name of this.rooms.get(set) || []) {
      const text = this.files.get(`${set}/${name}`)?.sidecar;
      if (text) texts.push(text);
    }
    return sharedPalette(texts);
  }

  /** The colour to paint `tile` with in `room`: the room's own, the set's, or a new one. */
  colorFor(room, tileId, connector) {
    const own = room.entries.find((e) => e.tile === tileId && e.connector === connector);
    if (own) return own.color;
    const shared = this.shared(room.set);
    const key = `${tileId}|${connector}`;
    if (shared.has(key)) return shared.get(key);
    const chosen = `${room.set}|${key}`;
    if (!this.chosen.has(chosen)) {
      const taken = new Set([...shared.values(), ...room.entries.map((e) => e.color), ...this.chosen.values()]);
      this.chosen.set(chosen, suggestColor(this.tiles.get(tileId) || { id: tileId, color: null }, connector, taken));
    }
    return this.chosen.get(chosen);
  }

  /** The PNG and sidecar a room saves as. */
  async encode(room) {
    const shared = this.shared(room.set);
    for (const [key, color] of this.chosen) {
      const [set, tile, connector] = key.split('|');
      if (set === room.set && !shared.has(`${tile}|${connector}`)) shared.set(`${tile}|${connector}`, color);
    }
    const palette = sidecarPalette(room, shared, this.tileOrder);
    return { png: await encodePng(room.width, room.height, roomRgba(room)), sidecar: serializeSidecar(room, palette) };
  }

  async save(room) {
    const { png, sidecar } = await this.encode(room);
    if (this.mode === 'folder') {
      let dir;
      try {
        dir = await this._roomsDir.getDirectoryHandle(room.set, { create: true });
      } catch (error) {
        throw new Error(`Can't open content/rooms/${room.set}: ${error.message}`);
      }
      await write(dir, room.name + '.png', png);
      await write(dir, room.name + '.json', sidecar);
    } else {
      download(room.name + '.png', png, 'image/png');
      download(room.name + '.json', sidecar, 'application/json');
    }
    this.files.set(room.id, { sidecar, png });
    const names = this.rooms.get(room.set) || [];
    if (!names.includes(room.name)) this.rooms.set(room.set, [...names, room.name].sort());
    this._connectorCache.delete(room.id);
  }

  exists(set, name) {
    return (this.rooms.get(set) || []).includes(name);
  }

  /** Every other room's connectors in `set`, for finding partners. */
  async connectorsOf(set, except) {
    const out = [];
    for (const name of this.rooms.get(set) || []) {
      const id = `${set}/${name}`;
      if (id === except) continue;
      if (!this._connectorCache.has(id)) {
        try {
          this._connectorCache.set(id, findConnectors(await this.loadRoom(set, name)));
        } catch {
          this._connectorCache.set(id, []);
        }
      }
      out.push({ room: name, connectors: this._connectorCache.get(id) });
    }
    return out;
  }
}
