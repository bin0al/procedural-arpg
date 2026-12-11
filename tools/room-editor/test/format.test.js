// Room editor core against the real rooms in content/rooms/: PNG decode and encode,
// sidecar round trips, connectors. Run with `node --test` in tools/room-editor/.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { decodePng, encodePng } from '../js/png.js';
import { Room, roomFromFiles, roomRgba, serializeSidecar, sidecarPalette, sharedPalette, parseTileSet, suggestColor } from '../js/format.js';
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
  const tee = rooms.find((r) => r.name === 'Tee_ESW_1');
  const written = serializeSidecar(tee.room, sidecarPalette(tee.room, sharedPalette(rooms.map((r) => r.sidecar)), order));
  assert.match(written, /\n    "#043213": \{ "tile": "forest.dense_forest" \},\n/);
  assert.match(written, /\n    "#3c00ff": \{ "tile": "forest.dense_forest", "connector": true \}\n/);
  assert.match(written, /\n    \{ "type": "spawn_group", "at": \[73, 48\], "radius": 6 \},\n/);
  assert.match(written, /\n    \{ "type": "chest", "at": \[24, 44\], "facing": "w" \}\n  \],?\n/);
});

test('the shared palette fills in tiles a room does not paint', async () => {
  const order = await tileOrder();
  const rooms = await loadRooms();
  const shared = sharedPalette(rooms.map((r) => r.sidecar));
  const room = new Room('new_room', 'forest', 4, 1);
  room.put(0, 0, room.entryFor('forest.grass', true, shared.get('forest.grass|true')));
  const palette = sidecarPalette(room, shared, order);
  assert.equal(palette.length, 6, 'all six shared colours');
  assert.equal(palette[0][1].tile, 'forest.grass', 'what the room paints comes first');
  assert.deepEqual(palette.slice(1).map(([, e]) => e.connector), [false, false, false, true, true], 'then the rest, plain tiles first');
});

test('connectors and their partners in the real rooms', async () => {
  const rooms = await loadRooms();
  const found = rooms.map((r) => ({ room: r.name, tags: r.room.tags, connectors: findConnectors(r.room) }));
  const counts = Object.fromEntries(found.map((f) => [f.room, f.connectors.length]));
  const expected = { MixedTee_nES_1: 3, NarrowMaze_1: 4, Tee_ESW_1: 3, Village_A_Exit: 1 };
  for (const [room, count] of Object.entries(expected)) assert.equal(counts[room], count, room);
  const village = found.find((f) => f.room === 'Village_A_Exit').connectors[0];
  assert.equal(village.facing, 'n');
  assert.equal(describeTiles(village), 'dense_forest, grass ×9, dirt_path ×8, grass ×9, dense_forest');
  const asDrawn = partnersOf(village, FIXED, found.map((f) => ({ ...f, tags: FIXED })));
  assert.deepEqual(asDrawn.map((p) => p.room).sort(), ['MixedTee_nES_1', 'Tee_ESW_1'], 'as drawn: the south-facing wide connectors');
  const turned = partnersOf(village, [], found);
  assert.ok(turned.length > asDrawn.length, 'turning rooms finds more partners');
  for (const f of found) {
    for (const c of f.connectors) assert.ok(partnersOf(c, f.tags, found.filter((o) => o.room !== f.room)).length > 0, `${f.room} ${c.facing} has a partner`);
  }
  const tee = found.find((f) => f.room === 'Tee_ESW_1').connectors;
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
