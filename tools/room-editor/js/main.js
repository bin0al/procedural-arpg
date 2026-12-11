// The room editor's page: wires the project, the room model, the canvas, the tools and
// the panels together. See docs/systems/room-editor.md.
import { Project } from './project.js';
import { History } from './history.js';
import { View } from './view.js';
import { Validator } from './validator.js';
import { Room, DEFAULT_RADIUS, FACINGS } from './format.js';
import { stamp, line, fillRect, floodFill } from './tools.js';
import { findConnectors, describeTiles, partnersOf } from './connectors.js';

const $ = (id) => document.getElementById(id);

/** A small element builder: el('button', {class: 'x', onclick}, 'text', child). */
function el(tag, props = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (value === undefined || value === null) continue;
    if (key === 'class') node.className = value;
    else if (key.startsWith('on')) node.addEventListener(key.slice(2), value);
    else if (key.includes('-')) node.setAttribute(key, value);
    else node[key] = value;
  }
  node.append(...children.flat().filter((c) => c !== null && c !== undefined && c !== false));
  return node;
}

const LAST_ROOM_KEY = 'room-editor.last-room';
const NAME_PATTERN = /^[A-Za-z0-9_-]+$/;
const FACING_NAMES = { n: 'north', e: 'east', s: 'south', w: 'west' };

const project = new Project();
const history = new History();
const view = new View($('canvas'));
const state = {
  room: null,
  /** The room isn't on disk yet (made with New room). */
  unsaved: false,
  dirty: false,
  tool: 'pencil',
  lastPaintTool: 'pencil',
  brush: 1,
  tile: null,
  connector: false,
  selectedMarker: -1,
  /** A marker type waiting for a click on the canvas. */
  placing: null,
  connectors: [],
  partners: [],
  focusConnector: -1,
  errors: [],
  checked: false,
};

// ---------------------------------------------------------------- messages

let messageTimer = 0;
function say(text, kind = '') {
  const box = $('message');
  box.textContent = text;
  box.className = kind;
  clearTimeout(messageTimer);
  if (kind !== 'error') messageTimer = setTimeout(() => (box.textContent = ''), 4000);
}

// ---------------------------------------------------------------- validator

const validator = new Validator((validatorState, detail) => {
  const pill = $('validator-state');
  pill.className = 'pill ' + validatorState;
  pill.textContent = validatorState === 'ready' ? 'Validator: ready' : validatorState === 'failed' ? 'Validator: unavailable' : 'Validator: starting…';
  pill.title = detail || (validatorState === 'ready' ? "The game's own room checks (RoomLoader) run as you edit." : '');
  if (validatorState === 'ready') scheduleCheck(0);
  else renderProblems();
});

let checkTimer = 0;
function scheduleCheck(delay = 350) {
  clearTimeout(checkTimer);
  checkTimer = setTimeout(runCheck, delay);
}

async function runCheck() {
  const room = state.room;
  if (!room) return;
  try {
    const others = await project.connectorsOf(room.set, room.id);
    if (room !== state.room) return;
    state.partners = state.connectors.map((c) => partnersOf(c, others));
    renderConnectors();
    if (validator.state !== 'ready') return;
    const { png, sidecar } = await project.encode(room);
    const errors = await validator.check(room.set, room.name, png, sidecar, project.tileSets);
    if (errors === null || room !== state.room) return;
    state.errors = errors;
    state.checked = true;
    renderProblems();
    updateOverlay();
  } catch (error) {
    say(`Couldn't check the room: ${error.message}`, 'error');
  }
}

// ---------------------------------------------------------------- project and rooms

async function openFolder(handle) {
  try {
    await project.openFolder(handle);
    await projectOpened();
  } catch (error) {
    if (error.name !== 'AbortError') say(error.message, 'error');
  }
}

async function projectOpened() {
  $('project-name').textContent = project.mode === 'folder' ? project.name : `${project.name} (saving downloads)`;
  $('reopen').hidden = true;
  $('new-room').disabled = false;
  $('reload').disabled = project.mode !== 'folder';
  $('save').textContent = project.mode === 'folder' ? 'Save' : 'Download';
  const problems = project.tileSets.filter((s) => s.error).map((s) => s.error);
  if (problems.length) say(problems.join('; '), 'error');
  renderRoomList();
  const last = localStorage.getItem(LAST_ROOM_KEY);
  const [set, name] = last ? last.split('/') : [];
  if (set && project.exists(set, name)) await openRoom(set, name);
  else if (project.sets.length && project.rooms.get(project.sets[0]).length) await openRoom(project.sets[0], project.rooms.get(project.sets[0])[0]);
}

