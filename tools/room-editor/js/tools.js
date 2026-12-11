// Painting operations on a Room. Each returns whether anything changed, so an edit
// that changes nothing leaves no undo step.

import { orientFacing } from './connectors.js';

/**
 * The pixel offsets a brush covers around its centre pixel. A circle of size 3 is a
 * plus; even sizes lean towards +x, +y like the square.
 * @returns {number[][]}
 */
export function brushOffsets(size, shape = 'square') {
  const start = -Math.floor((size - 1) / 2);
  const centre = start + (size - 1) / 2;
  const reach = (size / 2 - 0.25) ** 2;
  const out = [];
  for (let dy = start; dy < start + size; dy++) {
    for (let dx = start; dx < start + size; dx++) {
      if (shape !== 'circle' || size <= 2 || (dx - centre) ** 2 + (dy - centre) ** 2 <= reach) out.push([dx, dy]);
    }
  }
  return out;
}

/** Paints one brush stamp centred on (x, y). */
export function stamp(room, x, y, size, entry, shape = 'square') {
  let changed = false;
  for (const [dx, dy] of brushOffsets(size, shape)) {
    const px = x + dx, py = y + dy;
    if (room.inBounds(px, py) && room.get(px, py) !== entry) {
      room.put(px, py, entry);
      changed = true;
    }
  }
  return changed;
}

/** Paints a line of brush stamps from (x0, y0) to (x1, y1). */
export function line(room, x0, y0, x1, y1, size, entry, shape = 'square') {
  let changed = false;
  const dx = Math.abs(x1 - x0), dy = -Math.abs(y1 - y0);
  const sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1;
  let error = dx + dy;
  for (;;) {
    changed = stamp(room, x0, y0, size, entry, shape) || changed;
    if (x0 === x1 && y0 === y1) break;
    const e2 = 2 * error;
    if (e2 >= dy) {
      error += dy;
      x0 += sx;
    }
    if (e2 <= dx) {
      error += dx;
      y0 += sy;
    }
  }
  return changed;
}

export function fillRect(room, x0, y0, x1, y1, entry) {
  let changed = false;
  for (let y = Math.max(0, Math.min(y0, y1)); y <= Math.min(room.height - 1, Math.max(y0, y1)); y++) {
    for (let x = Math.max(0, Math.min(x0, x1)); x <= Math.min(room.width - 1, Math.max(x0, x1)); x++) {
      if (room.get(x, y) !== entry) {
        room.put(x, y, entry);
        changed = true;
      }
    }
  }
  return changed;
}

/** Fills the 4-connected area of the same colour as (x, y). */
export function floodFill(room, x, y, entry) {
  if (!room.inBounds(x, y)) return false;
  const target = room.get(x, y);
  if (target === entry) return false;
  const stack = [[x, y]];
  while (stack.length) {
    const [px, py] = stack.pop();
    if (!room.inBounds(px, py) || room.get(px, py) !== target) continue;
    room.put(px, py, entry);
    stack.push([px + 1, py], [px - 1, py], [px, py + 1], [px, py - 1]);
  }
  return true;
}

// ---------------------------------------------------------------- paths

/**
 * A path is a list of anchors {x, y, in: [dx, dy], out: [dx, dy]} in room coordinates
 * (pixel (x, y) spans x..x+1), joined by cubic curves: anchor, anchor + out, next +
 * next.in, next. This is the curve flattened into a polyline.
 */
export function pathPolyline(points) {
  if (points.length < 2) return points.map((p) => [p.x, p.y]);
  const out = [[points[0].x, points[0].y]];
  for (let i = 0; i < points.length - 1; i++) {
    const a = points[i], b = points[i + 1];
    const p0 = [a.x, a.y], p1 = [a.x + a.out[0], a.y + a.out[1]], p2 = [b.x + b.in[0], b.y + b.in[1]], p3 = [b.x, b.y];
    const length = Math.hypot(p1[0] - p0[0], p1[1] - p0[1]) + Math.hypot(p2[0] - p1[0], p2[1] - p1[1]) + Math.hypot(p3[0] - p2[0], p3[1] - p2[1]);
    const steps = Math.max(1, Math.ceil(length * 2));
    for (let s = 1; s <= steps; s++) {
      const t = s / steps, u = 1 - t;
      const w0 = u * u * u, w1 = 3 * u * u * t, w2 = 3 * u * t * t, w3 = t * t * t;
      out.push([w0 * p0[0] + w1 * p1[0] + w2 * p2[0] + w3 * p3[0], w0 * p0[1] + w1 * p1[1] + w2 * p2[1] + w3 * p3[1]]);
    }
  }
  return out;
}

/**
 * The pixels a path of `width` metres covers: those whose centre is within width / 2
 * of the curve. Sorted pixel indices.
 */
