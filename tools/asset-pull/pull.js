#!/usr/bin/env node
// Pulls the parts of large third-party asset packs that the game uses into assets/.
//
// The packs live in a local vault outside the repository (ARPG_VAULT, default
// ~/GameAssets), never in git. assets.json lists each source file (with its SHA-256) and
// each output: a body (skeleton + mesh) or a set of clips (skeleton, no mesh). Only the
// outputs are committed, through Git LFS. CI never needs the vault.
//
//   node pull.js              write every output (unchanged bytes are left alone)
//   node pull.js --check      exit 1 if an output is missing or differs from the vault
//   node pull.js --list ual2  print a source's clip names
//   node pull.js --rehash     record the vault's current source hashes (new pack version)

import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { clipNames, readGlb, subset, writeGlb } from './glb.js';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '..', '..');
const manifestPath = join(here, 'assets.json');

export function vaultDir() {
  return process.env.ARPG_VAULT || join(homedir(), 'GameAssets');
}

function sha256(bytes) {
  return createHash('sha256').update(bytes).digest('hex');
}

function loadSources(manifest, { verify = true } = {}) {
  const vault = vaultDir();
  const docs = {};
  for (const [id, source] of Object.entries(manifest.sources)) {
    const path = join(vault, source.file);
    if (!existsSync(path)) {
      throw new Error(`${id}: ${path} is missing. Unpack "${source.from}" into the vault (${vault}), or set ARPG_VAULT.`);
    }
    const bytes = readFileSync(path);
    const hash = sha256(bytes);
    if (verify && hash !== source.sha256) {
      throw new Error(`${id}: ${source.file} has changed (sha256 ${hash.slice(0, 12)}…, expected ${String(source.sha256).slice(0, 12)}…). ` +
        'If this is a new pack version on purpose, run with --rehash, then pull and review.');
    }
    docs[id] = { doc: readGlb(bytes), hash };
  }
  return docs;
}

export function buildOutputs(manifest, docs) {
  const results = {};
  for (const [file, output] of Object.entries(manifest.outputs)) {
    const skeleton = docs[output.skeleton]?.doc;
    if (!skeleton) throw new Error(`${file}: unknown skeleton source "${output.skeleton}"`);
    const clips = [];
    for (const [id, names] of Object.entries(output.clips ?? {})) {
      const doc = docs[id]?.doc;
      if (!doc) throw new Error(`${file}: unknown clip source "${id}"`);
      for (const name of names) clips.push({ doc, name });
    }
    try {
      results[file] = writeGlb(subset({ skeleton, mesh: output.mesh === true, clips, generator: 'procedural-arpg asset-pull' }));
    } catch (error) {
      throw new Error(`${file}: ${error.message}`);
    }
  }
  return results;
}

// Godot fills in every other import option on its first import and keeps these.
export function importStub(settings) {
  return [
    '[remap]',
    '',
    'importer="scene"',
    'importer_version=1',
    '',
    '[params]',
    '',
    '_subresources={',
    '"nodes": {',
    `"PATH:${settings.skeleton_path}": {`,
    `"retarget/bone_map": Resource("${settings.bone_map}"),`,
    '"retarget/rest_fixer/fix_silhouette/enable": true',
    '}',
    '}',
    '}',
    '',
  ].join('\n');
}

function main(args) {
  const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));
  if (args[0] === '--list') {
    const docs = loadSources(manifest, { verify: false });
    const entry = docs[args[1]];
    if (!entry) throw new Error(`unknown source "${args[1]}"; sources: ${Object.keys(manifest.sources).join(', ')}`);
    console.log(clipNames(entry.doc).join('\n'));
    return 0;
  }
  if (args[0] === '--rehash') {
    const docs = loadSources(manifest, { verify: false });
    for (const [id, entry] of Object.entries(docs)) manifest.sources[id].sha256 = entry.hash;
    writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
    console.log('recorded hashes for', Object.keys(docs).join(', '));
    return 0;
  }
  const check = args[0] === '--check';
  const outputs = buildOutputs(manifest, loadSources(manifest));
  let stale = 0;
  for (const [file, bytes] of Object.entries(outputs)) {
    const path = join(root, file);
    const same = existsSync(path) && readFileSync(path).equals(bytes);
    if (check) {
      if (!same) {
        console.log(`stale: ${file}`);
        stale += 1;
      }
      continue;
    }
    mkdirSync(dirname(path), { recursive: true });
    if (!same) writeFileSync(path, bytes);
    if (!existsSync(`${path}.import`)) writeFileSync(`${path}.import`, importStub(manifest.import));
    console.log(`${same ? 'unchanged' : 'wrote    '} ${file} (${(bytes.length / 1024).toFixed(0)} KiB)`);
  }
  return stale > 0 ? 1 : 0;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    process.exitCode = main(process.argv.slice(2));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