function confirmDiscard() {
  return !state.dirty || confirm(`${state.room.id} has unsaved changes. Discard them?`);
}

async function openRoom(set, name) {
  if (!confirmDiscard()) return;
  try {
    const room = await project.loadRoom(set, name);
    setRoom(room, false);
    localStorage.setItem(LAST_ROOM_KEY, room.id);
  } catch (error) {
    say(`Couldn't open ${set}/${name}: ${error.message}`, 'error');
  }
}

function setRoom(room, unsaved) {
  state.room = room;
  state.unsaved = unsaved;
  state.dirty = unsaved;
  state.selectedMarker = -1;
  state.placing = null;
  state.errors = [];
  state.checked = false;
  state.partners = [];
  state.focusConnector = -1;
  history.clear();
  const tiles = setTiles(room.set);
  if (!tiles.some((t) => t.id === state.tile)) {
    state.tile = (tiles.find((t) => t.walkable) || tiles[0])?.id ?? null;
    state.connector = false;
  }
  $('welcome').hidden = true;
  $('save').disabled = false;
  state.connectors = findConnectors(room);
  view.setRoom(room);
  for (const notice of room.notices) say(notice);
  refreshAll();
  scheduleCheck(0);
}

function setTiles(set) {
  return [...project.tiles.values()].filter((t) => t.set === set);
}

async function save() {
  const room = state.room;
  if (!room) return;
  try {
    await project.save(room);
    state.dirty = false;
    state.unsaved = false;
    localStorage.setItem(LAST_ROOM_KEY, room.id);
    say(project.mode === 'folder' ? `Saved content/rooms/${room.id}.png and .json` : `Downloaded ${room.name}.png and ${room.name}.json`, 'ok');
    renderRoomList();
    scheduleCheck(0);
  } catch (error) {
    say(`Couldn't save: ${error.message}`, 'error');
  }
}

async function reload() {
  if (!confirmDiscard()) return;
  const current = state.room && !state.unsaved ? [state.room.set, state.room.name] : null;
  try {
    await project.reload();
    state.dirty = false;
    renderRoomList();
    if (current && project.exists(...current)) await openRoom(...current);
    say('Reloaded from disk.', 'ok');
  } catch (error) {
    say(`Couldn't reload: ${error.message}`, 'error');
  }
}

// ---------------------------------------------------------------- edits

/** Call after an edit that's done (end of a stroke, a field change, undo). */
function changed({ pixels = true } = {}) {
  state.dirty = true;
  if (pixels) {
    view.invalidate();
    state.connectors = findConnectors(state.room);
    state.partners = [];
  }
  state.selectedMarker = Math.min(state.selectedMarker, state.room.markers.length - 1);
  refreshAll();
  scheduleCheck();
}

/** Records an undo step, runs `edit`, and drops the step if `edit` returns false. */
function edit(fn, options) {
  history.record(state.room);
  if (fn() === false) {
    history.drop();
    return;
  }
  changed(options);
}

function paintEntry() {
  if (state.tool === 'eraser') return -1;
  if (!state.tile) {
    say('Pick a tile first.', 'error');
    return null;
  }
  return state.room.entryFor(state.tile, state.connector, project.colorFor(state.room, state.tile, state.connector));
}

function undo() {
  if (state.room && history.undo(state.room)) changed();
}

function redo() {
  if (state.room && history.redo(state.room)) changed();
}

function selectTile(tile, connector) {
  state.tile = tile;
  state.connector = connector;
  if (!['pencil', 'rect', 'fill'].includes(state.tool)) setTool(state.lastPaintTool === 'eraser' ? 'pencil' : state.lastPaintTool);
  renderPalette();
}