export function pathPixels(points, width, roomWidth, roomHeight) {
  const line = pathPolyline(points);
  if (!line.length) return [];
  const r = Math.max(0.5, width / 2) + 1e-6;
  const mask = new Uint8Array(roomWidth * roomHeight);
  const segments = line.length === 1 ? [[line[0], line[0]]] : line.slice(1).map((b, i) => [line[i], b]);
  for (const [a, b] of segments) {
    const x0 = Math.max(0, Math.floor(Math.min(a[0], b[0]) - r)), x1 = Math.min(roomWidth - 1, Math.ceil(Math.max(a[0], b[0]) + r));
    const y0 = Math.max(0, Math.floor(Math.min(a[1], b[1]) - r)), y1 = Math.min(roomHeight - 1, Math.ceil(Math.max(a[1], b[1]) + r));
    const vx = b[0] - a[0], vy = b[1] - a[1];
    const lengthSquared = vx * vx + vy * vy;
    for (let y = y0; y <= y1; y++) {
      for (let x = x0; x <= x1; x++) {
        const cx = x + 0.5, cy = y + 0.5;
        const t = lengthSquared ? Math.max(0, Math.min(1, ((cx - a[0]) * vx + (cy - a[1]) * vy) / lengthSquared)) : 0;
        if ((cx - a[0] - t * vx) ** 2 + (cy - a[1] - t * vy) ** 2 <= r * r) mask[y * roomWidth + x] = 1;
      }
    }
  }
  const out = [];
  for (let i = 0; i < mask.length; i++) if (mask[i]) out.push(i);
  return out;
}

export function paintPixels(room, indices, entry) {
  let changed = false;
  for (const i of indices) {
    if (room.pixels[i] !== entry) {
      room.pixels[i] = entry;
      changed = true;
    }
  }
  return changed;
}

// ---------------------------------------------------------------- copy and paste

/**
 * A copied area: cells are {tile, connector, color} or null (transparent), row by row,
 * and markers inside it with `at` relative to its corner. Tiles rather than palette
 * indices, so a clip pastes into any room.
 * @param {{x0, y0, x1, y1}} area inclusive
 */
export function copyArea(room, area) {
  const w = area.x1 - area.x0 + 1, h = area.y1 - area.y0 + 1;
  const cells = [];
  for (let y = area.y0; y <= area.y1; y++) {
    for (let x = area.x0; x <= area.x1; x++) {
      const entry = room.entry(x, y);
      cells.push(entry ? { tile: entry.tile, connector: entry.connector, color: entry.color } : null);
    }
  }
  const markers = room.markers
    .filter((m) => m.at[0] >= area.x0 && m.at[0] <= area.x1 && m.at[1] >= area.y0 && m.at[1] <= area.y1)
    .map((m) => ({ ...structuredClone(m), at: [m.at[0] - area.x0, m.at[1] - area.y0] }));
  return { w, h, cells, markers };
}

/** Makes an area transparent and removes the markers in it. */
export function clearArea(room, area) {
  const before = room.markers.length;
  room.markers = room.markers.filter((m) => !(m.at[0] >= area.x0 && m.at[0] <= area.x1 && m.at[1] >= area.y0 && m.at[1] <= area.y1));
  return fillRect(room, area.x0, area.y0, area.x1, area.y1, -1) || room.markers.length !== before;
}

/** The clip turned a quarter clockwise, or mirrored east-west (`mirror`) or north-south. */
export function orientClip(clip, how) {
  const { w, h } = clip;
  const turn = how === 'turn';
  const nw = turn ? h : w, nh = turn ? w : h;
  const cells = new Array(nw * nh).fill(null);
  const move = ([x, y]) => (turn ? [h - 1 - y, x] : how === 'mirror' ? [w - 1 - x, y] : [x, h - 1 - y]);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const [nx, ny] = move([x, y]);
      cells[ny * nw + nx] = clip.cells[y * w + x];
    }
  }
  const facing = (f) => (turn ? orientFacing(f, { turns: 1, mirror: false }) : how === 'mirror' ? orientFacing(f, { turns: 0, mirror: true }) : orientFacing(orientFacing(f, { turns: 0, mirror: true }), { turns: 2, mirror: false }));
  const markers = clip.markers.map((m) => ({ ...m, at: move(m.at), ...(m.facing ? { facing: facing(m.facing) } : {}) }));
  return { w: nw, h: nh, cells, markers };
}

/**
 * Pastes a clip with its corner at (x, y). Transparent cells leave the room as it is.
 * @param {(cell) => number} entryOf the room's palette entry for a cell
 */
export function pasteClip(room, clip, x, y, entryOf) {
  let changed = false;
  for (let cy = 0; cy < clip.h; cy++) {
    for (let cx = 0; cx < clip.w; cx++) {
      const cell = clip.cells[cy * clip.w + cx];
      const px = x + cx, py = y + cy;
      if (!cell || !room.inBounds(px, py)) continue;
      const entry = entryOf(cell);
      if (room.get(px, py) !== entry) {
        room.put(px, py, entry);
        changed = true;
      }
    }
  }
  for (const marker of clip.markers) {
    const at = [marker.at[0] + x, marker.at[1] + y];
    if (!room.inBounds(...at)) continue;
    room.markers.push({ ...structuredClone(marker), at });
    changed = true;
  }
  return changed;
}
