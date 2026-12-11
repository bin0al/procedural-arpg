// Painting operations on a Room. Each returns whether anything changed, so an edit
// that changes nothing leaves no undo step.

/** Paints a square brush of `size` centred on (x, y). */
export function stamp(room, x, y, size, entry) {
  const start = -Math.floor((size - 1) / 2);
  let changed = false;
  for (let dy = start; dy < start + size; dy++) {
    for (let dx = start; dx < start + size; dx++) {
      const px = x + dx, py = y + dy;
      if (room.inBounds(px, py) && room.get(px, py) !== entry) {
        room.put(px, py, entry);
        changed = true;
      }
    }
  }
  return changed;
}

/** Paints a line of brush stamps from (x0, y0) to (x1, y1). */
export function line(room, x0, y0, x1, y1, size, entry) {
  let changed = false;
  const dx = Math.abs(x1 - x0), dy = -Math.abs(y1 - y0);
  const sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1;
  let error = dx + dy;
  for (;;) {
    changed = stamp(room, x0, y0, size, entry) || changed;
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