function setTool(tool) {
  if (tool !== state.tool && ['pencil', 'eraser', 'rect', 'fill'].includes(tool)) state.lastPaintTool = tool;
  state.tool = tool;
  if (tool !== 'marker') state.placing = null;
  for (const button of document.querySelectorAll('[data-tool]')) button.classList.toggle('active', button.dataset.tool === tool);
  $('canvas').style.cursor = tool === 'marker' ? (state.placing ? 'copy' : 'default') : 'crosshair';
  updateOverlay();
}

function pick(x, y) {
  const entry = state.room.entry(x, y);
  if (!entry) say('That pixel is transparent (outside the room).');
  else if (!entry.tile) say(`${entry.color} isn't in the palette: give it a tile under Tiles.`, 'error');
  else selectTile(entry.tile, entry.connector);
}

function startPlacing(type) {
  if (!state.room) return;
  setTool('marker');
  state.placing = type;
  $('canvas').style.cursor = 'copy';
  say(`Click in the room to place the ${type === 'chest' ? 'chest' : 'spawn group'} (Esc cancels).`);
}

function deleteMarker(index) {
  edit(() => {
    state.room.markers.splice(index, 1);
    if (state.selectedMarker >= index) state.selectedMarker--;
  }, { pixels: false });
}

// ---------------------------------------------------------------- canvas input

const canvas = $('canvas');
let drag = null;
let spaceDown = false;

function pixelAt(event) {
  const rect = canvas.getBoundingClientRect();
  const p = view.toRoom(event.clientX - rect.left, event.clientY - rect.top);
  return { x: Math.floor(p.x), y: Math.floor(p.y), fx: p.x, fy: p.y };
}

function hitMarker(p) {
  const reach = Math.max(0.8, 10 / view.zoom);
  const markers = state.room.markers;
  for (let i = markers.length - 1; i >= 0; i--) {
    const [mx, my] = markers[i].at;
    if (Math.hypot(p.fx - (mx + 0.5), p.fy - (my + 0.5)) <= reach) return i;
  }
  return -1;
}

canvas.addEventListener('contextmenu', (event) => event.preventDefault());

canvas.addEventListener('pointerdown', (event) => {
  const room = state.room;
  if (!room) return;
  canvas.setPointerCapture(event.pointerId);
  const p = pixelAt(event);
  if (event.button === 1 || event.button === 2 || spaceDown) {
    drag = { kind: 'pan', x: event.clientX, y: event.clientY };
    canvas.style.cursor = 'grabbing';
    return;
  }
  if (event.button !== 0) return;
  if (event.altKey || state.tool === 'eyedropper') {
    pick(p.x, p.y);
    return;
  }
  if (state.tool === 'pencil' || state.tool === 'eraser') {
    history.record(room);
    const entry = paintEntry();
    if (entry === null) {
      history.drop();
      return;
    }
    drag = { kind: 'paint', entry, last: p, changed: stamp(room, p.x, p.y, state.brush, entry) };
    view.invalidate();
  } else if (state.tool === 'rect') {
    drag = { kind: 'rect', start: p };
    view.overlay.rect = [p.x, p.y, p.x, p.y];
    view.render();
  } else if (state.tool === 'fill') {
    edit(() => {
      const entry = paintEntry();
      return entry !== null && floodFill(room, p.x, p.y, entry);
    });
  } else if (state.tool === 'marker') {
    if (state.placing) {
      if (!room.inBounds(p.x, p.y)) return;
      const marker = state.placing === 'chest' ? { type: 'chest', at: [p.x, p.y], facing: 's' } : { type: 'spawn_group', at: [p.x, p.y], radius: DEFAULT_RADIUS };
      state.placing = null;
      setTool('marker');
      say('');
      edit(() => {
        room.markers.push(marker);
        state.selectedMarker = room.markers.length - 1;
      }, { pixels: false });
      return;
    }
    state.selectedMarker = hitMarker(p);
    if (state.selectedMarker >= 0) drag = { kind: 'marker', index: state.selectedMarker, recorded: false };
    renderMarkers();
    updateOverlay();
  }
});

