// Room editor core against the real rooms in content/rooms/: PNG decode and encode,
// sidecar round trips, connectors. Run with `node --test` in tools/room-editor/.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { decodePng, encodePng, encodeGreyPng } from '../js/png.js';
import { Room, roomFromFiles, roomRgba, setHeightsFromImage, heightGrey, serializeSidecar, sidecarPalette, sharedPalette, parseTileSet, suggestColor } from '../js/format.js';
import { heightStamp, heightFill, rampPixels, applyRamp, copyArea, pasteClip, connectorClip, orientClip } from '../js/tools.js';
import { findConnectors, partnersOf, describeTiles, orientations, orientConnector, orientPoint } from '../js/connectors.js';

const FIXED = ['no_rotate', 'no_mirror_ew', 'no_mirror_ns'];
const repo = join(dirname(fileURLToPath(import.meta.url)), '../../..');
const roomsDir = join(repo, 'content/rooms/forest');

async function loadRooms() {
  const names = (await readdir(roomsDir)).filter((f) => f.endsWith('.png') && !f.endsWith('.height.png')).map((f) => f.slice(0, -4)).sort();
  const rooms = [];
  for (const name of names) {
    const png = new Uint8Array(await readFile(join(roomsDir, name + '.png')));
    const sidecar = await readFile(join(roomsDir, name + '.json'), 'utf8');
    rooms.push({ name, png, sidecar, room: roomFromFiles(name, 'forest', await decodePng(png), sidecar) });
  }
  return rooms;
}

async function tileOrder() {
  const set = parseTileSet('forest.json', await readFile(join(repo, 'data/tiles/forest.json'), 'utf8'));
  return new Map(set.tiles.map((t, i) => [t.id, i]));
}

test('every pixel of the real rooms decodes to a palette colour', async () => {
  for (const { name, room } of await loadRooms()) {
    const unknown = room.entries.filter((e) => e.tile === null);
    assert.deepEqual(unknown, [], `${name} has colours outside its palette`);
    assert.ok(room.usedEntries().size >= 2, name);
    assert.deepEqual(room.notices, [], name);
  }
});

test('encoding then decoding gives the same pixels', async () => {
  for (const { name, room } of await loadRooms()) {
    const rgba = roomRgba(room);
    const decoded = await decodePng(await encodePng(room.width, room.height, rgba));
    assert.equal(decoded.width, room.width);
    assert.equal(decoded.height, room.height);
    assert.deepEqual(decoded.rgba, rgba, name);
  }
});

test('saving an unchanged room keeps its sidecar', async () => {
  const order = await tileOrder();
  const rooms = await loadRooms();
  const shared = sharedPalette(rooms.map((r) => r.sidecar));
  for (const { name, sidecar, room } of rooms) {
    const written = serializeSidecar(room, sidecarPalette(room, shared, order));
    assert.deepEqual(JSON.parse(written), JSON.parse(sidecar), name);
  }
});

test('the written sidecar is in the hand-written style', async () => {
  const order = await tileOrder();
  const rooms = await loadRooms();
  const cross = rooms.find((r) => r.name === 'Meadow_Cross');
  const written = serializeSidecar(cross.room, sidecarPalette(cross.room, sharedPalette(rooms.map((r) => r.sidecar)), order));
  assert.match(written, /\n    "#043213": \{ "tile": "forest.dense_forest" \},\n/);
  assert.match(written, /\n    "#ea00ff": \{ "tile": "forest.water", "connector": true \}\n/);
  assert.match(written, /\n    \{ "type": "chest", "at": \[21, 17\], "facing": "e" \},\n/);
  assert.match(written, /\n    \{ "type": "spawn_group", "at": \[20, 7\], "radius": 6 \}\n  \],?\n/);
  const gauntlet = rooms.find((r) => r.name === 'Meadow_Gauntlet');
  const fixed = serializeSidecar(gauntlet.room, sidecarPalette(gauntlet.room, sharedPalette(rooms.map((r) => r.sidecar)), order));
  assert.match(fixed, /\n    \{ "type": "spawn_group", "at": \[6, 26\], "radius": 2, "count": 3, "enemy": "thoughtful_soul" \},\n/);
});

