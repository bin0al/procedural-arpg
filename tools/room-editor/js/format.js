// Room format v1 (docs/systems/room-format.md) as the editor reads and writes it. The
// GDScript validator stays authoritative (Q18): this side reads leniently, keeps what it
// doesn't understand, and leaves judging to the validator.

export const FORMAT_VERSION = 1;
export const MARKER_TYPES = {
  spawn_group: { label: 'Spawn group', fields: ['type', 'at', 'radius'] },
  chest: { label: 'Chest', fields: ['type', 'at', 'facing'] },
};
export const FACINGS = ['n', 'e', 's', 'w'];
export const TAGS = ['checkpoint', 'no_rotate', 'no_mirror_ew', 'no_mirror_ns', 'treasure', 'lair'];
export const DEFAULT_RADIUS = 6;
const KNOWN_FIELDS = ['format_version', 'palette', 'weight', 'max_count', 'exit', 'tags', 'markers'];

/** One tile set file from data/tiles/. Tiles keep the registry's order. */
export function parseTileSet(file, text) {
  const set = { file, text, name: file.replace(/\.json$/, ''), tiles: [], error: null };
  try {
    const data = JSON.parse(text);
    set.name = typeof data.set === 'string' ? data.set : set.name;
    for (const [id, tile] of Object.entries(data.tiles || {})) {
      set.tiles.push({
        id,
        name: typeof tile?.name === 'string' ? tile.name : id,
        color: typeof tile?.color === 'string' ? tile.color.toLowerCase() : null,
        walkable: tile?.walkable === 'all',
        blocksSight: tile?.blocks_sight === true,
        material: tile?.material || '',
      });
    }
  } catch (error) {
    set.error = `${file}: ${error.message}`;
  }
  return set;
}

export const colorToInt = (hex) => parseInt(hex.slice(1), 16);
export const intToColor = (value) => '#' + value.toString(16).padStart(6, '0');

/**
 * A room in memory. Pixels hold an index into `entries` (the room's palette), or -1 for
 * transparent. Entries are {color: '#rrggbb', tile: id | null, connector: bool}; a null
 * tile is a colour the sidecar doesn't name, kept so it shows and the validator flags it.
 */
export class Room {
  constructor(name, set, width, height) {
    this.name = name;
    this.set = set;
    this.width = width;
    this.height = height;
    this.pixels = new Int32Array(width * height).fill(-1);
    this.entries = [];
    this.markers = [];
    this.weight = 1;
    this.maxCount = null;
    this.exit = '';
    this.tags = [];
    /** Sidecar fields the editor doesn't know, written back unchanged. */
    this.extra = {};
    /** Things noticed while loading that saving will change (shown to the user). */
    this.notices = [];
  }

  get id() {
    return `${this.set}/${this.name}`;
  }

  inBounds(x, y) {
    return x >= 0 && y >= 0 && x < this.width && y < this.height;
  }

  get(x, y) {
    return this.inBounds(x, y) ? this.pixels[y * this.width + x] : -1;
  }

  put(x, y, entry) {
    if (this.inBounds(x, y)) this.pixels[y * this.width + x] = entry;
  }

  entry(x, y) {
    const index = this.get(x, y);
    return index >= 0 ? this.entries[index] : null;
  }

  /** The entry for a tile (and connector flag), adding it with `color` if missing. */
  entryFor(tile, connector, color) {
    let index = this.entries.findIndex((e) => e.tile === tile && e.connector === connector && e.color === color);
    if (index < 0) index = this.entries.findIndex((e) => e.tile === tile && e.connector === connector);
    if (index < 0) {
      index = this.entries.length;
      this.entries.push({ color, tile, connector });
    }
    return index;
  }

  /** Entries actually painted somewhere. */
  usedEntries() {
    const used = new Set();
    for (const value of this.pixels) if (value >= 0) used.add(value);
    return used;
  }

  /** Changes the canvas size; `anchor` is [ax, ay] with 0 = left/top, 0.5 = middle, 1 = right/bottom. */
  resize(width, height, anchor = [0, 0]) {
    const dx = Math.round((width - this.width) * anchor[0]);
    const dy = Math.round((height - this.height) * anchor[1]);
    const pixels = new Int32Array(width * height).fill(-1);
    for (let y = 0; y < this.height; y++) {
      for (let x = 0; x < this.width; x++) {
        const nx = x + dx, ny = y + dy;
        if (nx >= 0 && ny >= 0 && nx < width && ny < height) pixels[ny * width + nx] = this.pixels[y * this.width + x];
      }
    }
    this.pixels = pixels;
    this.width = width;
    this.height = height;
    for (const marker of this.markers) marker.at = [marker.at[0] + dx, marker.at[1] + dy];
  }