canvas.addEventListener('pointermove', (event) => {
  if (!state.room) return;
  const p = pixelAt(event);
  view.overlay.hover = { x: p.x, y: p.y };
  showStatus(p);
  if (!drag) {
    view.render();
    return;
  }
  const room = state.room;
  if (drag.kind === 'pan') {
    view.pan(event.clientX - drag.x, event.clientY - drag.y);
    drag.x = event.clientX;
    drag.y = event.clientY;
  } else if (drag.kind === 'paint') {
    drag.changed = line(room, drag.last.x, drag.last.y, p.x, p.y, state.brush, drag.entry) || drag.changed;
    drag.last = p;
    view.invalidate();
  } else if (drag.kind === 'rect') {
    view.overlay.rect = [drag.start.x, drag.start.y, p.x, p.y];
    view.render();
  } else if (drag.kind === 'marker') {
    const marker = room.markers[drag.index];
    const x = Math.max(0, Math.min(room.width - 1, p.x)), y = Math.max(0, Math.min(room.height - 1, p.y));
    if (marker.at[0] !== x || marker.at[1] !== y) {
      if (!drag.recorded) {
        history.record(room);
        drag.recorded = true;
      }
      marker.at = [x, y];
      view.render();
    }
  }
});

function endDrag(event) {
  if (!drag) return;
  const finished = drag;
  drag = null;
  const room = state.room;
  if (finished.kind === 'pan') {
    setTool(state.tool);
  } else if (finished.kind === 'paint') {
    if (finished.changed) changed();
    else history.drop();
  } else if (finished.kind === 'rect') {
    const [x0, y0, x1, y1] = view.overlay.rect;
    view.overlay.rect = null;
    if (event.type === 'pointercancel') return view.render();
    edit(() => {
      const entry = paintEntry();
      return entry !== null && fillRect(room, x0, y0, x1, y1, entry);
    });
    view.render();
  } else if (finished.kind === 'marker' && finished.recorded) {
    changed({ pixels: false });
  }
}

canvas.addEventListener('pointerup', endDrag);
canvas.addEventListener('pointercancel', endDrag);
canvas.addEventListener('pointerleave', () => {
  view.overlay.hover = null;
  view.render();
  showStatus(null);
});

canvas.addEventListener('wheel', (event) => {
  if (!state.room) return;
  event.preventDefault();
  const rect = canvas.getBoundingClientRect();
  const delta = event.deltaMode === 1 ? event.deltaY * 33 : event.deltaY;
  view.zoomAt(Math.exp(-delta * 0.002), event.clientX - rect.left, event.clientY - rect.top);
  showRoomStatus();
}, { passive: false });

document.addEventListener('keydown', (event) => {
  const key = event.key.toLowerCase();
  const ctrl = event.ctrlKey || event.metaKey;
  if (ctrl && key === 's') {
    event.preventDefault();
    save();
    return;
  }
  if (event.target.closest('input, select, textarea, dialog')) {
    if (event.key === 'Escape' && !event.target.closest('dialog')) event.target.blur();
    return;
  }
  if (ctrl && key === 'z') {
    event.preventDefault();
    if (event.shiftKey) redo();
    else undo();
    return;
  }
  if (ctrl && key === 'y') {
    event.preventDefault();
    redo();
    return;
  }
  if (ctrl || event.altKey) return;
  const tools = { b: 'pencil', e: 'eraser', r: 'rect', g: 'fill', i: 'eyedropper', v: 'marker' };
  if (tools[key]) setTool(tools[key]);
  else if (key === 'x' && state.tile) selectTile(state.tile, !state.connector);
  else if (key === '[') setBrush(state.brush - 1);
  else if (key === ']') setBrush(state.brush + 1);
  else if (key === '0') view.fit();
  else if (key === 'c') toggle('show-connectors');
  else if (key === 'h') toggle('show-radii');
  else if ((key === 'delete' || key === 'backspace') && state.selectedMarker >= 0) deleteMarker(state.selectedMarker);
  else if (key === 'escape') {
    state.placing = null;
    setTool(state.tool);
  } else if (key === ' ') {
    spaceDown = true;
    canvas.style.cursor = 'grab';
    event.preventDefault();
  } else return;
  event.preventDefault();
});

document.addEventListener('keyup', (event) => {
  if (event.key === ' ') {
    spaceDown = false;
    setTool(state.tool);
  }
});

function toggle(id) {
  $(id).checked = !$(id).checked;
  updateOverlay();
}

