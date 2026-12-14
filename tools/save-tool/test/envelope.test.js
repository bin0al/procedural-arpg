import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { open, seal } from '../envelope.js';

// Written by the game (tests/unit/core/test_saves.gd checks it is current).
const FIXTURE = new URL('../../../tests/support/fixture_character.sav', import.meta.url);
// Written by this tool; the game's tests open it. (Node's zlib compresses a little
// differently from Godot's, so the two seal different bytes for the same JSON.)
const FIXTURE_FROM_TOOL = new URL('../../../tests/support/fixture_character_tool.sav', import.meta.url);
const IV = Buffer.from([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]);

test('opens a save the game sealed', () => {
  const data = open(readFileSync(FIXTURE));
  assert.equal(data.format, 'character');
  assert.equal(data.id, '0123456789abcdef');
  assert.equal(data.name, 'Fixture Knight');
  assert.equal(data.xp, 250);
  assert.deepEqual(data.attributes, { mgt: 1, spi: 1 });
  assert.equal(data.gold, 120);
});

test('the fixture for the game is current', () => {
  assert.deepEqual(seal(open(readFileSync(FIXTURE)), IV), readFileSync(FIXTURE_FROM_TOOL));
});

test('round-trips and catches damage', () => {
  const sealed = seal({ name: 'Ásta', list: [1.5, 'two'] });
  assert.deepEqual(open(sealed), { name: 'Ásta', list: [1.5, 'two'] });
  const damaged = Buffer.from(sealed);
  damaged[30] ^= 1;
  assert.throws(() => open(damaged), /damaged/);
  assert.throws(() => open(Buffer.from('{"name": "x"}')), /not a save file/);
});
