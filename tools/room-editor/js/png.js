// PNG decode and encode, by hand, so the editor sees exactly the bytes Godot sees: no
// browser colour management, gamma or premultiplied alpha in between. Uses the
// platform's zlib (CompressionStream), so it runs in browsers and in Node for tests.

const SIGNATURE = [137, 80, 78, 71, 13, 10, 26, 10];
const CHANNELS = { 0: 1, 2: 3, 3: 1, 4: 2, 6: 4 };

let crcTable = null;

function crc32(bytes, start = 0, end = bytes.length) {
  if (!crcTable) {
    crcTable = new Uint32Array(256);
    for (let n = 0; n < 256; n++) {
      let c = n;
      for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
      crcTable[n] = c >>> 0;
    }
  }
  let crc = 0xffffffff;
  for (let i = start; i < end; i++) crc = crcTable[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8);
  return (crc ^ 0xffffffff) >>> 0;
}

async function pipe(data, transform) {
  const stream = new Blob([data]).stream().pipeThrough(transform);
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

/**
 * Decodes a PNG into 8-bit RGBA.
 * @param {Uint8Array} bytes
 * @returns {Promise<{width: number, height: number, rgba: Uint8Array}>}
 */
export async function decodePng(bytes) {
  for (let i = 0; i < 8; i++) {
    if (bytes[i] !== SIGNATURE[i]) throw new Error("This isn't a PNG file.");
  }
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  let width = 0, height = 0, depth = 0, type = 0, interlace = 0;
  let palette = null, transparency = null;
  const data = [];
  let offset = 8;
  while (offset + 8 <= bytes.length) {
    const length = view.getUint32(offset);
    const name = String.fromCharCode(...bytes.subarray(offset + 4, offset + 8));
    const body = bytes.subarray(offset + 8, offset + 8 + length);
    if (name === 'IHDR') {
      width = view.getUint32(offset + 8);
      height = view.getUint32(offset + 12);
      depth = body[8];
      type = body[9];
      interlace = body[12];
    } else if (name === 'PLTE') {
      palette = body;
    } else if (name === 'tRNS') {
      transparency = body;
    } else if (name === 'IDAT') {
      data.push(body);
    } else if (name === 'IEND') {
      break;
    }
    offset += 12 + length;
  }
  if (!width || !height || !(type in CHANNELS)) throw new Error('This PNG has no readable image header.');
  if (interlace !== 0) throw new Error("Interlaced PNGs aren't supported: save it without interlacing.");
  if (type === 3 && !palette) throw new Error('This indexed PNG has no palette.');

  const raw = await pipe(new Blob(data), new DecompressionStream('deflate'));
  const channels = CHANNELS[type];
  const bitsPerPixel = channels * depth;
  const stride = Math.ceil((width * bitsPerPixel) / 8);
  const step = Math.max(1, bitsPerPixel >> 3);
  if (raw.length < height * (stride + 1)) throw new Error('This PNG is truncated.');

  // Undo the per-row filters in place.
  const rows = new Uint8Array(height * stride);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)];
    const source = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
    const row = rows.subarray(y * stride, (y + 1) * stride);
    const above = y > 0 ? rows.subarray((y - 1) * stride, y * stride) : null;
    for (let i = 0; i < stride; i++) {
      const a = i >= step ? row[i - step] : 0;
      const b = above ? above[i] : 0;
      const c = above && i >= step ? above[i - step] : 0;
      let value = source[i];
      if (filter === 1) value += a;
      else if (filter === 2) value += b;
      else if (filter === 3) value += (a + b) >> 1;
      else if (filter === 4) {
        const p = a + b - c;
        const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
        value += pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
      }
      row[i] = value & 0xff;
    }
  }

  const sample = (y, index) => {
    // The index-th sample of row y, at the image's bit depth.
    const row = y * stride;
    if (depth === 8) return rows[row + index];
    if (depth === 16) return rows[row + index * 2];  // High byte is enough for 8-bit output.
    const bit = index * depth;
    return (rows[row + (bit >> 3)] >> (8 - depth - (bit & 7))) & ((1 << depth) - 1);
  };
  const rawSample16 = (y, index) => (depth === 16 ? (rows[y * stride + index * 2] << 8) | rows[y * stride + index * 2 + 1] : sample(y, index));
  const scale = depth >= 8 ? 1 : 255 / ((1 << depth) - 1);

  const rgba = new Uint8Array(width * height * 4);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const out = (y * width + x) * 4;
      const first = x * channels;
      if (type === 3) {
        const index = sample(y, x);
        rgba[out] = palette[index * 3];
        rgba[out + 1] = palette[index * 3 + 1];
        rgba[out + 2] = palette[index * 3 + 2];
        rgba[out + 3] = transparency && index < transparency.length ? transparency[index] : 255;
      } else if (type === 0 || type === 4) {
        const grey = Math.round(sample(y, first) * scale);
        rgba[out] = rgba[out + 1] = rgba[out + 2] = grey;
        let alpha = type === 4 ? sample(y, first + 1) : 255;
        if (type === 0 && transparency && rawSample16(y, first) === ((transparency[0] << 8) | transparency[1])) alpha = 0;
        rgba[out + 3] = alpha;
      } else {
        rgba[out] = sample(y, first);
        rgba[out + 1] = sample(y, first + 1);
        rgba[out + 2] = sample(y, first + 2);
        let alpha = type === 6 ? sample(y, first + 3) : 255;
        if (type === 2 && transparency && transparency.length >= 6) {
          const key = [0, 1, 2].map((c) => (transparency[c * 2] << 8) | transparency[c * 2 + 1]);
          if ([0, 1, 2].every((c) => rawSample16(y, first + c) === key[c])) alpha = 0;
        }
        rgba[out + 3] = alpha;
      }
    }
  }
  return { width, height, rgba };
}

