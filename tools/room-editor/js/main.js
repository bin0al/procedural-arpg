// The room editor's page: wires the project, the room model, the canvas, the tools and
// the panels together. See docs/systems/room-editor.md.
import { Project } from './project.js';
import { History } from './history.js';
import { View, rampColor } from './view.js';
import { Validator } from './validator.js';
import { Room, DEFAULT_RADIUS, FACINGS, DEFAULT_LEVEL, HEIGHT_STEP } from './format.js';
import { stamp, line, fillRect, floodFill, pathPixels, paintPixels, copyArea, clearArea, orientClip, pasteClip, connectorClip, heightStamp, heightLine, heightRect, heightFill, heightPixels, rampPixels, applyRamp } from './tools.js';
import { findConnectors, describeTiles, partnersOf, describeOrientation } from './connectors.js';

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
const PAINT_TOOLS = ['pencil', 'eraser', 'rect', 'fill', 'path'];
/** Tools only for tiles, and only for heights. */
const TILE_ONLY_TOOLS = ['eraser'];
const HEIGHT_ONLY_TOOLS = ['raise', 'lower', 'ramp'];
/** What the brush does to a level in heights mode, by tool. */
const HEIGHT_BRUSHES = { pencil: () => state.level, raise: (level) => level + 1, lower: (level) => level - 1 };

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
  brushShape: 'square',
  tile: null,
  connector: false,
  /** Painting the height layer instead of tiles (T). */
  heightMode: false,
  /** The level height tools paint (grey level, HEIGHT_STEP metres each). */
  level: DEFAULT_LEVEL,
  selectedMarker: -1,
  /** A marker type waiting for a click on the canvas. */
  placing: null,
  /** The path being drawn: {points: [{x, y, in, out}], selected: {index, part} | null}. */
  path: null,
  /** The selected area {x0, y0, x1, y1}, inclusive. */
  selection: null,
  /** A paste being placed: {clip, x, y, lifted}. Lifted ones were cut out of this room. */
  floating: null,
  connectors: [],
  partners: [],
  /** The set's other rooms' connectors, {room, tags, connectors}, for the library. */
  others: [],
  /** How many pixels behind a library connector come with it. */
  libraryDepth: 0,
  focusConnector: -1,
  errors: [],
  checked: false,
};
/** Survives switching rooms, so areas copy between rooms. */
let clipboard = null;

// ---------------------------------------------------------------- messages

let messageTimer = 0;
function say(text, kind = '') {
  const box = $('message');
  box.textContent = text;
  box.className = kind;
  clearTimeout(messageTimer);
  if (kind !== 'error') messageTimer = setTimeout(() => (box.textContent = ''), 5000);
}

// ---------------------------------------------------------------- validator

const validator = new Validator((validatorState, detail) => {
  const pill = $('validator-state');
  pill.className = 'pill ' + validatorState;
  pill.textContent = validatorState === 'ready' ? 'Validator: ready' : validatorState === 'failed' ? 'Validator: unavailable' : 'Validator: starting…';
  pill.title = detail || (validatorState === 'ready' ? "The game's own room checks (RoomLoader) run as you edit." : '');
  if (validatorState === 'ready') {
    scheduleCheck(0);
    renderMarkers();
  } else renderProblems();
  placePreview();
});

// ---------------------------------------------------------------- 3D preview (E18b)

/** Opens or closes the 3D preview: the stage splits, and the validator's web build,
 * which builds each room it checks while previewing, shows in the right half. */
function setPreview(open) {
  validator.previewing = open;
  $('preview-toggle').setAttribute('aria-pressed', String(open));
  $('stage').classList.toggle('split', open);
  $('preview-pane').hidden = !open;
  placePreview();
  if (state.room) requestAnimationFrame(() => view.fit());
  if (open) scheduleCheck(0);
}

function placePreview() {
  const pane = $('preview-pane');
  const show = validator.previewing && validator.state === 'ready' && state.room;
  $('preview-hint').textContent = validator.state === 'failed' ? `The preview needs the web build, which isn't running (${$('validator-state').title})` : state.room ? 'Starting the web build…' : 'Open a room to preview it.';
  validator.showIn(show && !pane.hidden ? pane.getBoundingClientRect() : null);
}