function setBrush(size) {
  state.brush = Math.max(1, Math.min(32, size | 0 || 1));
  $('brush').value = state.brush;
  updateOverlay();
}

// ---------------------------------------------------------------- rendering

function refreshAll() {
  renderRoomList();
  renderPalette();
  renderProps();
  renderMarkers();
  renderConnectors();
  renderProblems();
  updateOverlay();
  showRoomStatus();
  $('undo').disabled = !history.canUndo;
  $('redo').disabled = !history.canRedo;
}

function updateOverlay() {
  const o = view.overlay;
  o.tool = state.tool;
  o.brush = state.brush;
  o.connectors = state.connectors;
  o.focusConnector = state.focusConnector;
  o.showConnectors = $('show-connectors').checked;
  o.showRadii = $('show-radii').checked;
  o.selectedMarker = state.selectedMarker;
  o.errorPixels = state.errors.flatMap(coordinates);
  o.walkable = (tile) => project.tiles.get(tile)?.walkable === true;
  view.render();
}

function coordinates(error) {
  return [...error.matchAll(/\[(\d+), (\d+)\]/g)].map((m) => [Number(m[1]), Number(m[2])]);
}

function showStatus(p) {
  const room = state.room;
  if (!p || !room || !room.inBounds(p.x, p.y)) {
    $('status-pos').textContent = '';
    $('status-tile').textContent = '';
    return;
  }
  $('status-pos').textContent = `${p.x}, ${p.y}`;
  const entry = room.entry(p.x, p.y);
  if (!entry) $('status-tile').textContent = 'outside';
  else {
    const tile = project.tiles.get(entry.tile);
    const name = entry.tile ? tile?.name || entry.tile : 'not in the palette';
    $('status-tile').textContent = `${name}${entry.connector ? ' (connector)' : ''} · ${entry.color}`;
  }
}

function showRoomStatus() {
  const room = state.room;
  $('status-room').textContent = room ? `${room.id} · ${room.width} × ${room.height} m · ${Math.round(view.zoom * 100)}%` : '';
}

function renderRoomList() {
  const list = $('room-list');
  list.replaceChildren();
  const sets = new Map(project.rooms);
  if (state.room && state.unsaved) sets.set(state.room.set, [...new Set([...(sets.get(state.room.set) || []), state.room.name])].sort());
  for (const [set, names] of sets) {
    list.append(el('div', { class: 'set', textContent: set }));
    for (const name of names) {
      const current = state.room?.set === set && state.room?.name === name;
      const label = name + (current && state.dirty ? ' •' : '');
      list.append(el('button', { type: 'button', class: current ? 'current' : '', textContent: label, title: current && state.dirty ? 'Unsaved changes' : '', onclick: () => current || openRoom(set, name) }));
    }
  }
  if (!sets.size) list.append(el('p', { class: 'hint', textContent: project.mode ? 'No rooms yet: make one with New room.' : 'Open the project folder to list its rooms.' }));
}

function renderPalette() {
  const box = $('palette');
  box.replaceChildren();
  const room = state.room;
  if (!room) return;
  const tiles = setTiles(room.set);
  if (!tiles.length) {
    box.append(el('p', { class: 'hint', textContent: `No tile set "${room.set}": it should be data/tiles/${room.set}.json.` }));
  }
  for (const tile of tiles) {
    const swatch = (connector) => {
      const color = project.colorFor(room, tile.id, connector);
      const selected = state.tile === tile.id && state.connector === connector;
      return el('button', {
        type: 'button',
        class: 'swatch' + (connector ? ' connector' : '') + (selected ? ' selected' : ''),
        title: `${tile.name}${connector ? ' connector' : ''}: ${color}`,
        onclick: () => selectTile(tile.id, connector),
      }, el('span', { class: 'chip', style: `background-color: ${color}` }), connector ? 'Conn.' : 'Tile');
    };
    const traits = [tile.walkable ? 'walkable' : 'not walkable', tile.blocksSight ? 'blocks sight' : null, tile.material].filter(Boolean).join(', ');
    box.append(el('div', { class: 'tile-row' }, el('div', { class: 'tile-name', textContent: tile.name }, el('small', { textContent: traits })), swatch(false), swatch(true)));
  }
  // Colours in the image that the sidecar doesn't name (e.g. painted elsewhere).
  const used = room.usedEntries();
  const unknown = room.entries.map((entry, index) => ({ entry, index })).filter(({ entry, index }) => !entry.tile && used.has(index));
  if (unknown.length) {
    const section = el('div', { class: 'unknown' }, el('p', { class: 'error', textContent: 'Colours with no tile:' }));
    for (const { entry } of unknown) {
      const select = el('select', { onchange: () => {
        const [tile, connector] = select.value.split('|');
        edit(() => {
          entry.tile = tile;
          entry.connector = connector === 'true';
        });
      } }, el('option', { value: '', textContent: 'Assign a tile…' }));
      for (const tile of tiles) {
        select.append(el('option', { value: `${tile.id}|false`, textContent: tile.name }), el('option', { value: `${tile.id}|true`, textContent: `${tile.name} (connector)` }));
      }
      section.append(el('div', { class: 'row' }, el('span', { class: 'chip', style: `background-color: ${entry.color}` }), el('code', { textContent: entry.color }), select));
    }
    box.append(section);
  }
}

