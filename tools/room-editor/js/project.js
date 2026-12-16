// The rooms the editor works on. A folder opened with the File System Access API
// (Chromium) saves rooms straight back into it; elsewhere a folder is read through a
// directory <input> and saving downloads the files. The folder can be the repository,
// its content/rooms, or one set's folder such as content/rooms/forest. Tile sets come
// from data/tiles when the folder has it, else from the copy deployed with the editor.
import { decodePng, encodePng, encodeGreyPng } from './png.js';
import { parseTileSet, roomFromFiles, roomRgba, setHeightsFromImage, heightGrey, serializeSidecar, sidecarPalette, sharedPalette, suggestColor } from './format.js';
import { findConnectors } from './connectors.js';

const DB_NAME = 'room-editor';
const ROOM_FILE = /\.(png|json)$/;
/** A room's optional height layer (docs/systems/room-format.md), kept beside it. */
const HEIGHT_FILE = /\.height\.png$/;
const isRoomFile = (name) => ROOM_FILE.test(name) && !HEIGHT_FILE.test(name);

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

async function subfolder(dir, path) {
  try {
    let handle = dir;
    for (const part of path.split('/')) handle = await handle.getDirectoryHandle(part);
    return handle;
  } catch {
    return null;
  }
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

/** The tile sets deployed with the editor (tiles/, from data/tiles at the last push). */
async function deployedTileSets() {
  const response = await fetch('tiles/index.json', { cache: 'no-cache' });
  if (!response.ok) throw new Error("The folder has no data/tiles, and the editor's own copy of the tile sets is missing.");
  const files = await response.json();
  return Promise.all(files.map(async (file) => parseTileSet(file, await (await fetch(`tiles/${file}`, { cache: 'no-cache' })).text())));
}

export class Project {
  constructor() {
    /** 'folder' (File System Access: saves in place) or 'files' (read-only: saving downloads). */
    this.mode = null;
    this.name = '';
    /** 'project' (data/tiles in the opened folder) or 'deployed'. */
    this.tilesFrom = null;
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
    this._cache = new Map();
    this._setDirs = new Map();
    this._roomsDir = null;
    this._setDir = null;
    this._tilesDir = null;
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

  /** Opens a folder from the picker or from lastFolder(). */
  async openFolder(handle) {
    if ((await handle.queryPermission({ mode: 'readwrite' })) !== 'granted') {
      if ((await handle.requestPermission({ mode: 'readwrite' })) !== 'granted') throw new Error('The editor needs permission to read and write that folder.');
    }
    const tilesDir = await subfolder(handle, 'data/tiles');
    let roomsDir = await subfolder(handle, 'content/rooms');
    let setDir = null;
    if (!roomsDir) {
      let hasRooms = false, hasFolders = false;
      for await (const [name, entry] of handle.entries()) {
        if (entry.kind === 'file' && isRoomFile(name)) hasRooms = true;
        else if (entry.kind === 'directory') hasFolders = true;
      }
      if (hasRooms) setDir = handle;
      else if (hasFolders && handle.name === 'rooms') roomsDir = handle;
      else throw new Error(`"${handle.name}" holds no rooms: pick the repository, content/rooms, or a set's folder such as content/rooms/forest.`);
    }
    this.mode = 'folder';
    this.name = handle.name;
    this._tilesDir = tilesDir;
    this._roomsDir = roomsDir;
    this._setDir = setDir;
    await this.reload();
    remember('project', handle).catch(() => {});
  }

  /** Opens a folder picked with <input type=file webkitdirectory> (read-only). */
  async openFileList(fileList) {
    const files = [...fileList].map((file) => ({ file, parts: (file.webkitRelativePath || file.name).split('/') }));
    const contentAt = (parts) => parts.findIndex((p, i) => p === 'content' && parts[i + 1] === 'rooms');
    const isTileSet = (parts) => parts.length >= 3 && parts.at(-3) === 'data' && parts.at(-2) === 'tiles' && parts.at(-1).endsWith('.json');
    const inRepo = files.some(({ parts }) => contentAt(parts) >= 0);
    const tiles = files.filter(({ parts }) => isTileSet(parts));
    const inRooms = (parts) => {
      if (!inRepo) return true;
      const at = contentAt(parts);
      return at >= 0 && parts.length === at + 4;
    };
    const rooms = files.filter(({ parts }) => isRoomFile(parts.at(-1)) && !isTileSet(parts) && inRooms(parts));
    const heights = files.filter(({ parts }) => HEIGHT_FILE.test(parts.at(-1)) && inRooms(parts));
    if (!rooms.length) throw new Error("That folder holds no rooms: pick the repository, content/rooms, or a set's folder such as content/rooms/forest.");
    this.mode = 'files';
    this.name = files[0].parts[0];
    this.files.clear();
    this.rooms.clear();
    this._cache.clear();
    if (tiles.length) {
      this._setTileSets(await Promise.all(tiles.map(async ({ file }) => parseTileSet(file.name, await file.text()))), 'project');
    } else {
      this._setTileSets(await deployedTileSets(), 'deployed');
    }
    const sets = new Map();
    for (const { file, parts } of rooms) {
      const set = parts.length > 1 ? parts.at(-2) : 'rooms';
      const name = file.name.replace(ROOM_FILE, '');
      if (!sets.has(set)) sets.set(set, new Set());
      sets.get(set).add(name);
      const id = `${set}/${name}`;
      const entry = this.files.get(id) || { sidecar: null, png: null };
      if (file.name.endsWith('.png')) entry.png = new Uint8Array(await file.arrayBuffer());
      else entry.sidecar = await file.text();
      this.files.set(id, entry);
    }
    for (const { file, parts } of heights) {
      const entry = this.files.get(`${parts.length > 1 ? parts.at(-2) : 'rooms'}/${file.name.replace(HEIGHT_FILE, '')}`);
      if (entry) entry.height = new Uint8Array(await file.arrayBuffer());
    }
    for (const [set, names] of [...sets.entries()].sort((a, b) => (a[0] < b[0] ? -1 : 1))) this.rooms.set(set, [...names].sort());
  }

  /** Reads the tile sets and the room list again (folder mode). */
  async reload() {
    if (this._tilesDir) {
      const tileSets = [];
      for await (const [name, entry] of this._tilesDir.entries()) {
        if (entry.kind === 'file' && name.endsWith('.json')) tileSets.push(parseTileSet(name, await readText(this._tilesDir, name)));
      }
      this._setTileSets(tileSets, 'project');
    } else {
      this._setTileSets(await deployedTileSets(), 'deployed');
    }
    this._setDirs.clear();
    if (this._roomsDir) {
      for await (const [set, dir] of this._roomsDir.entries()) if (dir.kind === 'directory') this._setDirs.set(set, dir);
    } else {
      this._setDirs.set(this._setDir.name, this._setDir);
    }
    this.rooms.clear();
    this.files.clear();
    this._cache.clear();
    for (const [set, dir] of [...this._setDirs.entries()].sort((a, b) => (a[0] < b[0] ? -1 : 1))) {
      const names = new Set();
      for await (const [file, entry] of dir.entries()) {
        if (entry.kind === 'file' && isRoomFile(file)) names.add(file.replace(ROOM_FILE, ''));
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
  }

  _setTileSets(tileSets, from) {
    tileSets.sort((a, b) => (a.file < b.file ? -1 : 1));
    this.tileSets = tileSets;
    this.tilesFrom = from;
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

  /** Sets a new room can go in: with one set's folder open, only that one. */
  get newRoomSets() {
    if (this.mode === 'folder' && this._setDir) return this.sets;
    return [...new Set([...this.tileSets.map((s) => s.name), ...this.sets])].sort();
  }

  async _pngBytes(set, name) {
    const files = this.files.get(`${set}/${name}`);
    if (files?.png) return files.png;
    const dir = this._setDirs.get(set);
    if (this.mode !== 'folder' || !dir) return null;
    try {
      const bytes = await readBytes(dir, name + '.png');
      if (files) files.png = bytes;
      return bytes;
    } catch {
      return null;
    }
  }

  /** The room's height layer PNG bytes as on disk, or null if it has none. */
  async heightLayer(set, name) {
    const files = this.files.get(`${set}/${name}`);
    if (files && 'height' in files) return files.height;
    const dir = this._setDirs.get(set);
    if (this.mode !== 'folder' || !dir) return null;
    let bytes = null;
    try {
      bytes = await readBytes(dir, name + '.height.png');
    } catch {
      /* No layer: the room is flat. */
    }
    if (files) files.height = bytes;
    return bytes;
  }

  /**
   * Loads a room with its height layer, if it has one. `room.savedHeights` remembers the
   * layer as on disk (grey levels, or null), so saving leaves an unchanged layer alone.
   */
  async loadRoom(set, name) {
    const png = await this._pngBytes(set, name);
    if (!png) throw new Error(`${set}/${name}.png is missing.`);
    const sidecar = this.files.get(`${set}/${name}`)?.sidecar ?? null;
    const room = roomFromFiles(name, set, await decodePng(png), sidecar);
    const height = await this.heightLayer(set, name);
    room.savedHeights = null;
    if (height) {
      try {
        const clean = setHeightsFromImage(room, await decodePng(height));
        // A layer that didn't read cleanly counts as changed, so saving rewrites it.
        room.savedHeights = clean ? heightGrey(room) : new Uint8Array(0);
      } catch (error) {
        room.notices.push(`The height layer can't be read (${error.message}): the room shows flat, and saving without adding a layer leaves the file alone.`);
        room.savedHeights = undefined;
      }
    }
    return room;
  }

  /** Whether saving would write or remove the room's height layer. */
  heightsChanged(room) {
    if (room.savedHeights === undefined) return room.heights !== null;
    if (!room.heights) return room.savedHeights !== null;
    if (!room.savedHeights) return true;
    const grey = heightGrey(room);
    return grey.length !== room.savedHeights.length || grey.some((v, i) => v !== room.savedHeights[i]);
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

  /** The PNG and sidecar a room saves as, and its height layer's PNG (null without one). */
  async encode(room) {
    const shared = this.shared(room.set);
    for (const [key, color] of this.chosen) {
      const [set, tile, connector] = key.split('|');
      if (set === room.set && !shared.has(`${tile}|${connector}`)) shared.set(`${tile}|${connector}`, color);
    }
    const palette = sidecarPalette(room, shared, this.tileOrder);
    const height = room.heights ? await encodeGreyPng(room.width, room.height, heightGrey(room)) : null;
    return { png: await encodePng(room.width, room.height, roomRgba(room)), sidecar: serializeSidecar(room, palette), height };
  }

  /** Where saving puts a room's files, for messages. */
  savePath(room) {
    const extra = room.heights ? ', .height.png' : '';
    if (this.mode !== 'folder') return `${room.name}.png${extra} and .json (downloaded)`;
    return this._setDir ? `${this.name}/${room.name}.png and .json` : `${room.id}.png and .json`;
  }

  /** Saves the room. Returns a note about its height layer for the user, or ''. */
  async save(room) {
    const { png, sidecar, height } = await this.encode(room);
    const heightsChanged = this.heightsChanged(room);
    const previous = this.files.get(room.id);
    let note = '';
    if (this.mode === 'folder') {
      let dir = this._setDirs.get(room.set);
      if (!dir && this._roomsDir) {
        dir = await this._roomsDir.getDirectoryHandle(room.set, { create: true });
        this._setDirs.set(room.set, dir);
      }
      if (!dir) throw new Error(`Only the "${this.name}" folder is open: open content/rooms to save into "${room.set}".`);
      await write(dir, room.name + '.png', png);
      await write(dir, room.name + '.json', sidecar);
      if (heightsChanged && height) {
        await write(dir, room.name + '.height.png', height);
        note = 'and its height layer';
      } else if (heightsChanged) {
        await dir.removeEntry(room.name + '.height.png').catch((error) => {
          if (error.name !== 'NotFoundError') throw error;
        });
        note = 'and removed its height layer';
      }
    } else {
      download(room.name + '.png', png, 'image/png');
      download(room.name + '.json', sidecar, 'application/json');
      if (height) download(room.name + '.height.png', height, 'image/png');
      else if (heightsChanged) note = `delete ${room.name}.height.png yourself: the room has no height layer now`;
    }
    const keepOld = room.savedHeights === undefined && !room.heights;
    this.files.set(room.id, { sidecar, png, height: keepOld ? previous?.height ?? null : height });
    if (!keepOld) room.savedHeights = room.heights ? heightGrey(room) : null;
    const names = this.rooms.get(room.set) || [];
    if (!names.includes(room.name)) this.rooms.set(room.set, [...names, room.name].sort());
    this._cache.delete(room.id);
    return note;
  }

  exists(set, name) {
    return (this.rooms.get(set) || []).includes(name);
  }

  /** Every other room's tags and connectors in `set`, for finding partners. */
  async connectorsOf(set, except) {
    const out = [];
    for (const name of this.rooms.get(set) || []) {
      const id = `${set}/${name}`;
      if (id === except) continue;
      if (!this._cache.has(id)) {
        try {
          const room = await this.loadRoom(set, name);
          this._cache.set(id, { tags: room.tags, connectors: findConnectors(room) });
        } catch {
          this._cache.set(id, { tags: [], connectors: [] });
        }
      }
      out.push({ room: name, ...this._cache.get(id) });
    }
    return out;
  }
}
