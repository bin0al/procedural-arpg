// The room canvas: the room's pixels at a zoom, with overlays for connectors, markers
// and their radii, the cursor and brush, and pixels the validator complains about.
import { roomRgba } from './format.js';

const MIN_ZOOM = 0.5;
const MAX_ZOOM = 64;
const GRID_FROM_ZOOM = 8;

export class View {
  constructor(canvas) {
    this.canvas = canvas;
    this.ctx = canvas.getContext('2d');
    this.room = null;
    this.zoom = 4;
    /** Screen position (CSS px) of the room's top-left corner. */
    this.origin = { x: 20, y: 20 };
    this._image = document.createElement('canvas');
    this._checker = null;
    /** What the editor wants drawn on top; main.js fills it in. */
    this.overlay = {
      hover: null, brush: 1, rect: null, tool: 'pencil',
      connectors: [], focusConnector: -1, showConnectors: true,
      selectedMarker: -1, showRadii: true,
      errorPixels: [], walkable: () => true,
    };
    new ResizeObserver(() => this.render()).observe(canvas);
  }

  setRoom(room) {
    this.room = room;
    this.invalidate();
    this.fit();
  }

  /** Call after the room's pixels or palette colours change. */
  invalidate() {
    const room = this.room;
    if (!room) return;
    this._image.width = room.width;
    this._image.height = room.height;
    const image = new ImageData(new Uint8ClampedArray(roomRgba(room).buffer), room.width, room.height);
    this._image.getContext('2d').putImageData(image, 0, 0);
    this.render();
  }

