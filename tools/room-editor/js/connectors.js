// Connectors as the room format defines them: 8-connected blobs of connector pixels,
// keyed by shape plus the tile under each pixel (Q17). Two connectors join when, in
// some orientation each room allows (Q23), their keys match and they face each other.

const OPPOSITE = { n: 's', s: 'n', e: 'w', w: 'e' };
const TURN = { n: 'e', e: 's', s: 'w', w: 'n' };
const MIRROR = { n: 'n', s: 's', e: 'w', w: 'e' };

/**
 * An orientation: mirrored east-west first (if `mirror`), then turned clockwise
 * `turns` quarter turns.
 * @typedef {{turns: number, mirror: boolean}} Orientation
 */

/**
 * The orientations layout may use for a room with these tags (Q23): quarter turns
 * unless no_rotate, and mirroring east-west and north-south unless no_mirror_ew or
 * no_mirror_ns. A north-south mirror is an east-west one turned twice; with turns
 * allowed, either mirror gives all 8.
 */
export function orientations(tags = []) {
  const flips = [{ turns: 0, mirror: false }];
  if (!tags.includes('no_mirror_ew')) flips.push({ turns: 0, mirror: true });
  if (!tags.includes('no_mirror_ns')) flips.push({ turns: 2, mirror: true });
  if (flips.length === 3) flips.push({ turns: 2, mirror: false });
  const turns = tags.includes('no_rotate') ? [0] : [0, 1, 2, 3];
  const out = [];
  for (const flip of flips) {
    for (const t of turns) {
      const o = { turns: (flip.turns + t) % 4, mirror: flip.mirror };
      if (!out.some((x) => x.turns === o.turns && x.mirror === o.mirror)) out.push(o);
    }
  }
  return out.sort((a, b) => Number(a.mirror) - Number(b.mirror) || a.turns - b.turns);
}

export function describeOrientation({ turns, mirror }) {
  if (mirror && turns === 0) return 'mirrored east–west';
  if (mirror && turns === 2) return 'mirrored north–south';
  if (mirror) return `mirrored east–west, turned ${turns * 90}°`;
  return turns ? `turned ${turns * 90}°` : 'as drawn';
}

/** A point of a w x h room after orienting it. */
export function orientPoint(x, y, w, h, { turns, mirror }) {
  if (mirror) x = w - 1 - x;
  for (let i = 0; i < turns; i++) {
    [x, y] = [h - 1 - y, x];
    [w, h] = [h, w];
  }
  return [x, y];
}

export function orientFacing(facing, { turns, mirror }) {
  if (!facing) return facing;
  if (mirror) facing = MIRROR[facing];
  for (let i = 0; i < turns; i++) facing = TURN[facing];
  return facing;
}

function keyOf(pixels, tiles) {
  const order = pixels.map((p, i) => i).sort((a, b) => pixels[a][1] - pixels[b][1] || pixels[a][0] - pixels[b][0]);
  const x0 = Math.min(...pixels.map((p) => p[0])), y0 = Math.min(...pixels.map((p) => p[1]));
  return order.map((i) => `${pixels[i][0] - x0},${pixels[i][1] - y0}:${tiles[i]}`).join(' ');
}

/** A connector's key and facing with its room in an orientation. */
export function orientConnector(connector, orientation) {
  const [w, h] = connector.roomSize;
  const pixels = connector.pixels.map(([x, y]) => orientPoint(x, y, w, h, orientation));
  return { key: keyOf(pixels, connector.tiles), facing: orientFacing(connector.facing, orientation) };
}

/**
 * @returns {{pixels: number[][], tiles: string[], bounds: {x, y, w, h}, facing: string|null, key: string, touchesOutside: boolean, roomSize: number[]}[]}
 */
export function findConnectors(room) {
  const { width, height } = room;
  const isConnector = (x, y) => room.entry(x, y)?.connector === true;
  const outside = (x, y) => room.get(x, y) < 0;
  const seen = new Uint8Array(width * height);
  const found = [];
  for (let start = 0; start < width * height; start++) {
    if (seen[start] || !isConnector(start % width, Math.floor(start / width))) continue;
    const stack = [start];
    seen[start] = 1;
    const indices = [];
    while (stack.length) {
      const i = stack.pop();
      indices.push(i);
      const x = i % width, y = Math.floor(i / width);
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= width || ny >= height) continue;
          const j = ny * width + nx;
          if (!seen[j] && isConnector(nx, ny)) {
            seen[j] = 1;
            stack.push(j);
          }
        }
      }
    }
    indices.sort((a, b) => a - b);
    const pixels = indices.map((i) => [i % width, Math.floor(i / width)]);
    const xs = pixels.map((p) => p[0]), ys = pixels.map((p) => p[1]);
    const bounds = { x: Math.min(...xs), y: Math.min(...ys), w: Math.max(...xs) - Math.min(...xs) + 1, h: Math.max(...ys) - Math.min(...ys) + 1 };
    // Facing: the sum of the directions in which connector pixels see the outside.
    let fx = 0, fy = 0, touchesOutside = false;
    for (const [x, y] of pixels) {
      for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        if (outside(x + dx, y + dy)) {
          fx += dx;
          fy += dy;
          touchesOutside = true;
        }
      }
    }
    let facing = null;
    if (fx !== 0 || fy !== 0) facing = Math.abs(fy) >= Math.abs(fx) ? (fy < 0 ? 'n' : 's') : fx < 0 ? 'w' : 'e';
    const tiles = pixels.map(([x, y]) => room.entry(x, y).tile);
    found.push({ pixels, tiles, bounds, facing, key: keyOf(pixels, tiles), touchesOutside, roomSize: [width, height] });
  }
  return found;
}

/** The tiles along a connector in runs, e.g. "dense_forest, grass ×6, dense_forest". */
export function describeTiles(connector) {
  const runs = [];
  for (const tile of connector.tiles) {
    const short = tile.includes('.') ? tile.slice(tile.indexOf('.') + 1) : tile;
    const last = runs[runs.length - 1];
    if (last && last.tile === short) last.count++;
    else runs.push({ tile: short, count: 1 });
  }
  return runs.map((r) => (r.count > 1 ? `${r.tile} ×${r.count}` : r.tile)).join(', ');
}

/**
 * Connectors elsewhere that this one can join, in any orientation both rooms allow.
 * Prefers placements that keep this room as drawn.
 * @param {string[]} ownTags this room's tags
 * @param {{room: string, tags: string[], connectors: ReturnType<typeof findConnectors>}[]} others
 * @returns {{room: string, index: number, self: Orientation, other: Orientation}[]}
 */
export function partnersOf(connector, ownTags, others) {
  if (!connector.facing || !connector.touchesOutside) return [];
  const mine = new Map();
  for (const orientation of orientations(ownTags)) {
    const { key, facing } = orientConnector(connector, orientation);
    const id = `${facing} ${key}`;
    if (!mine.has(id)) mine.set(id, orientation);
  }
  const out = [];
  for (const other of others) {
    other.connectors.forEach((candidate, index) => {
      if (!candidate.facing || !candidate.touchesOutside) return;
      let best = null;
      for (const orientation of orientations(other.tags)) {
        const { key, facing } = orientConnector(candidate, orientation);
        const self = mine.get(`${OPPOSITE[facing]} ${key}`);
        if (!self) continue;
        const score = (self.turns || self.mirror ? 2 : 0) + (orientation.turns || orientation.mirror ? 1 : 0);
        if (!best || score < best.score) best = { score, self, other: orientation };
      }
      if (best) out.push({ room: other.room, index, self: best.self, other: best.other });
    });
  }
  return out;
}