test('the shared palette fills in tiles a room does not paint', async () => {
  const order = await tileOrder();
  const rooms = await loadRooms();
  const shared = sharedPalette(rooms.map((r) => r.sidecar));
  const room = new Room('new_room', 'forest', 4, 1);
  room.put(0, 0, room.entryFor('forest.grass', true, shared.get('forest.grass|true')));
  const palette = sidecarPalette(room, shared, order);
  assert.equal(palette.length, 10, 'all ten shared colours');
  assert.equal(palette[0][1].tile, 'forest.grass', 'what the room paints comes first');
  assert.deepEqual(palette.slice(1).map(([, e]) => e.connector), [false, false, false, false, false, true, true, true, true], 'then the rest, plain tiles first');
});

test('connectors and their partners in the real rooms', async () => {
  const rooms = await loadRooms();
  const found = rooms.map((r) => ({ room: r.name, tags: r.room.tags, connectors: findConnectors(r.room) }));
  const counts = Object.fromEntries(found.map((f) => [f.room, f.connectors.length]));
  const expected = { Meadow_Cross: 4, Meadow_Gauntlet: 1, Meadow_Sanctuary: 1, Meadow_Straight: 2, Meadow_Tee: 3, Meadow_Woods_Transition: 2, Placeholder_Exit_B: 1, Placeholder_Town: 1, Village_A_Exit: 1, Woods_Straight: 2, Woods_Tee: 4 };
  for (const [room, count] of Object.entries(expected)) assert.equal(counts[room], count, room);
  const village = found.find((f) => f.room === 'Village_A_Exit').connectors[0];
  assert.equal(village.facing, 'n');
  assert.equal(describeTiles(village), 'dense_forest, grass ×2, dirt_path ×2, grass ×2, dense_forest');
  const asDrawn = partnersOf(village, FIXED, found.map((f) => ({ ...f, tags: FIXED })));
  assert.deepEqual([...new Set(asDrawn.map((p) => p.room))].sort(), ['Meadow_Cross', 'Meadow_Gauntlet', 'Meadow_Sanctuary', 'Meadow_Straight', 'Meadow_Tee', 'Meadow_Woods_Transition'], 'as drawn: the south-facing connectors');
  const turned = partnersOf(village, [], found);
  assert.ok(turned.length > asDrawn.length, 'turning rooms finds more partners');
  for (const f of found) {
    for (const c of f.connectors) assert.ok(partnersOf(c, f.tags, found.filter((o) => o.room !== f.room)).length > 0, `${f.room} ${c.facing} has a partner`);
  }
  const tee = found.find((f) => f.room === 'Meadow_Tee').connectors;
  assert.deepEqual(tee.map((c) => c.facing).sort(), ['e', 's', 'w']);
});

test('resizing keeps pixels and markers anchored', () => {
  const room = new Room('r', 'forest', 2, 2);
  const grass = room.entryFor('forest.grass', false, '#3bd46d');
  room.put(1, 1, grass);
  room.markers.push({ type: 'chest', at: [1, 1], facing: 's' });
  room.resize(4, 4, [1, 1]);
  assert.equal(room.get(3, 3), grass);
  assert.deepEqual(room.markers[0].at, [3, 3]);
  room.resize(2, 2, [1, 1]);
  assert.equal(room.get(1, 1), grass, "shrinking from the bottom-right keeps that corner");
  room.resize(1, 1, [0.5, 0.5]);
  assert.equal(room.get(0, 0), -1, "shrinking around the middle crops it away");
});