function chunk(name, body) {
  const out = new Uint8Array(12 + body.length);
  const view = new DataView(out.buffer);
  view.setUint32(0, body.length);
  for (let i = 0; i < 4; i++) out[4 + i] = name.charCodeAt(i);
  out.set(body, 8);
  view.setUint32(8 + body.length, crc32(out, 4, 8 + body.length));
  return out;
}

/**
 * Encodes 8-bit RGBA as a PNG (colour type 6, tagged sRGB like Aseprite's).
 * @param {number} width
 * @param {number} height
 * @param {Uint8Array} rgba
 * @returns {Promise<Uint8Array>}
 */
export function encodePng(width, height, rgba) {
  return encode(width, height, rgba, 4, 6);
}

/**
 * Encodes 8-bit grey (one byte a pixel) as a PNG (colour type 0, tagged sRGB), as the
 * room height layers are stored.
 * @returns {Promise<Uint8Array>}
 */
export function encodeGreyPng(width, height, grey) {
  return encode(width, height, grey, 1, 0);
}

async function encode(width, height, data, channels, colorType) {
  const stride = width * channels;
  const raw = new Uint8Array(height * (stride + 1));
  for (let y = 0; y < height; y++) {
    // Sub filter: flat areas of one colour compress to almost nothing.
    const out = y * (stride + 1);
    raw[out] = 1;
    for (let i = 0; i < stride; i++) {
      const value = data[y * stride + i];
      raw[out + 1 + i] = (value - (i >= channels ? data[y * stride + i - channels] : 0)) & 0xff;
    }
  }
  const header = new Uint8Array(13);
  const headerView = new DataView(header.buffer);
  headerView.setUint32(0, width);
  headerView.setUint32(4, height);
  header[8] = 8;
  header[9] = colorType;
  const parts = [
    new Uint8Array(SIGNATURE),
    chunk('IHDR', header),
    chunk('sRGB', new Uint8Array([0])),
    chunk('IDAT', await pipe(raw, new CompressionStream('deflate'))),
    chunk('IEND', new Uint8Array(0)),
  ];
  const out = new Uint8Array(parts.reduce((sum, part) => sum + part.length, 0));
  let at = 0;
  for (const part of parts) {
    out.set(part, at);
    at += part.length;
  }
  return out;
}