new ResizeObserver(placePreview).observe($('preview-pane'));
window.addEventListener('resize', placePreview);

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
    state.others = others.slice();
    // A room can join another copy of itself, unless it may appear only once.
    if (room.maxCount !== 1) others.push({ room: `${room.name} (another copy)`, tags: room.tags, connectors: state.connectors });
    state.partners = state.connectors.map((c) => partnersOf(c, room.tags, others));
    renderConnectors();
    if (validator.state !== 'ready') return;
    const { png, sidecar, height } = await project.encode(room);
    if (room !== state.room) return;
    const errors = await validator.check(room.set, room.name, png, sidecar, project.tileSets, height);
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
  const notes = [project.tilesFrom === 'deployed' ? 'tile sets from the last push' : null, project.mode === 'files' ? 'saving downloads' : null].filter(Boolean);
  $('project-name').textContent = project.name + (notes.length ? ` (${notes.join(', ')})` : '');
  $('project-name').title = project.tilesFrom === 'deployed' ? "This folder has no data/tiles, so the tile sets are the ones deployed with the editor. Open the repository to use tile sets you haven't pushed yet." : '';
  $('reopen').hidden = true;
  $('new-room').disabled = false;
  $('reload').disabled = project.mode !== 'folder';
  $('save').textContent = project.mode === 'folder' ? 'Save' : 'Download';
  const problems = project.tileSets.filter((s) => s.error).map((s) => s.error);
  if (problems.length) say(problems.join('; '), 'error');
  state.dirty = false;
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
  state.path = null;
  state.selection = null;
  state.floating = null;
  state.errors = [];
  state.checked = false;
  state.partners = [];
  state.others = [];
  state.focusConnector = -1;
  history.clear();
  placePreview();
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
  if (state.floating) placeFloating();
  try {
    const note = await project.save(room);
    state.dirty = false;
    state.unsaved = false;
    localStorage.setItem(LAST_ROOM_KEY, room.id);
    say(`Saved ${project.savePath(room)}${note ? `, ${note}` : ''}`, 'ok');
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
function changed({ pixels = true, heights = false } = {}) {
  state.dirty = true;
  if (heights && !pixels) view.invalidate();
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
function edit(fn, options, meta = null) {
  history.record(state.room, meta);
  if (fn() === false) {
    history.drop();
    return false;
  }
  changed(options);
  return true;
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
  if (!state.room) return;
  if (state.floating) return cancelFloating();
  if (state.path?.points.length) {
    // While drawing a path, undo takes back its last point.
    state.path.points.pop();
    state.path.selected = null;
    if (!state.path.points.length) state.path = null;
    return updateOverlay();
  }
  const step = history.undo(state.room);
  if (!step) return;
  if (step.meta?.path) {
    state.path = { points: structuredClone(step.meta.path), selected: null };
    setTool('path');
    say('The path is back for editing: Enter draws it again, Esc drops it.');
  }
  changed();
}

function redo() {
  if (!state.room) return;
  const step = history.redo(state.room);
  if (!step) return;
  if (step.meta?.path) state.path = null;
  changed();
}

function selectTile(tile, connector) {
  if (state.heightMode) setHeightMode(false);
  state.tile = tile;
  state.connector = connector;
  if (!['pencil', 'rect', 'fill', 'path'].includes(state.tool)) setTool(state.lastPaintTool === 'eraser' ? 'pencil' : state.lastPaintTool);
  renderPalette();
  updateOverlay();
}

function setTool(tool) {
  // A tool the mode doesn't have falls back to the pencil.
  if ((state.heightMode ? TILE_ONLY_TOOLS : HEIGHT_ONLY_TOOLS).includes(tool)) tool = 'pencil';
  if (tool !== state.tool && PAINT_TOOLS.includes(tool) && !state.heightMode) state.lastPaintTool = tool;
  if (tool !== 'select' && state.floating) placeFloating();
  state.tool = tool;
  if (tool !== 'marker') state.placing = null;
  for (const button of document.querySelectorAll('[data-tool]')) button.classList.toggle('active', button.dataset.tool === tool);
  $('canvas').style.cursor = tool === 'marker' ? (state.placing ? 'copy' : 'default') : tool === 'select' ? 'cell' : 'crosshair';
  renderContext();
  updateOverlay();
}

function pick(x, y) {
  if (state.heightMode) {
    if (!state.room.entry(x, y)) return say('That pixel is transparent (outside the room).');
    return setLevel(state.room.heights ? state.room.heightAt(x, y) : state.level);
  }
  const entry = state.room.entry(x, y);
  if (!entry) say('That pixel is transparent (outside the room).');
  else if (!entry.tile) say(`${entry.color} isn't in the palette: give it a tile under Tiles.`, 'error');
  else selectTile(entry.tile, entry.connector);
}

// ---------------------------------------------------------------- heights

/** Switches between painting tiles and painting the height layer. */
function setHeightMode(on) {
  state.heightMode = on;
  view.heightMode = on;
  document.body.classList.toggle('heights', on);
  $('heights-toggle').setAttribute('aria-pressed', String(on));
  if (state.room) view.invalidate();
  setTool(state.tool);
  if (on && state.room && !state.room.heights) say('This room is flat (no height layer): painting a level adds one.');
}

function setLevel(level) {
  state.level = Math.max(0, Math.min(255, Math.round(Number(level)) || 0));
  $('level').value = state.level;
  $('level-metres').textContent = `${(state.level * HEIGHT_STEP).toFixed(2)} m`;
  updateOverlay();
}

/** Runs a height edit as one undo step, adding a flat layer first if the room has none. */
function editHeights(fn) {
  return edit(() => {
    const created = state.room.ensureHeights(DEFAULT_LEVEL);
    return fn() || created;
  }, { pixels: false, heights: true });
}

function describeHeights(room) {
  const range = room.heightRange();
  if (!room.heights) return 'Flat: no height layer';
  if (!range) return 'Height layer, but no floor yet';
  const levels = range.min === range.max ? `level ${range.min}` : `levels ${range.min}–${range.max}`;
  return `${levels}, ${((range.max - range.min) * HEIGHT_STEP).toFixed(2)} m of relief`;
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

// ---------------------------------------------------------------- paths

function commitPath() {
  const path = state.path;
  if (!path?.points.length) return;
  const pixels = pathPixels(path.points, state.brush, state.room.width, state.room.height);
  const painted = state.heightMode
    ? edit(() => {
      const created = state.room.ensureHeights(DEFAULT_LEVEL);
      return heightPixels(state.room, pixels, state.level) || created;
    }, { pixels: false, heights: true }, { path: structuredClone(path.points) })
    : edit(() => {
      const entry = paintEntry();
      return entry !== null && paintPixels(state.room, pixels, entry);
    }, undefined, { path: structuredClone(path.points) });
  if (painted) {
    state.path = null;
    say('Path drawn. Ctrl+Z brings it back for editing.');
  }
  renderContext();
  updateOverlay();
}

function cancelPath() {
  state.path = null;
  renderContext();
  updateOverlay();
}

function deletePathPoint() {
  const path = state.path;
  if (!path?.selected) return false;
  path.points.splice(path.selected.index, 1);
  path.selected = null;
  if (!path.points.length) state.path = null;
  renderContext();
  updateOverlay();
  return true;
}

/** The anchor or handle under a point: {index, part: 'anchor' | 'in' | 'out'} or null. */
function hitPath(p) {
  const reach = Math.max(0.6, 7 / view.zoom);
  const points = state.path?.points || [];
  for (let i = points.length - 1; i >= 0; i--) {
    const a = points[i];
    for (const part of ['in', 'out']) {
      const [dx, dy] = a[part];
      if ((dx || dy) && Math.hypot(p.fx - a.x - dx, p.fy - a.y - dy) <= reach) return { index: i, part };
    }
  }
  for (let i = points.length - 1; i >= 0; i--) {
    if (Math.hypot(p.fx - points[i].x, p.fy - points[i].y) <= reach) return { index: i, part: 'anchor' };
  }
  return null;
}

// ---------------------------------------------------------------- selection, copy, paste

const inArea = (area, x, y) => area && x >= area.x0 && x <= area.x1 && y >= area.y0 && y <= area.y1;

function copySelection() {
  if (!state.selection) return say('Select an area first (M).');
  clipboard = copyArea(state.room, state.selection);
  say(`Copied ${clipboard.w} × ${clipboard.h}${clipboard.markers.length ? ` and ${clipboard.markers.length} markers` : ''}.`);
}

function cutSelection() {
  if (!state.selection) return say('Select an area first (M).');
  clipboard = copyArea(state.room, state.selection);
  edit(() => clearArea(state.room, state.selection));
}

function paste() {
  if (!state.room) return;
  if (!clipboard) return say('Nothing copied yet.');
  floatClip(clipboard);
}

/** Starts placing a clip: at the cursor if it's over the room, else mid-view. */
function floatClip(clip, message = 'Drag the paste into place; R turns it, F mirrors it, Shift+F flips it; Enter places it.') {
  if (state.floating) placeFloating();
  const hover = view.overlay.hover;
  let centre;
  if (hover && state.room.inBounds(hover.x, hover.y)) centre = [hover.x, hover.y];
  else if (state.selection) centre = [state.selection.x0 + (clip.w >> 1), state.selection.y0 + (clip.h >> 1)];
  else {
    const p = view.toRoom(canvas.clientWidth / 2, canvas.clientHeight / 2);
    centre = [Math.floor(p.x), Math.floor(p.y)];
  }
  state.floating = { clip: structuredClone(clip), x: centre[0] - (clip.w >> 1), y: centre[1] - (clip.h >> 1), lifted: false };
  state.selection = null;
  setTool('select');
  say(message);
}

/** Cuts the selection out of the room so it can be dragged; one undo step with its placing. */
function liftSelection() {
  const area = state.selection;
  history.record(state.room);
  const clip = copyArea(state.room, area);
  clearArea(state.room, area);
  state.floating = { clip, x: area.x0, y: area.y0, lifted: true };
  state.selection = null;
  view.invalidate();
  renderContext();
}

function placeFloating() {
  const floating = state.floating;
  if (!floating) return;
  state.floating = null;
  const entryOf = (cell) => (cell.tile ? state.room.entryFor(cell.tile, cell.connector, project.colorFor(state.room, cell.tile, cell.connector)) : state.room.entryFor(null, false, cell.color));
  const place = () => pasteClip(state.room, floating.clip, floating.x, floating.y, entryOf);
  if (floating.lifted) {
    place();
    changed();
  } else {
    edit(place);
  }
  state.selection = { x0: Math.max(0, floating.x), y0: Math.max(0, floating.y), x1: Math.min(state.room.width - 1, floating.x + floating.clip.w - 1), y1: Math.min(state.room.height - 1, floating.y + floating.clip.h - 1) };
  if (state.selection.x0 > state.selection.x1 || state.selection.y0 > state.selection.y1) state.selection = null;
  renderContext();
  updateOverlay();
}

function cancelFloating() {
  const floating = state.floating;
  if (!floating) return;
  state.floating = null;
  if (floating.lifted) {
    // Put the cut-out area back as it was.
    history.revert(state.room);
    view.invalidate();
  }
  renderContext();
  updateOverlay();
}

function orientFloating(how) {
  const floating = state.floating;
  if (!floating) return;
  const cx = floating.x + floating.clip.w / 2, cy = floating.y + floating.clip.h / 2;
  floating.clip = orientClip(floating.clip, how);
  floating.x = Math.round(cx - floating.clip.w / 2);
  floating.y = Math.round(cy - floating.clip.h / 2);
  updateOverlay();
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
  if (event.altKey && state.tool !== 'path') {
    pick(p.x, p.y);
    return;
  }
  const tool = state.tool;
  if (state.heightMode && HEIGHT_BRUSHES[tool]) {
    history.record(room);
    const created = room.ensureHeights(DEFAULT_LEVEL);
    const touched = new Uint8Array(room.width * room.height);
    const apply = HEIGHT_BRUSHES[tool];
    drag = { kind: 'height', apply, touched, last: p, changed: heightStamp(room, p.x, p.y, state.brush, state.brushShape, apply, touched) || created };
    view.invalidate();
  } else if (state.heightMode && tool === 'ramp') {
    if (!room.entry(p.x, p.y)) return say('Start a ramp on the floor: drag from one level to another.');
    history.record(room);
    const created = room.ensureHeights(DEFAULT_LEVEL);
    const from = { x: p.x, y: p.y, level: room.heightAt(p.x, p.y) };
    drag = { kind: 'ramp', from, created };
    view.overlay.ramp = { from, to: from, pixels: [] };
    if (created) view.invalidate();
    else view.render();
  } else if (state.heightMode && tool === 'fill') {
    editHeights(() => heightFill(room, p.x, p.y, state.level));
  } else if (tool === 'eyedropper') {
    pick(p.x, p.y);
  } else if (tool === 'pencil' || tool === 'eraser') {
    history.record(room);
    const entry = paintEntry();
    if (entry === null) {
      history.drop();
      return;
    }
    drag = { kind: 'paint', entry, last: p, changed: stamp(room, p.x, p.y, state.brush, entry, state.brushShape) };
    view.invalidate();
  } else if (tool === 'rect') {
    drag = { kind: 'rect', start: p };
    view.overlay.rect = [p.x, p.y, p.x, p.y];
    view.render();
  } else if (tool === 'fill') {
    edit(() => {
      const entry = paintEntry();
      return entry !== null && floodFill(room, p.x, p.y, entry);
    });
  } else if (tool === 'path') {
    const hit = hitPath(p);
    if (hit) {
      state.path.selected = hit;
      drag = { kind: 'path', ...hit, independent: event.altKey };
    } else {
      // A new point at the end, on a pixel centre; dragging pulls out its handles.
      if (!state.path) state.path = { points: [], selected: null };
      const point = { x: p.x + 0.5, y: p.y + 0.5, in: [0, 0], out: [0, 0] };
      state.path.points.push(point);
      state.path.selected = { index: state.path.points.length - 1, part: 'anchor' };
      drag = { kind: 'path', index: state.path.points.length - 1, part: 'new' };
      renderContext();
    }
    updateOverlay();
  } else if (tool === 'select') {
    if (state.floating) {
      const f = state.floating;
      if (inArea({ x0: f.x, y0: f.y, x1: f.x + f.clip.w - 1, y1: f.y + f.clip.h - 1 }, p.x, p.y)) {
        drag = { kind: 'float', dx: p.x - f.x, dy: p.y - f.y };
        return;
      }
      placeFloating();
    }
    if (inArea(state.selection, p.x, p.y)) {
      liftSelection();
      drag = { kind: 'float', dx: p.x - state.floating.x, dy: p.y - state.floating.y };
      updateOverlay();
      return;
    }
    drag = { kind: 'select', start: p, moved: false };
    state.selection = null;
    updateOverlay();
  } else if (tool === 'marker') {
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
    drag.changed = line(room, drag.last.x, drag.last.y, p.x, p.y, state.brush, drag.entry, state.brushShape) || drag.changed;
    drag.last = p;
    view.invalidate();
  } else if (drag.kind === 'height') {
    drag.changed = heightLine(room, drag.last.x, drag.last.y, p.x, p.y, state.brush, state.brushShape, drag.apply, drag.touched) || drag.changed;
    drag.last = p;
    view.invalidate();
  } else if (drag.kind === 'ramp') {
    const x = Math.max(0, Math.min(room.width - 1, p.x)), y = Math.max(0, Math.min(room.height - 1, p.y));
    // The far end takes the level under it, so a ramp joins two levels already painted.
    const to = { x, y, level: room.entry(x, y) ? room.heightAt(x, y) : drag.from.level };
    view.overlay.ramp = { from: drag.from, to, pixels: rampPixels(room, drag.from, to, { area: state.selection, width: state.brush }) };
    view.render();
  } else if (drag.kind === 'rect') {
    view.overlay.rect = [drag.start.x, drag.start.y, p.x, p.y];
    view.render();
  } else if (drag.kind === 'path') {
    const point = state.path.points[drag.index];
    if (drag.part === 'anchor') {
      point.x = p.x + 0.5;
      point.y = p.y + 0.5;
    } else {
      // Handles mirror each other unless dragged with Alt.
      const offset = [p.fx - point.x, p.fy - point.y];
      const part = drag.part === 'new' ? 'out' : drag.part;
      const other = part === 'out' ? 'in' : 'out';
      point[part] = offset;
      if (!drag.independent || drag.part === 'new') point[other] = [-offset[0], -offset[1]];
    }
    updateOverlay();
  } else if (drag.kind === 'select') {
    drag.moved = drag.moved || p.x !== drag.start.x || p.y !== drag.start.y;
    const clamp = (v, max) => Math.max(0, Math.min(max - 1, v));
    state.selection = {
      x0: clamp(Math.min(drag.start.x, p.x), room.width), y0: clamp(Math.min(drag.start.y, p.y), room.height),
      x1: clamp(Math.max(drag.start.x, p.x), room.width), y1: clamp(Math.max(drag.start.y, p.y), room.height),
    };
    updateOverlay();
  } else if (drag.kind === 'float') {
    state.floating.x = p.x - drag.dx;
    state.floating.y = p.y - drag.dy;
    updateOverlay();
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
  } else if (finished.kind === 'height') {
    if (finished.changed) changed({ pixels: false, heights: true });
    else history.drop();
  } else if (finished.kind === 'ramp') {
    const ramp = view.overlay.ramp;
    view.overlay.ramp = null;
    const done = event.type !== 'pointercancel' && ramp && applyRamp(room, ramp.pixels);
    if (done || finished.created) {
      changed({ pixels: false, heights: true });
      if (done) say(`Ramp from level ${ramp.from.level} to ${ramp.to.level}.`);
    } else {
      history.drop();
      view.render();
      if (ramp && ramp.from.level === ramp.to.level) say('Drag from one level to another: the ramp runs between the levels at its two ends.');
    }
  } else if (finished.kind === 'rect') {
    const [x0, y0, x1, y1] = view.overlay.rect;
    view.overlay.rect = null;
    if (event.type === 'pointercancel') return view.render();
    if (state.heightMode) editHeights(() => heightRect(room, x0, y0, x1, y1, state.level));
    else {
      edit(() => {
        const entry = paintEntry();
        return entry !== null && fillRect(room, x0, y0, x1, y1, entry);
      });
    }
    view.render();
  } else if (finished.kind === 'select') {
    if (!finished.moved) state.selection = null;
    renderContext();
    updateOverlay();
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
  if (!state.room) return;
  if (ctrl) {
    const actions = {
      z: () => (event.shiftKey ? redo() : undo()),
      y: redo,
      c: copySelection,
      x: cutSelection,
      v: paste,
      a: () => {
        setTool('select');
        state.selection = { x0: 0, y0: 0, x1: state.room.width - 1, y1: state.room.height - 1 };
        renderContext();
        updateOverlay();
      },
    };
    if (actions[key]) {
      event.preventDefault();
      actions[key]();
    }
    return;
  }
  if (event.altKey) return;
  if (state.floating && (key === 'r' || key === 'f')) {
    orientFloating(key === 'r' ? 'turn' : event.shiftKey ? 'flip' : 'mirror');
    event.preventDefault();
    return;
  }
  const tools = { b: 'pencil', e: 'eraser', r: 'rect', g: 'fill', i: 'eyedropper', v: 'marker', p: 'path', m: 'select', u: 'raise', d: 'lower', a: 'ramp' };
  if (tools[key]) setTool(tools[key]);
  else if (key === 't') setHeightMode(!state.heightMode);
  else if (state.heightMode && (key === '-' || key === '=' || key === '+')) setLevel(state.level + (key === '-' ? -1 : 1));
  else if (key === 'x' && state.tile && !state.heightMode) selectTile(state.tile, !state.connector);
  else if (key === '[') setBrush(state.brush - 1);
  else if (key === ']') setBrush(state.brush + 1);
  else if (key === 'o') setBrushShape(state.brushShape === 'square' ? 'circle' : 'square');
  else if (key === '0') view.fit();
  else if (key === 'c') toggle('show-connectors');
  else if (key === 'h') toggle('show-radii');
  else if (key === '3') setPreview(!validator.previewing);
  else if (key === 'enter') {
    if (state.floating) placeFloating();
    else if (state.path) commitPath();
    else return;
  } else if (key === 'delete' || key === 'backspace') {
    if (state.tool === 'path' && deletePathPoint()) return event.preventDefault();
    if (state.selectedMarker >= 0 && state.tool === 'marker') deleteMarker(state.selectedMarker);
    else if (state.floating) cancelFloating();
    else if (state.selection) edit(() => clearArea(state.room, state.selection));
    else if (state.selectedMarker >= 0) deleteMarker(state.selectedMarker);
    else return;
  } else if (key === 'escape') {
    if (state.floating) cancelFloating();
    else if (state.path) cancelPath();
    else if (state.selection) state.selection = null;
    state.placing = null;
    setTool(state.tool);
  } else if (key === ' ') {
    spaceDown = true;
    canvas.style.cursor = 'grab';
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

function setBrushShape(shape) {
  state.brushShape = shape;
  $('brush-shape').value = shape;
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
  renderContext();
  updateOverlay();
  showRoomStatus();
  $('undo').disabled = !history.canUndo;
  $('redo').disabled = !history.canRedo;
}

function updateOverlay() {
  const o = view.overlay;
  const room = state.room;
  o.tool = state.tool;
  o.brush = state.brush;
  o.brushShape = state.brushShape;
  o.connectors = state.connectors;
  o.focusConnector = state.focusConnector;
  o.showConnectors = $('show-connectors').checked;
  o.showRadii = $('show-radii').checked;
  o.selectedMarker = state.selectedMarker;
  o.errorPixels = state.errors.flatMap(coordinates);
  o.walkable = (tile) => project.tiles.get(tile)?.walkable === true;
  o.selection = state.selection;
  o.floating = state.floating;
  o.path = room && state.path ? {
    points: state.path.points,
    selected: state.path.selected,
    pixels: pathPixels(state.path.points, state.brush, room.width, room.height),
    color: state.heightMode ? levelColor(room, state.level) : state.tile ? project.colorFor(room, state.tile, state.connector) : '#ffffff',
  } : null;
  view.render();
}

/** Buttons for what's in progress: a path being drawn, or a paste being placed. */
function renderContext() {
  const box = $('context');
  box.replaceChildren();
  const button = (text, title, onclick) => el('button', { type: 'button', textContent: text, title, onclick });
  if (state.floating) {
    box.append(
      button('Turn', 'Turn a quarter clockwise (R)', () => orientFloating('turn')),
      button('Mirror', 'Mirror east-west (F)', () => orientFloating('mirror')),
      button('Flip', 'Flip north-south (Shift+F)', () => orientFloating('flip')),
      button('Place', 'Place the paste (Enter)', placeFloating),
      button('Cancel', 'Drop the paste (Esc)', cancelFloating),
    );
  } else if (state.path) {
    box.append(
      el('span', { class: 'muted', textContent: `${state.path.points.length} points` }),
      button('Draw path', 'Paint the path with the selected tile, at the current size (Enter)', commitPath),
      button('Cancel', 'Drop the path (Esc)', cancelPath),
    );
  } else if (state.selection) {
    const s = state.selection;
    box.append(
      el('span', { class: 'muted', textContent: `${s.x1 - s.x0 + 1} × ${s.y1 - s.y0 + 1}` }),
      button('Copy', 'Copy (Ctrl+C)', copySelection),
      button('Cut', 'Cut (Ctrl+X)', cutSelection),
    );
  }
  if (clipboard && !state.floating) box.append(button('Paste', 'Paste (Ctrl+V)', paste));
}

/** The colour the height view gives a level in this room. */
function levelColor(room, level) {
  const range = room.heightRange() || { min: level, max: level };
  const min = Math.min(range.min, level), max = Math.max(range.max, level);
  const [r, g, b] = rampColor(max > min ? (level - min) / (max - min) : 0.5);
  return `rgb(${r}, ${g}, ${b})`;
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
    const level = room.heights ? ` · level ${room.heightAt(p.x, p.y)} (${(room.heightAt(p.x, p.y) * HEIGHT_STEP).toFixed(2)} m)` : '';
    $('status-tile').textContent = `${name}${entry.connector ? ' (connector)' : ''} · ${entry.color}${level}`;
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
  if (!sets.size) list.append(el('p', { class: 'hint', textContent: project.mode ? 'No rooms yet: make one with New room.' : 'Open a folder of rooms to list them.' }));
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
  /** A checkbox for a tag; `on` means the tag is present, or absent when `inverted`. */
  const tagBox = (label, title, tag, inverted) => el('label', { title }, label, el('input', { type: 'checkbox', checked: room.tags.includes(tag) !== inverted, onchange: (e) => {
    const present = e.target.checked !== inverted;
    edit(() => (room.tags = present ? [...room.tags.filter((t) => t !== tag), tag] : room.tags.filter((t) => t !== tag)), { pixels: false });
  } }));
  box.append(
    el('div', { class: 'row' }, el('span', { textContent: `${room.width} × ${room.height} m` }), el('button', { type: 'button', textContent: 'Resize…', onclick: openResize }), el('button', { type: 'button', textContent: 'Trim', title: 'Crop the room to its non-transparent pixels (and markers)', onclick: trimRoom })),
    el('div', { class: 'row' },
      el('span', { textContent: describeHeights(room), title: `Floor heights (docs/systems/room-format.md, Q25): each level is ${HEIGHT_STEP} m. Only differences within the room matter.` }),
      room.heights
        ? el('button', { type: 'button', textContent: 'Remove', title: 'Make the room flat again: saving deletes its .height.png', onclick: () => edit(() => (room.heights = null) === null, { pixels: false, heights: true }) })
        : el('button', { type: 'button', textContent: 'Add', title: `Add a flat height layer at level ${DEFAULT_LEVEL}, and paint heights (T)`, onclick: () => {
          editHeights(() => false);
          if (!state.heightMode) setHeightMode(true);
        } })),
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
    tagBox('Checkpoint', 'Players respawn here', 'checkpoint', false),
    tagBox('Treasure', 'A small reward room with little combat; modifiers can make these likelier (Q29)', 'treasure', false),
    tagBox('Lair', 'Guarantees rare enemies; modifiers can make these likelier (Q29)', 'lair', false),
    tagBox('Layout may turn it', 'Quarter turns during generation (off: the no_rotate tag, Q23)', 'no_rotate', true),
    tagBox('Layout may mirror it east–west', 'Swap east and west during generation (off: the no_mirror_ew tag, Q23)', 'no_mirror_ew', true),
    tagBox('Layout may mirror it north–south', 'Swap north and south during generation (off: the no_mirror_ns tag, Q23)', 'no_mirror_ns', true),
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
      // Count and enemy are optional: left out, the region's group size and mob pool decide.
      fields.append(el('label', { title: 'Enemies in the group (empty: the region\'s group size)' }, '× ', el('input', { type: 'number', min: 1, placeholder: 'region', value: marker.count ?? '', onchange: (e) => {
        const value = e.target.value === '' ? null : Number(e.target.value);
        setField(() => (value === null ? delete marker.count : (marker.count = value)));
      } })));
      const enemies = [...validator.enemies];
      if (marker.enemy && !enemies.some((e) => e.id === marker.enemy)) enemies.push({ id: marker.enemy, name: marker.enemy });
      const enemy = el('select', { title: 'Which enemies: rolled from the region\'s mob pool, or all one enemy', onchange: () => setField(() => (enemy.value ? (marker.enemy = enemy.value) : delete marker.enemy)) },
        el('option', { value: '', textContent: 'Region pool', selected: !marker.enemy }),
        enemies.map((e) => el('option', { value: e.id, textContent: `All ${e.name}`, selected: marker.enemy === e.id })));
      fields.append(enemy);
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

function describePartner(p) {
  const name = `${p.room} #${p.index + 1}`;
  const selfMoved = p.self.turns || p.self.mirror;
  const otherMoved = p.other.turns || p.other.mirror;
  if (!selfMoved && !otherMoved) return name;
  if (!selfMoved) return `${name} (${describeOrientation(p.other)})`;
  return `${name} (this room ${describeOrientation(p.self)}, that one ${describeOrientation(p.other)})`;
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
    else if (!partners.length) joins = el('div', { class: 'joins none', textContent: `No room in ${room.set} joins this one, in any orientation the rooms allow.` });
    else joins = el('div', { class: 'joins', textContent: 'Joins ' + partners.map(describePartner).join('; ') });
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
  renderLibrary();
}

/**
 * The set's connectors to reuse: every distinct one (shape, tiles and side) in this room
 * as edited and the others as saved, with where each is used.
 */
function renderLibrary() {
  const box = $('library');
  box.replaceChildren();
  const room = state.room;
  if (!room) return;
  const sources = [{ room: room.name, current: true, connectors: state.connectors }, ...state.others];
  const groups = new Map();
  for (const source of sources) {
    source.connectors.forEach((connector, index) => {
      if (!connector.facing || !connector.pixels.length) return;
      const key = `${connector.facing} ${connector.key}`;
      if (!groups.has(key)) groups.set(key, { connector, source, uses: [] });
      groups.get(key).uses.push(`${source.room}${source.current ? ' (this room)' : ''} #${index + 1}`);
    });
  }
  box.append(el('label', { class: 'row', title: 'Pixels of the source room behind the connector to bring along, e.g. the start of the path leading in' }, 'Depth ', el('input', { type: 'number', min: 0, max: 64, value: state.libraryDepth, onchange: (e) => (state.libraryDepth = Math.max(0, Math.min(64, Number(e.target.value) | 0))) }), el('span', { class: 'muted', textContent: ' px behind it' })));
  if (!groups.size) {
    box.append(el('p', { class: 'hint', textContent: state.others.length || state.checked ? 'No connectors in this set yet.' : 'Reading the set…' }));
    return;
  }
  const order = { n: 0, e: 1, s: 2, w: 3 };
  for (const group of [...groups.values()].sort((a, b) => order[a.connector.facing] - order[b.connector.facing] || a.connector.pixels.length - b.connector.pixels.length)) {
    const { connector } = group;
    box.append(el('div', { class: 'library-row' },
      connectorThumb(connector),
      el('div', { class: 'library-text' },
        el('div', { textContent: `${FACING_NAMES[connector.facing]}, ${connector.pixels.length} px` }),
        el('div', { class: 'muted', textContent: describeTiles(connector) }),
        el('div', { class: 'muted', textContent: group.uses.join(', ') })),
      el('button', { type: 'button', textContent: 'Use', title: 'Paste it: drag into place, R turns, F mirrors, Shift+F flips, Enter places', onclick: () => useConnector(group) })));
  }
}

/** A small picture of a connector's pixels in this room's colours. */
function connectorThumb(connector) {
  const b = connector.bounds;
  const scale = Math.max(1, Math.min(6, Math.floor(56 / Math.max(b.w, b.h))));
  const canvas = el('canvas', { class: 'thumb', width: b.w * scale, height: b.h * scale });
  const ctx = canvas.getContext('2d');
  connector.pixels.forEach(([x, y], i) => {
    ctx.fillStyle = project.colorFor(state.room, connector.tiles[i], true);
    ctx.fillRect((x - b.x) * scale, (y - b.y) * scale, scale, scale);
  });
  return canvas;
}

async function useConnector({ connector, source }) {
  const room = state.room;
  try {
    const from = source.current ? room : await project.loadRoom(room.set, source.room);
    if (room !== state.room) return;
    // Found again in the room as loaded, so the pixels match what's copied.
    const match = source.current ? connector : findConnectors(from).find((c) => c.facing === connector.facing && c.key === connector.key);
    if (!match) return say(`${source.room} has changed since it was read: Reload and try again.`, 'error');
    const clip = connectorClip(from, match, state.libraryDepth);
    for (const cell of clip.cells) if (cell?.tile) cell.color = project.colorFor(room, cell.tile, cell.connector);
    floatClip(clip, `A ${FACING_NAMES[connector.facing]} connector from ${source.room}: drag it to the edge; R turns it, F mirrors it, Shift+F flips it; Enter places it.`);
    updateOverlay();
  } catch (error) {
    say(`Couldn't read ${source.room}: ${error.message}`, 'error');
  }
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
  const sets = project.newRoomSets;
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
  state.selection = null;
  edit(() => room.resize(width, height, anchor));
  view.fit();
});

function trimRoom() {
  const room = state.room;
  if (!room) return;
  if (state.floating) placeFloating();
  const before = `${room.width} × ${room.height}`;
  let bounds = null;
  edit(() => (bounds = room.trim()) !== null);
  if (!bounds) return say(room.contentBounds() ? 'The room already fits its pixels.' : 'The room has no pixels to fit.');
  state.selection = null;
  state.path = null;
  view.fit();
  const markers = bounds.markersOutside ? ` (kept ${bounds.markersOutside} marker${bounds.markersOutside > 1 ? 's' : ''} outside the pixels)` : '';
  say(`Trimmed ${before} to ${room.width} × ${room.height}${markers}.`, 'ok');
}

$('resize-cancel').addEventListener('click', () => $('resize-dialog').close());

// ---------------------------------------------------------------- setup

for (const button of document.querySelectorAll('[data-tool]')) button.addEventListener('click', () => setTool(button.dataset.tool));
$('brush').addEventListener('change', (e) => setBrush(Number(e.target.value)));
$('brush-shape').addEventListener('change', (e) => setBrushShape(e.target.value));
$('undo').addEventListener('click', undo);
$('redo').addEventListener('click', redo);
$('show-connectors').addEventListener('change', updateOverlay);
$('preview-toggle').addEventListener('click', () => setPreview(!validator.previewing));
$('heights-toggle').addEventListener('click', () => setHeightMode(!state.heightMode));
$('level').addEventListener('change', (e) => setLevel(e.target.value));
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
  if (!Project.canOpenFolders) {
    $('open-dir').click();
    return;
  }
  try {
    await openFolder(await window.showDirectoryPicker({ id: 'room-editor', mode: 'readwrite' }));
  } catch (error) {
    if (error.name !== 'AbortError') say(error.message, 'error');
  }
});

$('open-dir').addEventListener('change', async (event) => {
  if (!event.target.files.length) return;
  try {
    await project.openFileList(event.target.files);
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
  $('files-hint').hidden = false;
}

setTool('pencil');
setLevel(DEFAULT_LEVEL);