  snapshot() {
    return {
      width: this.width,
      height: this.height,
      pixels: this.pixels.slice(),
      entries: this.entries.map((e) => ({ ...e })),
      markers: structuredClone(this.markers),
      weight: this.weight,
      maxCount: this.maxCount,
      exit: this.exit,
      tags: [...this.tags],
    };
  }

  restore(state) {
    Object.assign(this, structuredClone({ ...state, pixels: undefined }));
    this.pixels = state.pixels.slice();
  }
}

/**
 * Builds a Room from a decoded PNG and the sidecar text (or null for a new room).
 * @param {{width: number, height: number, rgba: Uint8Array}} image
 */
export function roomFromFiles(name, set, image, sidecarText) {
  const room = new Room(name, set, image.width, image.height);
  let data = {};
  if (sidecarText != null) {
    data = JSON.parse(sidecarText);
    if (typeof data !== 'object' || data === null || Array.isArray(data)) throw new Error("The sidecar isn't a JSON object.");
  }
  const byColor = new Map();
  for (const [color, entry] of Object.entries(data.palette || {})) {
    const key = color.toLowerCase();
    if (!/^#[0-9a-f]{6}$/.test(key) || byColor.has(key)) continue;
    byColor.set(key, room.entries.length);
    room.entries.push({ color: key, tile: typeof entry?.tile === 'string' ? entry.tile : null, connector: entry?.connector === true });
  }
  let softened = 0;
  for (let i = 0; i < image.width * image.height; i++) {
    const alpha = image.rgba[i * 4 + 3];
    if (alpha !== 0 && alpha !== 255) softened++;
    if (alpha < 128) continue;
    const color = intToColor((image.rgba[i * 4] << 16) | (image.rgba[i * 4 + 1] << 8) | image.rgba[i * 4 + 2]);
    if (!byColor.has(color)) {
      byColor.set(color, room.entries.length);
      room.entries.push({ color, tile: null, connector: false });
    }
    room.pixels[i] = byColor.get(color);
  }
  if (softened) room.notices.push(`${softened} partly transparent pixels: saving makes them fully opaque or transparent.`);
  if (typeof data.weight === 'number') room.weight = data.weight;
  if (typeof data.max_count === 'number') room.maxCount = data.max_count;
  if (typeof data.exit === 'string') room.exit = data.exit;
  if (Array.isArray(data.tags)) room.tags = data.tags.filter((t) => typeof t === 'string');
  if (Array.isArray(data.markers)) {
    room.markers = data.markers.filter((m) => m && typeof m === 'object').map((m) => ({ ...m, at: Array.isArray(m.at) ? [...m.at] : [0, 0] }));
  }
  for (const [key, value] of Object.entries(data)) {
    if (!KNOWN_FIELDS.includes(key)) room.extra[key] = value;
  }
  return room;
}

/**
 * The room's RGBA pixels, for encoding or drawing.
 * @returns {Uint8Array}
 */
export function roomRgba(room) {
  const rgba = new Uint8Array(room.width * room.height * 4);
  const colors = room.entries.map((e) => colorToInt(e.color));
  for (let i = 0; i < room.pixels.length; i++) {
    const index = room.pixels[i];
    if (index < 0) continue;
    const color = colors[index];
    rgba[i * 4] = color >> 16;
    rgba[i * 4 + 1] = (color >> 8) & 0xff;
    rgba[i * 4 + 2] = color & 0xff;
    rgba[i * 4 + 3] = 255;
  }
  return rgba;
}

/**
 * The sidecar's palette: the room's own colours in their order (so saving an unchanged
 * room changes nothing), then any of the set's shared colours it lacks, plain tiles
 * before connectors, in registry order (`tileOrder`). Colours with no tile are left
 * out (the validator then names them).
 * @param {Map<string, string>} shared "tile|connector" -> colour
 */
export function sidecarPalette(room, shared, tileOrder) {
  const out = [];
  const taken = new Set();
  const covered = new Set();
  for (const e of room.entries) {
    if (!e.tile || taken.has(e.color)) continue;
    out.push([e.color, { tile: e.tile, connector: e.connector }]);
    taken.add(e.color);
    covered.add(`${e.tile}|${e.connector}`);
  }
  const rank = (key) => {
    const [tile, connector] = key.split('|');
    return (connector === 'true' ? 100000 : 0) + (tileOrder.has(tile) ? tileOrder.get(tile) : 99999);
  };
  const missing = [...shared.entries()].filter(([key, color]) => !covered.has(key) && !taken.has(color));
  missing.sort((a, b) => rank(a[0]) - rank(b[0]) || (a[0] < b[0] ? -1 : 1));
  for (const [key, color] of missing) {
    const [tile, connector] = key.split('|');
    out.push([color, { tile, connector: connector === 'true' }]);
  }
  return out;
}

const inline = (value) => JSON.stringify(value).replace(/^\{(.*)\}$/, '{ $1 }').replace(/":/g, '": ').replace(/,"/g, ', "').replace(/,(?=-?\d)/g, ', ');

/** The sidecar text, in the hand-written style: one palette entry or marker per line. */
export function serializeSidecar(room, palette) {
  const lines = ['{', `  "format_version": ${FORMAT_VERSION},`, '  "palette": {'];
  palette.forEach(([color, entry], i) => {
    const body = entry.connector ? { tile: entry.tile, connector: true } : { tile: entry.tile };
    lines.push(`    "${color}": ${inline(body)}${i < palette.length - 1 ? ',' : ''}`);
  });
  lines.push('  },');
  lines.push(`  "weight": ${JSON.stringify(room.weight)},`);
  if (room.maxCount != null) lines.push(`  "max_count": ${JSON.stringify(room.maxCount)},`);
  if (room.exit) lines.push(`  "exit": ${JSON.stringify(room.exit)},`);
  lines.push(`  "tags": ${inline(room.tags)},`);
  const extras = Object.entries(room.extra);
  if (room.markers.length === 0) {
    lines.push(`  "markers": []${extras.length ? ',' : ''}`);
  } else {
    lines.push('  "markers": [');
    room.markers.forEach((marker, i) => {
      const ordered = {};
      for (const key of ['type', 'at', 'radius', 'facing']) if (key in marker) ordered[key] = marker[key];
      Object.assign(ordered, marker);
      lines.push(`    ${inline(ordered)}${i < room.markers.length - 1 ? ',' : ''}`);
    });
    lines.push(`  ]${extras.length ? ',' : ''}`);
  }
  extras.forEach(([key, value], i) => {
    lines.push(`  ${JSON.stringify(key)}: ${JSON.stringify(value)}${i < extras.length - 1 ? ',' : ''}`);
  });
  lines.push('}');
  return lines.join('\n') + '\n';
}

/**
 * The colours a set's rooms use for each tile, so a new room or a newly used tile
 * matches the rest of the set: "tile|connector" -> the colour most rooms use.
 */
export function sharedPalette(sidecarTexts) {
  const votes = new Map();
  for (const text of sidecarTexts) {
    let data;
    try {
      data = JSON.parse(text);
    } catch {
      continue;
    }
    for (const [color, entry] of Object.entries(data?.palette || {})) {
      if (typeof entry?.tile !== 'string') continue;
      const key = `${entry.tile}|${entry.connector === true}`;
      if (!votes.has(key)) votes.set(key, new Map());
      const counts = votes.get(key);
      counts.set(color.toLowerCase(), (counts.get(color.toLowerCase()) || 0) + 1);
    }
  }
  const shared = new Map();
  for (const [key, counts] of votes) {
    shared.set(key, [...counts.entries()].sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1))[0][0]);
  }
  return shared;
}

/**
 * A colour for a tile no room in the set uses yet: the registry's suggestion for plain
 * tiles, else a vivid one from the tile's ID, never one already taken.
 */
export function suggestColor(tile, connector, taken) {
  if (!connector && tile.color && !taken.has(tile.color)) return tile.color;
  let hash = 2166136261;
  for (const ch of `${tile.id}|${connector}`) hash = Math.imul(hash ^ ch.charCodeAt(0), 16777619) >>> 0;
  for (let attempt = 0; attempt < 360; attempt++) {
    const hue = (hash + attempt * 37) % 360;
    const color = hslToHex(hue, connector ? 100 : 55, connector ? 50 : 40);
    if (!taken.has(color)) return color;
  }
  return '#ff00ff';
}

function hslToHex(h, s, l) {
  s /= 100;
  l /= 100;
  const k = (n) => (n + h / 30) % 12;
  const a = s * Math.min(l, 1 - l);
  const f = (n) => Math.round(255 * (l - a * Math.max(-1, Math.min(k(n) - 3, 9 - k(n), 1))));
  return intToColor((f(0) << 16) | (f(8) << 8) | f(4));
}
