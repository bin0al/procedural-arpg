// Undo and redo as whole-room snapshots: rooms are small (a 200 x 200 room is 160 KB of
// pixels), so this stays simple and can't drift out of step with the edits. A step can
// carry `meta` (e.g. the path it painted), which undo and redo hand back.

const LIMIT = 100;

export class History {
  constructor() {
    this.clear();
  }

  clear() {
    this._undo = [];
    this._redo = [];
  }

  /** Call before changing the room. */
  record(room, meta = null) {
    this._undo.push({ state: room.snapshot(), meta });
    if (this._undo.length > LIMIT) this._undo.shift();
    this._redo = [];
  }

  /** Undoes the last record and forgets it, with nothing to redo (a cancelled edit). */
  revert(room) {
    const step = this._undo.pop();
    if (step) room.restore(step.state);
  }

  /** Forgets the last record (an edit that changed nothing). */
  drop() {
    this._undo.pop();
  }

  get canUndo() {
    return this._undo.length > 0;
  }

  get canRedo() {
    return this._redo.length > 0;
  }

  /** @returns {false | {meta}} */
  undo(room) {
    if (!this._undo.length) return false;
    const step = this._undo.pop();
    this._redo.push({ state: room.snapshot(), meta: step.meta });
    room.restore(step.state);
    return { meta: step.meta };
  }

  /** @returns {false | {meta}} */
  redo(room) {
    if (!this._redo.length) return false;
    const step = this._redo.pop();
    this._undo.push({ state: room.snapshot(), meta: step.meta });
    room.restore(step.state);
    return { meta: step.meta };
  }
}
