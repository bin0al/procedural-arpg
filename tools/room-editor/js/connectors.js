// Connectors as the room format defines them: 8-connected blobs of connector pixels,
// keyed by shape plus the tile under each pixel (Q17). Two connectors join when their
// keys match and they face opposite ways.

const OPPOSITE = { n: 's', s: 'n', e: 'w', w: 'e' };

/**
 * @returns {{pixels: number[][], tiles: string[], bounds: {x, y, w, h}, facing: string|null, key: string, touchesOutside: boolean}[]}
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
    const key = pixels.map(([x, y], i) => `${x - bounds.x},${y - bounds.y}:${tiles[i]}`).join(' ');
    found.push({ pixels, tiles, bounds, facing, key, touchesOutside });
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
 * Connectors elsewhere that this one can join.
 * @param {{room: string, connectors: ReturnType<typeof findConnectors>}[]} others
 */
export function partnersOf(connector, others) {
  if (!connector.facing) return [];
  const out = [];
  for (const other of others) {
    other.connectors.forEach((candidate, index) => {
      if (candidate.key === connector.key && candidate.facing === OPPOSITE[connector.facing]) {
        out.push({ room: other.room, index, facing: candidate.facing });
      }
    });
  }
  return out;
}