test('suggested colours avoid ones already taken', () => {
  const tile = { id: 'forest.grass', color: '#3bd46d' };
  assert.equal(suggestColor(tile, false, new Set()), '#3bd46d');
  const taken = new Set(['#3bd46d']);
  const other = suggestColor(tile, false, taken);
  assert.notEqual(other, '#3bd46d');
  assert.match(other, /^#[0-9a-f]{6}$/);
  assert.equal(suggestColor(tile, true, taken), suggestColor(tile, true, taken), 'deterministic');
});

test('paint tools change only what they cover', async () => {
  const { stamp, line, fillRect, floodFill } = await import('../js/tools.js');
  const room = new Room('r', 'forest', 6, 4);
  const a = room.entryFor('forest.grass', false, '#3bd46d');
  const b = room.entryFor('forest.dirt_path', false, '#a59571');
  assert.ok(fillRect(room, 0, 0, 5, 3, a));
  assert.equal(fillRect(room, 0, 0, 5, 3, a), false, 'nothing to change');
  assert.ok(stamp(room, 0, 0, 2, b), 'a 2-pixel brush covers (0,0) to (1,1)');
  assert.deepEqual([room.get(0, 0), room.get(1, 1), room.get(2, 2)], [b, b, a]);
  assert.ok(line(room, 0, 3, 5, 3, 1, -1));
  assert.deepEqual([...Array(6).keys()].map((x) => room.get(x, 3)), [-1, -1, -1, -1, -1, -1]);
  assert.ok(floodFill(room, 5, 0, b), 'fills the grass, 4-connected');
  assert.equal(room.get(4, 2), b);
  assert.equal(room.get(0, 3), -1, 'transparent stays');
});

test('orientations follow the tags', () => {
  assert.equal(orientations([]).length, 8);
  assert.equal(orientations(['no_mirror_ns']).length, 8, 'turns make up the other mirror');
  assert.equal(orientations(['no_mirror_ew', 'no_mirror_ns']).length, 4);
  assert.deepEqual(orientations(['no_rotate']), [{ turns: 0, mirror: false }, { turns: 2, mirror: false }, { turns: 0, mirror: true }, { turns: 2, mirror: true }], 'both mirrors at once make a half turn');
  assert.deepEqual(orientations(['no_rotate', 'no_mirror_ns']), [{ turns: 0, mirror: false }, { turns: 0, mirror: true }], 'an exit that may only swap east and west');
  assert.deepEqual(orientations(['no_rotate', 'no_mirror_ew']), [{ turns: 0, mirror: false }, { turns: 2, mirror: true }]);
  assert.deepEqual(orientations(['no_rotate', 'no_mirror_ew', 'no_mirror_ns']), [{ turns: 0, mirror: false }]);
  assert.deepEqual(orientPoint(0, 0, 4, 2, { turns: 1, mirror: false }), [1, 0], 'top-left goes top-right of the 2 x 4 result');
  assert.deepEqual(orientPoint(0, 0, 4, 2, { turns: 0, mirror: true }), [3, 0]);
});

test('an off-centre connector matches its partner only mirrored', () => {
  // Two north-facing 3-pixel connectors whose path pixel sits at opposite ends.
  const make = (tiles) => ({ pixels: [[0, 0], [1, 0], [2, 0]], tiles, facing: 'n', touchesOutside: true, roomSize: [3, 3] });
  const a = make(['g', 'g', 'p']);
  const b = { ...make(['p', 'g', 'g']), pixels: [[0, 2], [1, 2], [2, 2]], facing: 's' };
  assert.equal(partnersOf(a, FIXED, [{ room: 'b', tags: FIXED, connectors: [b] }]).length, 0);
  const [join] = partnersOf(a, FIXED, [{ room: 'b', tags: ['no_rotate', 'no_mirror_ns'], connectors: [b] }]);
  assert.deepEqual(join.other, { turns: 0, mirror: true });
  assert.equal(orientConnector(b, { turns: 0, mirror: true }).key, orientConnector(a, { turns: 0, mirror: false }).key);
});

test('brush shapes', async () => {
  const { brushOffsets } = await import('../js/tools.js');
  assert.equal(brushOffsets(3, 'square').length, 9);
  assert.equal(brushOffsets(3, 'circle').length, 5, 'a plus');
  assert.equal(brushOffsets(2, 'circle').length, 4);
  assert.equal(brushOffsets(5, 'circle').length, 21);
  assert.ok(!brushOffsets(6, 'circle').some(([x, y]) => (x === -2 && y === -2)), 'corners cut');
});

test('a path covers its width along the curve', async () => {
  const { pathPixels } = await import('../js/tools.js');
  const straight = [{ x: 2.5, y: 5.5, in: [0, 0], out: [0, 0] }, { x: 17.5, y: 5.5, in: [0, 0], out: [0, 0] }];
  const one = pathPixels(straight, 1, 20, 12);
  assert.equal(one.length, 16, 'one pixel wide, end to end');
  assert.ok(one.every((i) => Math.floor(i / 20) === 5));
  assert.equal(pathPixels(straight, 3, 20, 12).filter((i) => i % 20 === 10).length, 3, 'three wide');
  const curved = [{ x: 2.5, y: 10.5, in: [0, 0], out: [0, -8] }, { x: 17.5, y: 10.5, in: [0, -8], out: [0, 0] }];
  const arc = pathPixels(curved, 1, 20, 12);
  assert.ok(Math.min(...arc.map((i) => Math.floor(i / 20))) <= 5, 'the handles pull the curve up');
});

test('clips turn, mirror and paste with their markers', async () => {
  const { copyArea, orientClip, pasteClip, clearArea } = await import('../js/tools.js');
  const room = new Room('r', 'forest', 4, 3);
  const g = room.entryFor('forest.grass', false, '#3bd46d');
  const d = room.entryFor('forest.dirt_path', false, '#a59571');
  room.put(0, 0, g);
  room.put(1, 0, d);
  room.markers.push({ type: 'chest', at: [1, 0], facing: 'e' });
  const clip = copyArea(room, { x0: 0, y0: 0, x1: 1, y1: 0 });
  assert.deepEqual([clip.w, clip.h, clip.markers.length], [2, 1, 1]);
  const turned = orientClip(clip, 'turn');
  assert.deepEqual([turned.w, turned.h], [1, 2]);
  assert.deepEqual(turned.markers[0].at, [0, 1]);
  assert.equal(turned.markers[0].facing, 's');
  const mirrored = orientClip(clip, 'mirror');
  assert.equal(mirrored.cells[0].tile, 'forest.dirt_path');
  assert.equal(mirrored.markers[0].facing, 'w');
  assert.equal(orientClip(clip, 'flip').markers[0].facing, 'e', 'north-south flip keeps east');
  assert.ok(clearArea(room, { x0: 0, y0: 0, x1: 1, y1: 0 }));
  assert.deepEqual([room.get(0, 0), room.markers.length], [-1, 0]);
  assert.ok(pasteClip(room, turned, 3, 1, (cell) => room.entryFor(cell.tile, cell.connector, cell.color)));
  assert.deepEqual([room.get(3, 1), room.get(3, 2)], [g, d]);
  assert.deepEqual(room.markers[0].at, [3, 2]);
});

// ---------------------------------------------------------------- height layers

test('the real height layers read, and re-encode to the same grey levels', async () => {
  let count = 0;
  for (const { name, room } of await loadRooms()) {
    let bytes;
    try {
      bytes = new Uint8Array(await readFile(join(roomsDir, name + '.height.png')));
    } catch {
      continue;
    }
    count++;
    const image = await decodePng(bytes);
    assert.equal(setHeightsFromImage(room, image), true, name);
    const grey = heightGrey(room);
    for (let i = 0; i < grey.length; i++) assert.equal(grey[i], image.rgba[i * 4], `${name} pixel ${i}`);
    const again = await decodePng(await encodeGreyPng(room.width, room.height, grey));
    for (let i = 0; i < grey.length; i++) assert.equal(again.rgba[i * 4], grey[i], `${name} pixel ${i} after encoding`);
  }
  assert.ok(count >= 1);
});

function flatRoom(width, height, level = 40) {
  const room = new Room('t', 'forest', width, height);
  const floor = room.entryFor('grass', false, '#00ff00');
  room.pixels.fill(floor);
  room.ensureHeights(level);
  return { room, floor };
}

test('floor painted outside the room takes its neighbours\' height, and erased floor goes to 0', () => {
  const { room, floor } = flatRoom(4, 1, 45);
  room.put(3, 0, -1);
  assert.equal(room.heights[3], 0);
  room.put(3, 0, floor);
  assert.equal(room.heights[3], 45);
});

test('a stroke raises each pixel once, and fill changes one level\'s area', () => {
  const { room } = flatRoom(5, 5);
  const touched = new Uint8Array(25);
  heightStamp(room, 2, 2, 3, 'square', (l) => l + 1, touched);
  heightStamp(room, 2, 2, 3, 'square', (l) => l + 1, touched);
  assert.equal(room.heightAt(2, 2), 41);
  assert.equal(room.heightAt(0, 0), 40);
  assert.equal(heightFill(room, 2, 2, 50), true);
  assert.equal(room.heightAt(1, 1), 50);
  assert.equal(room.heightAt(0, 0), 40);
});

test('a ramp runs evenly between its ends and holds beyond them in an area', () => {
  const { room } = flatRoom(9, 3);
  const from = { x: 0, y: 1, level: 40 }, to = { x: 8, y: 1, level: 48 };
  const band = rampPixels(room, from, to, { width: 1 });
  assert.deepEqual(band.map((p) => p.level), [40, 41, 42, 43, 44, 45, 46, 47, 48]);
  const area = rampPixels(room, { x: 2, y: 1, level: 40 }, { x: 6, y: 1, level: 44 }, { area: { x0: 0, y0: 0, x1: 8, y1: 2 } });
  assert.equal(area.length, 27);
  applyRamp(room, area);
  assert.deepEqual([0, 2, 4, 6, 8].map((x) => room.heightAt(x, 0)), [40, 40, 42, 44, 44]);
});

test('copied areas carry their levels, and resizing keeps the layer the room\'s size', () => {
  const { room } = flatRoom(4, 4);
  room.heights[5] = 47;
  const clip = copyArea(room, { x0: 1, y0: 1, x1: 1, y1: 1 });
  pasteClip(room, clip, 3, 3, () => 0);
  assert.equal(room.heightAt(3, 3), 47);
  room.resize(6, 6, [0, 0]);
  assert.equal(room.heights.length, 36);
  assert.equal(room.heightAt(3, 3), 47);
  assert.equal(room.heightAt(5, 5), 0);
  const snapshot = room.snapshot();
  room.heights = null;
  room.restore(snapshot);
  assert.equal(room.heightAt(3, 3), 47);
});

test('trimming crops to the opaque pixels and markers, moving markers and heights', () => {
  const room = new Room('t', 'forest', 10, 8);
  const floor = room.entryFor('grass', false, '#00ff00');
  for (let y = 2; y <= 5; y++) for (let x = 3; x <= 6; x++) room.put(x, y, floor);
  room.ensureHeights(42);
  room.heights[4 * 10 + 5] = 44;
  room.markers = [{ type: 'chest', at: [4, 3], facing: 's' }];
  const bounds = room.trim();
  assert.deepEqual([bounds.x0, bounds.y0, bounds.x1, bounds.y1, bounds.markersOutside], [3, 2, 6, 5, 0]);
  assert.deepEqual([room.width, room.height], [4, 4]);
  assert.deepEqual(room.markers[0].at, [1, 1]);
  assert.equal(room.heightAt(2, 2), 44);
  assert.ok(room.pixels.every((p) => p === floor));
  assert.equal(room.trim(), null);
  room.markers.push({ type: 'spawn_group', at: [5, 1], radius: 2 });
  assert.equal(room.trim().markersOutside, 1);
  assert.deepEqual([room.width, room.height], [6, 4]);
  assert.equal(new Room('e', 'forest', 3, 3).trim(), null);
});

test('a connector clip holds its pixels, and depth brings the room behind it', () => {
  const room = new Room('t', 'forest', 6, 5);
  const wall = room.entryFor('forest.dense_forest', false, '#000000');
  const floor = room.entryFor('forest.grass', false, '#00aa00');
  const seam = room.entryFor('forest.grass', true, '#00ff00');
  room.pixels.fill(wall);
  for (let y = 1; y < 5; y++) for (let x = 2; x <= 3; x++) room.put(x, y, floor);
  room.put(2, 0, seam);
  room.put(3, 0, seam);
  const [connector] = findConnectors(room);
  assert.equal(connector.facing, 'n');
  const flat = connectorClip(room, connector);
  assert.deepEqual([flat.w, flat.h], [2, 1]);
  assert.ok(flat.cells.every((c) => c.connector && c.tile === 'forest.grass'));
  const deep = connectorClip(room, connector, 2);
  assert.deepEqual([deep.w, deep.h], [2, 3]);
  assert.deepEqual(deep.cells.map((c) => c.connector), [true, true, false, false, false, false]);
  assert.ok(deep.cells.every((c) => c.level === undefined));
  // Turned a quarter, it becomes an east-facing strip: 3 wide, 2 tall, connector on the right.
  const turned = orientClip(deep, 'turn');
  assert.deepEqual([turned.w, turned.h], [3, 2]);
  assert.deepEqual(turned.cells.map((c) => c.connector), [false, false, true, false, false, true]);
});
