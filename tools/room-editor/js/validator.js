// The game's own validator (Q18) and 3D preview (E18b): validator.html runs the web build
// on RoomService in an iframe, and this sends it rooms. Only the newest request's answer
// is kept. The iframe stays 1 px and out of sight until the preview shows it.

const READY_TIMEOUT_MS = 90000;
const HIDDEN = 'position:fixed;width:1px;height:1px;border:0;left:-10px;top:-10px;';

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
    this._frame.style.cssText = HIDDEN;
    /** The build's enemies ({id, name}), for spawn groups; empty until it's ready. */
    this.enemies = [];
    /** Whether rooms sent should also be built in 3D. */
    this.previewing = false;
    document.body.appendChild(this._frame);
    window.addEventListener('message', (event) => this._receive(event));
    this._timer = setTimeout(() => {
      if (this.state === 'loading') this._set('failed', "The web build didn't start. Export it to build/web (or open the editor from GitHub Pages).");
    }, READY_TIMEOUT_MS);
  }

  /**
   * Lays the iframe over `rect` (a DOMRect, in viewport pixels) to show the preview, or
   * hides it again with null. The iframe is never moved in the page: that would restart
   * the web build.
   */
  showIn(rect) {
    if (!rect || rect.width < 2 || rect.height < 2) {
      this._frame.style.cssText = HIDDEN;
      this._frame.removeAttribute('title');
      return;
    }
    const r = (n) => Math.round(n) + 'px';
    this._frame.style.cssText = `position:fixed;border:0;left:${r(rect.left)};top:${r(rect.top)};width:${r(rect.width)};height:${r(rect.height)};`;
    this._frame.title = '3D preview';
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
      this.enemies = Array.isArray(message.enemies) ? message.enemies : [];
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
      const request = { id, set, name, preview: this.previewing, png: base64(png), height: height ? base64(height) : '', sidecar, tile_sets: tileSets.map((t) => ({ file: t.file, text: t.text })) };
      this._frame.contentWindow.postMessage({ target: 'room-validator', request }, '*');
    });
  }
}