function renderProps() {
  const box = $('props');
  box.replaceChildren();
  const room = state.room;
  if (!room) return;
  const number = (value, onchange, props = {}) => el('input', { type: 'number', value: value ?? '', onchange, ...props });
  box.append(
    el('div', { class: 'row' }, el('span', { textContent: `${room.width} × ${room.height} m` }), el('button', { type: 'button', textContent: 'Resize…', onclick: openResize })),
    el('label', { title: 'How likely the layout generator is to pick this room (relative to the set)' }, 'Weight', number(room.weight, (e) => {
      const value = Number(e.target.value);
      edit(() => (room.weight = value), { pixels: false });
    }, { min: 0, step: 'any' })),
    el('label', { title: 'The most times one layout may use this room; empty means no limit' }, 'Max count', number(room.maxCount, (e) => {
      const value = e.target.value === '' ? null : Number(e.target.value);
      edit(() => (room.maxCount = value), { pixels: false });
    }, { min: 1, step: 1, placeholder: 'no limit' })),
    el('label', { title: 'Where this room leads (an exit room), e.g. village_a; empty for none' }, 'Exit', el('input', { type: 'text', value: room.exit, placeholder: 'none', onchange: (e) => {
      const value = e.target.value.trim();
      edit(() => (room.exit = value), { pixels: false });
    } })),
    el('label', { title: 'Players respawn here' }, 'Checkpoint', el('input', { type: 'checkbox', checked: room.tags.includes('checkpoint'), onchange: (e) => {
      const on = e.target.checked;
      edit(() => (room.tags = on ? [...room.tags, 'checkpoint'] : room.tags.filter((t) => t !== 'checkpoint')), { pixels: false });
    } })),
  );
}

function renderMarkers() {
  const box = $('markers');
  box.replaceChildren();
  const room = state.room;
  if (!room) return;
  if (!room.markers.length) box.append(el('p', { class: 'hint', textContent: 'No markers yet.' }));
  room.markers.forEach((marker, index) => {
    const setField = (fn) => edit(fn, { pixels: false });
    const coord = (axis) => el('input', { type: 'number', value: marker.at[axis], title: axis ? 'y' : 'x', onchange: (e) => {
      const value = Number(e.target.value) | 0;
      setField(() => (marker.at = axis ? [marker.at[0], value] : [value, marker.at[1]]));
    } });
    const fields = el('div', { class: 'fields' }, el('span', { textContent: marker.type === 'spawn_group' ? 'Spawn' : marker.type === 'chest' ? 'Chest' : marker.type }), coord(0), coord(1));
    if (marker.type === 'spawn_group') {
      fields.append(el('label', { title: 'Radius in metres' }, 'r ', el('input', { type: 'number', min: 0, value: marker.radius ?? '', onchange: (e) => {
        const value = Number(e.target.value);
        setField(() => (marker.radius = value));
      } })));
    } else if (marker.type === 'chest') {
      const select = el('select', { title: 'Facing', onchange: () => setField(() => (marker.facing = select.value)) }, FACINGS.map((f) => el('option', { value: f, textContent: FACING_NAMES[f], selected: marker.facing === f })));
      fields.append(select);
    }
    box.append(el('div', {
      class: 'marker-row' + (index === state.selectedMarker ? ' selected' : ''),
      onclick: (e) => {
        if (e.target.closest('input, select, button')) return;
        state.selectedMarker = index;
        renderMarkers();
        updateOverlay();
      },
    }, el('span', { class: 'num', textContent: index + 1 }), fields, el('button', { type: 'button', class: 'remove', title: 'Delete marker', textContent: '×', onclick: () => deleteMarker(index) })));
  });
}

