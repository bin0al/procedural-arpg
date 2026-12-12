#!/usr/bin/env node
// Opens and seals the game's save files (Q35), for debugging and support.
//   node save-tool.js open <file.sav> [out.json]    prints (or writes) the save's JSON
//   node save-tool.js seal <file.json> <out.sav>    seals JSON as a save file
// Saves live in Godot's user data folder, under saves/characters and saves/campaigns
// (on Windows, %APPDATA%\Godot\app_userdata\<project name>\saves). The game checks what
// it loads, so a sealed file with bad fields is reported, not loaded.

import { readFileSync, writeFileSync } from 'node:fs';
import { open, seal } from './envelope.js';

const [command, input, output] = process.argv.slice(2);
try {
  if (command === 'open' && input) {
    const text = `${JSON.stringify(open(readFileSync(input)), null, 2)}\n`;
    if (output) writeFileSync(output, text);
    else process.stdout.write(text);
  } else if (command === 'seal' && input && output) {
    writeFileSync(output, seal(JSON.parse(readFileSync(input, 'utf8'))));
  } else {
    console.error('usage: node save-tool.js open <file.sav> [out.json]\n       node save-tool.js seal <file.json> <out.sav>');
    process.exit(2);
  }
} catch (error) {
  console.error(`${input}: ${error.message}`);
  process.exit(1);
}
