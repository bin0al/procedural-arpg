// The room canvas: the room's pixels at a zoom, with overlays for connectors, markers
// and their radii, the cursor and brush, paths being drawn, the selection and a
// floating paste, and pixels the validator complains about.
import { roomRgba, colorToInt, MAX_SLOPE_LEVELS } from './format.js';
import { brushOffsets, pathPolyline } from './tools.js';

const MIN_ZOOM = 0.5;
const MAX_ZOOM = 64;
const GRID_FROM_ZOOM = 8;
const LEVELS_FROM_ZOOM = 18;

/**
 * Colours for the height view, low to high (a viridis-like ramp: ordered by lightness,
 * so it reads in greyscale too).
 */
const RAMP = [[68, 1, 84], [59, 82, 139], [33, 145, 140], [94, 201, 98], [253, 231, 37]];

/** The ramp's colour at t in [0, 1], as [r, g, b]. */
export function rampColor(t) {
  const at = Math.max(0, Math.min(1, t)) * (RAMP.length - 1);
  const i = Math.min(RAMP.length - 2, Math.floor(at)), f = at - i;
  return RAMP[i].map((c, k) => Math.round(c + (RAMP[i + 1][k] - c) * f));
}

/** The room's heights as RGBA: the ramp over its own range, with a little of each tile's colour. */
function heightRgba(room) {
  const rgba = new Uint8Array(room.width * room.height * 4);
  const range = room.heightRange() || { min: 0, max: 0 };
  const span = Math.max(1, range.max - range.min);
  const colors = room.entries.map((e) => colorToInt(e.color));
  for (let i = 0; i < room.pixels.length; i++) {
    const index = room.pixels[i];
    if (index < 0) continue;
    const [r, g, b] = rampColor(room.heights ? (room.heights[i] - range.min) / span : 0.5);
    const tile = colors[index];
    rgba[i * 4] = Math.round(r * 0.8 + (tile >> 16) * 0.2);
    rgba[i * 4 + 1] = Math.round(g * 0.8 + ((tile >> 8) & 0xff) * 0.2);
    rgba[i * 4 + 2] = Math.round(b * 0.8 + (tile & 0xff) * 0.2);
    rgba[i * 4 + 3] = 255;
  }
  return rgba;
}