function renderConnectors() {
  const box = $('connectors');
  box.replaceChildren();
  const room = state.room;
  if (!room) return;
  if (!state.connectors.length) box.append(el('p', { class: 'hint', textContent: 'No connectors: paint with a tile\'s Conn. colour along the room\'s edge.' }));
  state.connectors.forEach((connector, index) => {
    const partners = state.partners[index];
    let joins;
    if (!connector.touchesOutside) joins = el('div', { class: 'joins none', textContent: "Doesn't touch the outside." });
    else if (!partners) joins = el('div', { class: 'joins', textContent: 'Finding partners…' });
    else if (!partners.length) joins = el('div', { class: 'joins none', textContent: `No room in ${room.set} joins this one.` });
    else joins = el('div', { class: 'joins', textContent: 'Joins ' + partners.map((p) => `${p.room} #${p.index + 1}`).join(', ') });
    box.append(el('div', {
      class: 'connector-row',
      title: 'Click to centre on it',
      onmouseenter: () => {
        state.focusConnector = index;
        updateOverlay();
      },
      onmouseleave: () => {
        state.focusConnector = -1;
        updateOverlay();
      },
      onclick: () => view.centreOn(connector.bounds.x + connector.bounds.w / 2, connector.bounds.y + connector.bounds.h / 2),
    }, el('div', {}, el('strong', { textContent: `#${index + 1} ` }), `${connector.facing ? FACING_NAMES[connector.facing] : 'no side'}, ${connector.pixels.length} px`), el('div', { textContent: describeTiles(connector) }), joins));
  });
}

function renderProblems() {
  const box = $('problems');
  box.replaceChildren();
  const room = state.room;
  if (!room) return;
  for (const notice of room.notices) box.append(el('p', { class: 'notice', textContent: notice }));
  if (validator.state === 'failed') {
    box.append(el('p', { class: 'hint', textContent: `The validator isn't running (${$('validator-state').title}) Save and run the room check instead.` }));
    return;
  }
  if (!state.checked) {
    box.append(el('p', { class: 'hint', textContent: validator.state === 'ready' ? 'Checking…' : 'Waiting for the validator to start…' }));
    return;
  }
  if (!state.errors.length) box.append(el('p', { class: 'ok', textContent: 'No problems: this room loads in the game.' }));
  for (const error of state.errors) {
    const text = error.replace(/^[^:]*: /, '').replace(/marker (\d+)/, (_, n) => `marker ${Number(n) + 1}`);
    const at = coordinates(error)[0];
    box.append(el('button', { type: 'button', class: 'problem', textContent: text, title: at ? 'Click to centre on it' : error, onclick: () => at && view.centreOn(at[0], at[1]) }));
  }
}

// ---------------------------------------------------------------- dialogs

function openNewRoom() {
  if (!confirmDiscard()) return;
  const sets = [...new Set([...project.tileSets.map((s) => s.name), ...project.sets])].sort();
  const setSelect = $('new-set');
  setSelect.replaceChildren(...sets.map((s) => el('option', { value: s, textContent: s, selected: s === state.room?.set })));
  const fillChoices = () => {
    const tiles = setTiles(setSelect.value);
    $('new-fill').replaceChildren(el('option', { value: '', textContent: 'nothing (transparent)' }), ...tiles.map((t) => el('option', { value: t.id, textContent: t.name, selected: !t.walkable && t === tiles.find((x) => !x.walkable) })));
  };
  setSelect.onchange = fillChoices;
  fillChoices();
  $('new-name').value = '';
  $('new-error').textContent = '';
  $('new-dialog').showModal();
}

