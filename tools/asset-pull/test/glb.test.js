import assert from 'node:assert/strict';
import { test } from 'node:test';
import { clipNames, readGlb, subset, writeGlb } from '../glb.js';
import { buildOutputs, importStub } from '../pull.js';

// A tiny rigged glTF: root > bone, a one-triangle mesh skinned to it, and clips that
// move the bone. `order` lets a second source list the same nodes in another order.
function sample({ clips = ['Idle_Loop', 'Swing'], order = ['Armature', 'bone', 'Body'], marker = 1 } = {}) {
  const parts = [];
  const accessors = [];
  const views = [];
  let length = 0;
  function add(floats, type, count, extra = {}) {
    const bytes = Buffer.from(new Float32Array(floats).buffer);
    views.push({ buffer: 0, byteOffset: length, byteLength: bytes.length });
    parts.push(bytes);
    length += bytes.length;
    accessors.push({ bufferView: views.length - 1, componentType: 5126, count, type, ...extra });
    return accessors.length - 1;
  }
  const at = Object.fromEntries(order.map((name, index) => [name, index]));
  const nodes = order.map((name) => ({ name }));
  nodes[at.Armature].children = [at.bone, at.Body];
  nodes[at.Body].mesh = 0;
  nodes[at.Body].skin = 0;
  const position = add([0, 0, 0, 1, 0, 0, 0, 1, 0], 'VEC3', 3, { min: [0, 0, 0], max: [1, 1, 0] });
  const ibm = add([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], 'MAT4', 1);
  const animations = clips.map((name, i) => {
    const input = add([0, 1], 'SCALAR', 2, { min: [0], max: [1] });
    const output = add([0, 0, 0, marker, i, 0], 'VEC3', 2);
    return { name, samplers: [{ input, output, interpolation: 'LINEAR' }], channels: [{ sampler: 0, target: { node: at.bone, path: 'translation' } }] };
  });
  const json = {
    asset: { version: '2.0' },
    scene: 0,
    scenes: [{ nodes: [at.Armature] }],
    nodes,
    materials: [{ name: 'M_Main' }],
    meshes: [{ name: 'Body', primitives: [{ attributes: { POSITION: position }, material: 0 }] }],
    skins: [{ joints: [at.bone], inverseBindMatrices: ibm }],
    animations,
    accessors,
    bufferViews: views,
    buffers: [{ byteLength: length }],
  };
  return readGlb(writeGlb({ json, bin: Buffer.concat(parts) }));
}

function translation(doc, clip) {
  const animation = doc.json.animations.find((a) => a.name === clip);
  const accessor = doc.json.accessors[animation.samplers[0].output];
  const view = doc.json.bufferViews[accessor.bufferView];
  return Array.from(new Float32Array(doc.bin.buffer.slice(doc.bin.byteOffset + view.byteOffset, doc.bin.byteOffset + view.byteOffset + view.byteLength)));
}

test('round-trips a GLB', () => {
  const doc = sample();
  const again = readGlb(writeGlb(doc));
  assert.deepEqual(again.json, doc.json);
  assert.ok(again.bin.equals(doc.bin));
});

test('a body keeps the mesh and skin and drops every clip', () => {
  const doc = sample();
  const body = readGlb(writeGlb(subset({ skeleton: doc, mesh: true })));
  assert.equal(body.json.meshes.length, 1);
  assert.equal(body.json.nodes[2].mesh, 0);
  assert.equal(body.json.nodes[2].skin, 0);
  assert.equal(body.json.animations, undefined);
  assert.equal(body.json.accessors.length, 2);
});

test('a clip set keeps the skeleton and only the chosen clips, byte for byte', () => {
  const doc = sample();
  const out = readGlb(writeGlb(subset({ skeleton: doc, clips: [{ doc, name: 'Swing' }] })));
  assert.deepEqual(clipNames(out), ['Swing']);
  assert.equal(out.json.meshes, undefined);
  assert.equal(out.json.nodes[2].mesh, undefined);
  assert.equal(out.json.skins.length, 1);
  assert.deepEqual(translation(out, 'Swing'), translation(doc, 'Swing'));
  assert.ok(out.bin.length < doc.bin.length);
  for (const view of out.json.bufferViews) assert.equal(view.byteOffset % 4, 0);
});

test('clips from another source are retargeted to the skeleton by node name', () => {
  const skeleton = sample({ clips: [] });
  const other = sample({ clips: ['Bow_Shoot'], order: ['bone', 'Body', 'Armature'], marker: 7 });
  const out = subset({ skeleton, clips: [{ doc: other, name: 'Bow_Shoot' }] });
  assert.equal(out.json.animations[0].channels[0].target.node, 1);
  assert.deepEqual(translation(readGlb(writeGlb(out)), 'Bow_Shoot'), [0, 0, 0, 7, 0, 0]);
});

test('the same inputs give identical bytes', () => {
  const doc = sample();
  const build = () => writeGlb(subset({ skeleton: doc, clips: [{ doc, name: 'Idle_Loop' }, { doc, name: 'Swing' }] }));
  assert.ok(build().equals(build()));
});

test('unknown and repeated clips are errors that suggest names', () => {
  const doc = sample();
  assert.throws(() => subset({ skeleton: doc, clips: [{ doc, name: 'Idle' }] }), /no clip named "Idle" \(did you mean "Idle_Loop"/);
  assert.throws(() => subset({ skeleton: doc, clips: [{ doc, name: 'Swing' }, { doc, name: 'Swing' }] }), /listed twice/);
});

test('a clip animating a node the skeleton lacks is an error', () => {
  const skeleton = sample({ clips: [], order: ['Armature', 'bone', 'Body'] });
  const other = sample({ clips: ['Odd'] });
  other.json.nodes[1].name = 'tail';
  assert.throws(() => subset({ skeleton, clips: [{ doc: other, name: 'Odd' }] }), /animates "tail"/);
});

test('outputs are built from the manifest by source id', () => {
  const docs = { a: { doc: sample() }, b: { doc: sample({ clips: ['Bow_Shoot'] }) } };
  const manifest = {
    outputs: {
      'x/body.glb': { skeleton: 'a', mesh: true },
      'x/clips.glb': { skeleton: 'a', clips: { a: ['Swing'], b: ['Bow_Shoot'] } },
    },
  };
  const outputs = buildOutputs(manifest, docs);
  assert.deepEqual(clipNames(readGlb(outputs['x/clips.glb'])), ['Swing', 'Bow_Shoot']);
  assert.throws(() => buildOutputs({ outputs: { 'y.glb': { skeleton: 'missing' } } }, docs), /unknown skeleton source/);
});

test('the import stub names the bone map and the silhouette fixer', () => {
  const stub = importStub({ skeleton_path: 'Armature/Skeleton3D', bone_map: 'res://bone_map.tres' });
  assert.match(stub, /"PATH:Armature\/Skeleton3D"/);
  assert.match(stub, /Resource\("res:\/\/bone_map.tres"\)/);
  assert.match(stub, /fix_silhouette\/enable": true/);
});
