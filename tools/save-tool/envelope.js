// The save envelope (Q35), as src/core/save/save_envelope.gd writes it:
//   "PSAV", u8 version (1), 16-byte IV, then AES-256-CBC (no padding scheme) of:
//   u32 JSON size, u32 deflated size, SHA-256 of the deflated bytes, the deflated
//   (zlib) JSON, zero padding to 16. The key is SHA-256 of KEY_TEXT.
// Keep this in step with save_envelope.gd; test/envelope.test.js checks both read the
// same fixture.

import { createCipheriv, createDecipheriv, createHash, randomBytes } from 'node:crypto';
import { deflateSync, inflateSync } from 'node:zlib';

export const MAGIC = Buffer.from('PSAV', 'ascii');
export const VERSION = 1;
export const KEY_TEXT = 'procedural-arpg/save-envelope/1';
const HEADER_SIZE = 4 + 1 + 16;

const sha256 = (bytes) => createHash('sha256').update(bytes).digest();
const key = () => sha256(Buffer.from(KEY_TEXT, 'utf8'));

// Godot's JSON.stringify(data, "", true): sorted keys, no spaces, whole floats as "1.0".
export function godotJson(value) {
  if (value === null) return 'null';
  if (Array.isArray(value)) return `[${value.map(godotJson).join(',')}]`;
  if (typeof value === 'object') {
    const keys = Object.keys(value).sort();
    return `{${keys.map((k) => `${JSON.stringify(k)}:${godotJson(value[k])}`).join(',')}}`;
  }
  return JSON.stringify(value);
}

// The save's data, or throws with the reason.
export function open(bytes) {
  const buffer = Buffer.from(bytes);
  if (buffer.length < HEADER_SIZE + 48 || !buffer.subarray(0, 4).equals(MAGIC)) {
    throw new Error('not a save file');
  }
  if (buffer[4] !== VERSION) throw new Error(`save envelope version ${buffer[4]} is not supported`);
  const cipher = buffer.subarray(HEADER_SIZE);
  if (cipher.length % 16 !== 0) throw new Error('save file is damaged (truncated)');
  const decipher = createDecipheriv('aes-256-cbc', key(), buffer.subarray(5, HEADER_SIZE));
  decipher.setAutoPadding(false);
  const plain = Buffer.concat([decipher.update(cipher), decipher.final()]);
  const jsonSize = plain.readUInt32LE(0);
  const packedSize = plain.readUInt32LE(4);
  if (packedSize > plain.length - 40) throw new Error('save file is damaged (bad sizes)');
  const packed = plain.subarray(40, 40 + packedSize);
  if (!sha256(packed).equals(plain.subarray(8, 40))) throw new Error('save file is damaged (checksum)');
  const json = inflateSync(packed);
  if (json.length !== jsonSize) throw new Error('save file is damaged (size)');
  return JSON.parse(json.toString('utf8'));
}

// Seals `data` (an object) the way the game does. `iv` is for tests.
export function seal(data, iv = randomBytes(16)) {
  const json = Buffer.from(godotJson(data), 'utf8');
  const packed = deflateSync(json);
  const header = Buffer.alloc(8);
  header.writeUInt32LE(json.length, 0);
  header.writeUInt32LE(packed.length, 4);
  let plain = Buffer.concat([header, sha256(packed), packed]);
  plain = Buffer.concat([plain, Buffer.alloc((16 - (plain.length % 16)) % 16)]);
  const cipher = createCipheriv('aes-256-cbc', key(), iv);
  cipher.setAutoPadding(false);
  return Buffer.concat([MAGIC, Buffer.from([VERSION]), iv, cipher.update(plain), cipher.final()]);
}
