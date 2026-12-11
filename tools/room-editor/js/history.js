// Undo and redo as whole-room snapshots: rooms are small (a 200 x 200 room is 160 KB of
// pixels), so this stays simple and can't drift out of step with the edits.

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
  record(room) {
    this._undo.push(room.snapshot());
    if (this._undo.length > LIMIT) this._undo.shift();
    this._redo = [];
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

  undo(room) {
    if (!this._undo.length) return false;
    this._redo.push(room.snapshot());
    room.restore(this._undo.pop());
    return true;
  }

  redo(room) {
    if (!this._redo.length) return false;
    this._undo.push(room.snapshot());
    room.restore(this._redo.pop());
    return true;
  }
}