  fit() {
    const room = this.room;
    if (!room) return;
    const width = this.canvas.clientWidth || 800, height = this.canvas.clientHeight || 600;
    this.zoom = Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, Math.floor(Math.min((width - 40) / room.width, (height - 40) / room.height) * 4) / 4 || 1));
    this.origin = { x: Math.round((width - room.width * this.zoom) / 2), y: Math.round((height - room.height * this.zoom) / 2) };
    this.render();
  }

  zoomAt(factor, screenX, screenY) {
    const zoom = Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, this.zoom * factor));
    const px = (screenX - this.origin.x) / this.zoom, py = (screenY - this.origin.y) / this.zoom;
    this.zoom = zoom;
    this.origin = { x: screenX - px * zoom, y: screenY - py * zoom };
    this.render();
  }

  /** Centres the view on a pixel. */
  centreOn(x, y) {
    const width = this.canvas.clientWidth, height = this.canvas.clientHeight;
    this.zoom = Math.max(this.zoom, 8);
    this.origin = { x: width / 2 - (x + 0.5) * this.zoom, y: height / 2 - (y + 0.5) * this.zoom };
    this.render();
  }

  pan(dx, dy) {
    this.origin = { x: this.origin.x + dx, y: this.origin.y + dy };
    this.render();
  }

  /** Room pixel coordinates (floats) under a point relative to the canvas. */
  toRoom(screenX, screenY) {
    return { x: (screenX - this.origin.x) / this.zoom, y: (screenY - this.origin.y) / this.zoom };
  }

  render() {
    const canvas = this.canvas, ctx = this.ctx;
    const dpr = window.devicePixelRatio || 1;
    const width = canvas.clientWidth, height = canvas.clientHeight;
    if (canvas.width !== Math.round(width * dpr) || canvas.height !== Math.round(height * dpr)) {
      canvas.width = Math.round(width * dpr);
      canvas.height = Math.round(height * dpr);
    }
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.fillStyle = '#17181c';
    ctx.fillRect(0, 0, width, height);
    const room = this.room;
    if (!room) return;
    const z = this.zoom, ox = this.origin.x, oy = this.origin.y;
    const w = room.width * z, h = room.height * z;

    ctx.fillStyle = this._checkerPattern(ctx);
    ctx.fillRect(ox, oy, w, h);
    ctx.imageSmoothingEnabled = false;
    ctx.drawImage(this._image, ox, oy, w, h);

    // Only draw per-pixel things inside the visible part of the room.
    const x0 = Math.max(0, Math.floor(-ox / z)), y0 = Math.max(0, Math.floor(-oy / z));
    const x1 = Math.min(room.width, Math.ceil((width - ox) / z)), y1 = Math.min(room.height, Math.ceil((height - oy) / z));

    if (z >= GRID_FROM_ZOOM) {
      ctx.strokeStyle = 'rgba(0, 0, 0, 0.22)';
      ctx.lineWidth = 1;
      ctx.beginPath();
      for (let x = x0; x <= x1; x++) {
        ctx.moveTo(Math.round(ox + x * z) + 0.5, oy + y0 * z);
        ctx.lineTo(Math.round(ox + x * z) + 0.5, oy + y1 * z);
      }
      for (let y = y0; y <= y1; y++) {
        ctx.moveTo(ox + x0 * z, Math.round(oy + y * z) + 0.5);
        ctx.lineTo(ox + x1 * z, Math.round(oy + y * z) + 0.5);
      }
      ctx.stroke();
    }
    ctx.strokeStyle = 'rgba(255, 255, 255, 0.35)';
    ctx.lineWidth = 1;
    ctx.strokeRect(ox - 0.5, oy - 0.5, w + 1, h + 1);

    const o = this.overlay;
    if (o.showConnectors) this._drawConnectors(ctx, o, z, ox, oy);
    this._drawMarkers(ctx, o, z, ox, oy, x0, y0, x1, y1);

    ctx.strokeStyle = '#ff3b3b';
    ctx.lineWidth = 2;
    for (const [x, y] of o.errorPixels) ctx.strokeRect(ox + x * z - 1, oy + y * z - 1, z + 2, z + 2);

    if (o.rect) {
      const rx = Math.min(o.rect[0], o.rect[2]), ry = Math.min(o.rect[1], o.rect[3]);
      const rw = Math.abs(o.rect[2] - o.rect[0]) + 1, rh = Math.abs(o.rect[3] - o.rect[1]) + 1;
      ctx.fillStyle = 'rgba(255, 255, 255, 0.18)';
      ctx.fillRect(ox + rx * z, oy + ry * z, rw * z, rh * z);
      ctx.strokeStyle = '#ffffff';
      ctx.lineWidth = 1;
      ctx.strokeRect(ox + rx * z + 0.5, oy + ry * z + 0.5, rw * z - 1, rh * z - 1);
    }
    if (o.hover && room.inBounds(o.hover.x, o.hover.y)) {
      const painting = ['pencil', 'eraser'].includes(o.tool);
      const size = painting ? o.brush : 1;
      const start = -Math.floor((size - 1) / 2);
      ctx.strokeStyle = '#ffffff';
      ctx.lineWidth = 1;
      ctx.strokeRect(ox + (o.hover.x + start) * z + 0.5, oy + (o.hover.y + start) * z + 0.5, size * z - 1, size * z - 1);
      ctx.strokeStyle = 'rgba(0, 0, 0, 0.7)';
      ctx.strokeRect(ox + (o.hover.x + start) * z - 0.5, oy + (o.hover.y + start) * z - 0.5, size * z + 1, size * z + 1);
    }
  }

  _drawConnectors(ctx, o, z, ox, oy) {
    o.connectors.forEach((connector, index) => {
      const focused = index === o.focusConnector;
      ctx.fillStyle = focused ? 'rgba(255, 255, 255, 0.55)' : 'rgba(255, 255, 255, 0.18)';
      for (const [x, y] of connector.pixels) ctx.fillRect(ox + x * z, oy + y * z, z, z);
      const b = connector.bounds;
      ctx.setLineDash([4, 3]);
      ctx.strokeStyle = connector.touchesOutside ? (focused ? '#ffffff' : 'rgba(255, 255, 255, 0.8)') : '#ff3b3b';
      ctx.lineWidth = focused ? 2 : 1;
      ctx.strokeRect(ox + b.x * z - 2.5, oy + b.y * z - 2.5, b.w * z + 5, b.h * z + 5);
      ctx.setLineDash([]);
      this._label(ctx, String(index + 1), ox + (b.x + b.w / 2) * z, oy + (b.y + b.h / 2) * z, '#ffffff', '#202228');
    });
  }

  _drawMarkers(ctx, o, z, ox, oy, x0, y0, x1, y1) {
    const room = this.room;
    room.markers.forEach((marker, index) => {
      const [mx, my] = marker.at;
      const cx = ox + (mx + 0.5) * z, cy = oy + (my + 0.5) * z;
      const selected = index === o.selectedMarker;
      if (marker.type === 'spawn_group') {
        const r = Number(marker.radius) || 0;
        if (o.showRadii && r > 0) {
          // Shade the pixels in the radius that enemies can't stand on.
          ctx.fillStyle = 'rgba(255, 40, 40, 0.45)';
          for (let y = Math.max(y0, my - r); y <= Math.min(y1 - 1, my + r); y++) {
            for (let x = Math.max(x0, mx - r); x <= Math.min(x1 - 1, mx + r); x++) {
              if ((x - mx) ** 2 + (y - my) ** 2 > r * r) continue;
              const entry = room.entry(x, y);
              if (!entry || entry.connector || !o.walkable(entry.tile)) ctx.fillRect(ox + x * z, oy + y * z, z, z);
            }
          }
          ctx.beginPath();
          ctx.arc(cx, cy, (r + 0.5) * z, 0, Math.PI * 2);
          ctx.fillStyle = selected ? 'rgba(255, 90, 90, 0.22)' : 'rgba(255, 90, 90, 0.12)';
          ctx.fill();
          ctx.strokeStyle = selected ? '#ffffff' : '#ff6b6b';
          ctx.lineWidth = selected ? 2 : 1.5;
          ctx.stroke();
        }
        ctx.fillStyle = '#ff6b6b';
        ctx.fillRect(cx - Math.max(2, z / 2), cy - Math.max(2, z / 2), Math.max(4, z), Math.max(4, z));
        this._label(ctx, String(index + 1), cx, cy - Math.max(9, z), '#ffffff', '#b33030');
      } else if (marker.type === 'chest') {
        const s = Math.max(6, z);
        ctx.fillStyle = '#f2c14e';
        ctx.fillRect(cx - s / 2, cy - s / 2, s, s);
        ctx.strokeStyle = selected ? '#ffffff' : '#5c4210';
        ctx.lineWidth = selected ? 2 : 1;
        ctx.strokeRect(cx - s / 2, cy - s / 2, s, s);
        const dir = { n: [0, -1], s: [0, 1], e: [1, 0], w: [-1, 0] }[marker.facing || 's'] || [0, 1];
        ctx.beginPath();
        ctx.moveTo(cx + dir[0] * s * 1.3, cy + dir[1] * s * 1.3);
        ctx.lineTo(cx + dir[0] * s * 0.6 - dir[1] * s * 0.4, cy + dir[1] * s * 0.6 + dir[0] * s * 0.4);
        ctx.lineTo(cx + dir[0] * s * 0.6 + dir[1] * s * 0.4, cy + dir[1] * s * 0.6 - dir[0] * s * 0.4);
        ctx.closePath();
        ctx.fillStyle = '#f2c14e';
        ctx.fill();
        ctx.stroke();
        this._label(ctx, String(index + 1), cx, cy - s - 4, '#202228', '#f2c14e');
      } else {
        ctx.fillStyle = '#bbbbbb';
        ctx.fillRect(cx - 3, cy - 3, 6, 6);
      }
    });
  }

  _label(ctx, text, x, y, color, background) {
    ctx.font = '11px system-ui, sans-serif';
    const width = ctx.measureText(text).width + 6;
    ctx.fillStyle = background;
    ctx.fillRect(x - width / 2, y - 7, width, 14);
    ctx.fillStyle = color;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(text, x, y + 0.5);
  }

  _checkerPattern(ctx) {
    if (!this._checker) {
      const tile = document.createElement('canvas');
      tile.width = tile.height = 16;
      const t = tile.getContext('2d');
      t.fillStyle = '#2b2d33';
      t.fillRect(0, 0, 16, 16);
      t.fillStyle = '#34363d';
      t.fillRect(0, 0, 8, 8);
      t.fillRect(8, 8, 8, 8);
      this._checker = ctx.createPattern(tile, 'repeat');
    }
    return this._checker;
  }
}
