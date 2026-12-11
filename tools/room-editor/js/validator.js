// The game's own validator (Q18): validator.html runs the web build on RoomService in a
// hidden iframe, and this sends it rooms. Only the newest request's answer is kept.

const READY_TIMEOUT_MS = 90000;

function base64(bytes) {
  let text = '';
  for (let i = 0; i < bytes.length; i += 0x8000) text += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(text);
}

export class Validator {
  /** @param {(state: 'loading'|'ready'|'failed', detail?: string) => void} onState */
  constructor(onState) {
    this.state = 'loading';
    this._onState = onState;
    this._next = 1;
    this._waiting = new Map();
    this._frame = Object.assign(document.createElement('iframe'), { src: 'validator.html', title: 'Room validator' });
    this._frame.setAttribute('aria-hidden', 'true');
    this._frame.style.cssText = 'position:absolute;width:1px;height:1px;border:0;left:-10px;top:-10px;';
    document.body.appendChild(this._frame);
    window.addEventListener('message', (event) => this._receive(event));
    this._timer = setTimeout(() => {
      if (this.state === 'loading') this._set('failed', "The web build didn't start. Export it to build/web (or open the editor from GitHub Pages).");
    }, READY_TIMEOUT_MS);
  }

  _set(state, detail) {
    this.state = state;
    this._onState(state, detail);
  }

  _receive(event) {
    if (event.source !== this._frame.contentWindow || event.data?.source !== 'room-validator') return;
    const message = event.data;
    if (message.type === 'ready') {
      clearTimeout(this._timer);
      this._set('ready');
    } else if (message.type === 'failed') {
      clearTimeout(this._timer);
      this._set('failed', message.error);
    } else if (message.type === 'result') {
      const resolve = this._waiting.get(message.id);
      this._waiting.delete(message.id);
      resolve?.(message.errors || []);
    }
  }

  /**
   * Checks a room as saved: its PNG bytes and sidecar text, against `tileSets` ({file, text}),
   * with its height layer's PNG bytes if it has one.
   * @returns {Promise<string[] | null>} the errors, or null if a newer check replaced this one.
   */
  check(set, name, png, sidecar, tileSets, height = null) {
    const id = this._next++;
    for (const [old, resolve] of this._waiting) {
      this._waiting.delete(old);
      resolve(null);
    }
    return new Promise((resolve) => {
      this._waiting.set(id, resolve);
      const request = { id, set, name, png: base64(png), height: height ? base64(height) : '', sidecar, tile_sets: tileSets.map((t) => ({ file: t.file, text: t.text })) };
      this._frame.contentWindow.postMessage({ target: 'room-validator', request }, '*');
    });
  }
}