export class View {
  constructor(canvas) {
    this.canvas = canvas;
    this.ctx = canvas.getContext('2d');
    this.room = null;
    /** Show the height layer instead of the tiles. */
    this.heightMode = false;
    this.zoom = 4;
    /** Screen position (CSS px) of the room's top-left corner. */
    this.origin = { x: 20, y: 20 };
    this._image = document.createElement('canvas');
    this._checker = null;
    /** What the editor wants drawn on top; main.js fills it in. */
    this.overlay = {
      hover: null, brush: 1, brushShape: 'square', rect: null, tool: 'pencil',
      /** {points, pixels, color, selected: {index, part}} while drawing a path. */
      path: null,
      /** {x0, y0, x1, y1} inclusive, and {clip, x, y} while pasting. */
      selection: null, floating: null,
      connectors: [], focusConnector: -1, showConnectors: true,
      selectedMarker: -1, showRadii: true,
      errorPixels: [], walkable: () => true,
      /** {from: {x, y, level}, to, pixels: [{i, level}]} while dragging a ramp. */
      ramp: null,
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
    const rgba = this.heightMode ? heightRgba(room) : roomRgba(room);
    const image = new ImageData(new Uint8ClampedArray(rgba.buffer), room.width, room.height);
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
    if (this.heightMode && room.heights) this._drawHeights(ctx, z, ox, oy, x0, y0, x1, y1);
    if (o.ramp) this._drawRamp(ctx, o.ramp, z, ox, oy);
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
    if (o.path) this._drawPath(ctx, o.path, z, ox, oy);
    if (o.selection) this._drawArea(ctx, o.selection, z, ox, oy);
    if (o.floating) this._drawFloating(ctx, o.floating, z, ox, oy);

    if (o.hover && room.inBounds(o.hover.x, o.hover.y)) {
      const painting = ['pencil', 'eraser', 'raise', 'lower'].includes(o.tool);
      if (painting && o.brush > 1) {
        // The brush's footprint, so a circle shows as a circle.
        ctx.fillStyle = 'rgba(255, 255, 255, 0.35)';
        for (const [dx, dy] of brushOffsets(o.brush, o.brushShape)) ctx.fillRect(ox + (o.hover.x + dx) * z, oy + (o.hover.y + dy) * z, z, z);
      }
      const size = painting ? o.brush : 1;
      const start = -Math.floor((size - 1) / 2);
      ctx.strokeStyle = '#ffffff';
      ctx.lineWidth = 1;
      ctx.strokeRect(ox + (o.hover.x + start) * z + 0.5, oy + (o.hover.y + start) * z + 0.5, size * z - 1, size * z - 1);
      ctx.strokeStyle = 'rgba(0, 0, 0, 0.7)';
      ctx.strokeRect(ox + (o.hover.x + start) * z - 0.5, oy + (o.hover.y + start) * z - 0.5, size * z + 1, size * z + 1);
    }
  }

  /**
   * Edges between floor pixels at different levels: thin for a slope (up to
   * MAX_SLOPE_LEVELS apart), thick and orange for a ledge, which the game makes a sheer
   * drop. Zoomed in, each pixel shows its level.
   */
  _drawHeights(ctx, z, ox, oy, x0, y0, x1, y1) {
    const room = this.room, w = room.width;
    const slopes = new Path2D(), ledges = new Path2D();
    for (let y = y0; y < y1; y++) {
      for (let x = x0; x < x1; x++) {
        const i = y * w + x;
        if (room.pixels[i] < 0) continue;
        const h = room.heights[i];
        for (const [dx, dy] of [[1, 0], [0, 1]]) {
          const nx = x + dx, ny = y + dy;
          if (nx >= w || ny >= room.height) continue;
          const j = ny * w + nx;
          if (room.pixels[j] < 0 || room.heights[j] === h) continue;
          const path = Math.abs(room.heights[j] - h) > MAX_SLOPE_LEVELS ? ledges : slopes;
          const sx = ox + nx * z, sy = oy + ny * z;
          path.moveTo(sx, sy);
          path.lineTo(dx ? sx : sx + z, dx ? sy + z : sy);
        }
      }
    }
    if (z >= 4) {
      ctx.strokeStyle = 'rgba(0, 0, 0, 0.35)';
      ctx.lineWidth = 1;
      ctx.stroke(slopes);
    }
    ctx.strokeStyle = '#1a0f00';
    ctx.lineWidth = Math.max(2, Math.min(5, z / 3)) + 2;
    ctx.stroke(ledges);
    ctx.strokeStyle = '#ff9a2e';
    ctx.lineWidth -= 2;
    ctx.stroke(ledges);
    if (z >= LEVELS_FROM_ZOOM) {
      ctx.font = `${Math.min(14, Math.floor(z * 0.42))}px system-ui, sans-serif`;
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      const range = room.heightRange() || { min: 0, max: 0 };
      const mid = (range.min + range.max) / 2;
      for (let y = y0; y < y1; y++) {
        for (let x = x0; x < x1; x++) {
          const i = y * w + x;
          if (room.pixels[i] < 0) continue;
          ctx.fillStyle = range.max > range.min && room.heights[i] > mid ? 'rgba(0, 0, 0, 0.8)' : 'rgba(255, 255, 255, 0.85)';
          ctx.fillText(String(room.heights[i]), ox + (x + 0.5) * z, oy + (y + 0.5) * z + 0.5);
        }
      }
    }
  }

  _drawRamp(ctx, ramp, z, ox, oy) {
    const width = this.room.width;
    const span = Math.max(1, Math.abs(ramp.to.level - ramp.from.level));
    const low = Math.min(ramp.from.level, ramp.to.level);
    for (const { i, level } of ramp.pixels) {
      const [r, g, b] = rampColor((level - low) / span);
      ctx.fillStyle = `rgba(${r}, ${g}, ${b}, 0.85)`;
      ctx.fillRect(ox + (i % width) * z, oy + Math.floor(i / width) * z, z, z);
    }
    const ax = ox + (ramp.from.x + 0.5) * z, ay = oy + (ramp.from.y + 0.5) * z;
    const bx = ox + (ramp.to.x + 0.5) * z, by = oy + (ramp.to.y + 0.5) * z;
    ctx.beginPath();
    ctx.moveTo(ax, ay);
    ctx.lineTo(bx, by);
    ctx.strokeStyle = '#000000';
    ctx.lineWidth = 3;
    ctx.stroke();
    ctx.strokeStyle = '#ffffff';
    ctx.lineWidth = 1;
    ctx.stroke();
    this._label(ctx, String(ramp.from.level), ax, ay - 12, '#202228', '#ffffff');
    this._label(ctx, String(ramp.to.level), bx, by - 12, '#202228', '#ffffff');
  }

  _drawPath(ctx, path, z, ox, oy) {
    const width = this.room.width;
    ctx.globalAlpha = 0.8;
    ctx.fillStyle = path.color;
    for (const i of path.pixels) ctx.fillRect(ox + (i % width) * z, oy + Math.floor(i / width) * z, z, z);
    ctx.globalAlpha = 1;
    const sx = (x) => ox + x * z, sy = (y) => oy + y * z;
    const line = pathPolyline(path.points);
    if (line.length > 1) {
      ctx.beginPath();
      ctx.moveTo(sx(line[0][0]), sy(line[0][1]));
      for (const [x, y] of line.slice(1)) ctx.lineTo(sx(x), sy(y));
      // A thin guide, so the preview pixels underneath stay visible.
      ctx.strokeStyle = 'rgba(0, 0, 0, 0.45)';
      ctx.lineWidth = 2;
      ctx.stroke();
      ctx.strokeStyle = 'rgba(255, 255, 255, 0.75)';
      ctx.lineWidth = 1;
      ctx.stroke();
    }
    path.points.forEach((p, index) => {
      const selected = path.selected?.index === index;
      for (const part of ['in', 'out']) {
        const [dx, dy] = p[part];
        if (!dx && !dy) continue;
        ctx.beginPath();
        ctx.moveTo(sx(p.x), sy(p.y));
        ctx.lineTo(sx(p.x + dx), sy(p.y + dy));
        ctx.strokeStyle = '#5b9dff';
        ctx.lineWidth = 1;
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(sx(p.x + dx), sy(p.y + dy), 4, 0, Math.PI * 2);
        ctx.fillStyle = selected && path.selected.part === part ? '#ffffff' : '#5b9dff';
        ctx.fill();
        ctx.strokeStyle = '#0d1626';
        ctx.stroke();
      }
      ctx.fillStyle = selected ? '#ffffff' : '#5b9dff';
      ctx.fillRect(sx(p.x) - 4, sy(p.y) - 4, 8, 8);
      ctx.strokeStyle = '#0d1626';
      ctx.lineWidth = 1;
      ctx.strokeRect(sx(p.x) - 4.5, sy(p.y) - 4.5, 9, 9);
    });
  }

  _drawArea(ctx, area, z, ox, oy) {
    const x = ox + area.x0 * z, y = oy + area.y0 * z;
    const w = (area.x1 - area.x0 + 1) * z, h = (area.y1 - area.y0 + 1) * z;
    ctx.lineWidth = 1;
    ctx.setLineDash([5, 4]);
    ctx.strokeStyle = '#000000';
    ctx.strokeRect(x + 0.5, y + 0.5, w - 1, h - 1);
    ctx.lineDashOffset = 5;
    ctx.strokeStyle = '#ffffff';
    ctx.strokeRect(x + 0.5, y + 0.5, w - 1, h - 1);
    ctx.setLineDash([]);
    ctx.lineDashOffset = 0;
  }

  _drawFloating(ctx, floating, z, ox, oy) {
    const { clip, x, y } = floating;
    ctx.globalAlpha = 0.85;
    for (let cy = 0; cy < clip.h; cy++) {
      for (let cx = 0; cx < clip.w; cx++) {
        const cell = clip.cells[cy * clip.w + cx];
        if (!cell) continue;
        ctx.fillStyle = cell.color;
        ctx.fillRect(ox + (x + cx) * z, oy + (y + cy) * z, z, z);
      }
    }
    ctx.globalAlpha = 1;
    for (const marker of clip.markers) {
      ctx.fillStyle = marker.type === 'chest' ? '#f2c14e' : '#ff6b6b';
      ctx.fillRect(ox + (x + marker.at[0] + 0.5) * z - 3, oy + (y + marker.at[1] + 0.5) * z - 3, 6, 6);
    }
    this._drawArea(ctx, { x0: x, y0: y, x1: x + clip.w - 1, y1: y + clip.h - 1 }, z, ox, oy);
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
        // Count and enemy, when the marker sets them, after its number: "3 ×4 thoughtful_soul".
        const details = [marker.count ? `×${marker.count}` : '', marker.enemy || ''].filter(Boolean).join(' ');
        this._label(ctx, details ? `${index + 1} ${details}` : String(index + 1), cx, cy - Math.max(9, z), '#ffffff', '#b33030');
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