$('new-form').addEventListener('submit', (event) => {
  const set = $('new-set').value;
  const name = $('new-name').value.trim();
  const width = Number($('new-width').value) | 0, height = Number($('new-height').value) | 0;
  let error = '';
  if (!set) error = 'There is no tile set to make a room for.';
  else if (!NAME_PATTERN.test(name)) error = 'Use letters, digits, _ and - only.';
  else if (project.exists(set, name)) error = `${set}/${name} already exists.`;
  else if (width < 1 || height < 1 || width > 512 || height > 512) error = 'Sizes go from 1 to 512.';
  if (error) {
    event.preventDefault();
    $('new-error').textContent = error;
    return;
  }
  const room = new Room(name, set, width, height);
  const fill = $('new-fill').value;
  if (fill) room.pixels.fill(room.entryFor(fill, false, project.colorFor(room, fill, false)));
  state.dirty = false;
  setRoom(room, true);
  say(`${room.id} isn't on disk until you save it.`);
});

$('new-cancel').addEventListener('click', () => $('new-dialog').close());

const ANCHORS = [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.5, 0.5], [1, 0.5], [0, 1], [0.5, 1], [1, 1]];
const ARROWS = ['↖', '↑', '↗', '←', '•', '→', '↙', '↓', '↘'];
let anchor = [0.5, 0.5];

function openResize() {
  const room = state.room;
  $('resize-width').value = room.width;
  $('resize-height').value = room.height;
  renderAnchor();
  $('resize-dialog').showModal();
}

function renderAnchor() {
  $('anchor').replaceChildren(...ANCHORS.map((a, i) => el('button', {
    type: 'button',
    textContent: ARROWS[i],
    class: a[0] === anchor[0] && a[1] === anchor[1] ? 'active' : '',
    onclick: () => {
      anchor = a;
      renderAnchor();
    },
  })));
}

$('resize-form').addEventListener('submit', (event) => {
  const width = Number($('resize-width').value) | 0, height = Number($('resize-height').value) | 0;
  if (width < 1 || height < 1 || width > 512 || height > 512) {
    event.preventDefault();
    return;
  }
  const room = state.room;
  if (width === room.width && height === room.height) return;
  edit(() => room.resize(width, height, anchor));
  view.fit();
});

$('resize-cancel').addEventListener('click', () => $('resize-dialog').close());

// ---------------------------------------------------------------- setup

for (const button of document.querySelectorAll('[data-tool]')) button.addEventListener('click', () => setTool(button.dataset.tool));
$('brush').addEventListener('change', (e) => setBrush(Number(e.target.value)));
$('undo').addEventListener('click', undo);
$('redo').addEventListener('click', redo);
$('show-connectors').addEventListener('change', updateOverlay);
$('show-radii').addEventListener('change', updateOverlay);
$('fit').addEventListener('click', () => {
  view.fit();
  showRoomStatus();
});
$('save').addEventListener('click', save);
$('reload').addEventListener('click', reload);
$('new-room').addEventListener('click', openNewRoom);
$('add-spawn').addEventListener('click', () => startPlacing('spawn_group'));
$('add-chest').addEventListener('click', () => startPlacing('chest'));

$('open-folder').addEventListener('click', async () => {
  if (!confirmDiscard()) return;
  try {
    await openFolder(await window.showDirectoryPicker({ id: 'room-editor', mode: 'readwrite' }));
  } catch (error) {
    if (error.name !== 'AbortError') say(error.message, 'error');
  }
});

$('open-files').addEventListener('change', async (event) => {
  if (!event.target.files.length || !confirmDiscard()) return;
  try {
    await project.openFiles(event.target.files);
    await projectOpened();
  } catch (error) {
    say(error.message, 'error');
  }
  event.target.value = '';
});

window.addEventListener('beforeunload', (event) => {
  if (state.dirty) event.preventDefault();
});

if (Project.canOpenFolders) {
  Project.lastFolder().then((handle) => {
    if (!handle || project.mode) return;
    const button = $('reopen');
    button.textContent = `Reopen ${handle.name}`;
    button.hidden = false;
    button.onclick = () => openFolder(handle);
  });
} else {
  $('open-folder').hidden = true;
  $('folder-hint').hidden = true;
  $('files-hint').hidden = false;
}

setTool('pencil');
