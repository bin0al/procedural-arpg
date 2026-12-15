// Reads, trims and writes binary glTF (.glb) files. Plain JS, no dependencies (Q18).
//
// subset() builds a new GLB from a skeleton source plus named clips from any number of
// sources that share its node names. Data is copied byte for byte (no resampling), and
// the output depends only on the inputs, so an unchanged selection rewrites identical
// bytes and Git LFS stores nothing new.

const GLB_MAGIC = 0x46546c67; // "glTF"
const CHUNK_JSON = 0x4e4f534a;
const CHUNK_BIN = 0x004e4942;

export function readGlb(bytes) {
  const data = Buffer.from(bytes);
  if (data.length < 20 || data.readUInt32LE(0) !== GLB_MAGIC) throw new Error('not a binary glTF file');
  if (data.readUInt32LE(4) !== 2) throw new Error(`unsupported glTF container version ${data.readUInt32LE(4)}`);
  let offset = 12;
  let json = null;
  let bin = Buffer.alloc(0);
  while (offset + 8 <= data.length) {
    const length = data.readUInt32LE(offset);
    const type = data.readUInt32LE(offset + 4);
    const chunk = data.subarray(offset + 8, offset + 8 + length);
    if (type === CHUNK_JSON) json = JSON.parse(chunk.toString('utf8'));
    else if (type === CHUNK_BIN) bin = chunk;
    offset += 8 + length;
  }
  if (json === null) throw new Error('glTF file has no JSON chunk');
  return { json, bin };
}

export function writeGlb({ json, bin }) {
  const jsonBytes = pad(Buffer.from(JSON.stringify(json), 'utf8'), 0x20);
  const binBytes = pad(Buffer.from(bin), 0x00);
  const chunks = [chunk(CHUNK_JSON, jsonBytes)];
  if (binBytes.length > 0) chunks.push(chunk(CHUNK_BIN, binBytes));
  const body = Buffer.concat(chunks);
  const header = Buffer.alloc(12);
  header.writeUInt32LE(GLB_MAGIC, 0);
  header.writeUInt32LE(2, 4);
  header.writeUInt32LE(12 + body.length, 8);
  return Buffer.concat([header, body]);
}

export function clipNames(doc) {
  return (doc.json.animations ?? []).map((animation) => animation.name);
}

// skeleton: a document whose scene, nodes and skins the output keeps.
// mesh: keep the skeleton document's meshes and materials (a body), or drop them (clips).
// clips: [{ doc, name }] in output order; each doc's animation targets are matched to the
// skeleton's nodes by name.
export function subset({ skeleton, mesh = false, clips = [], generator = 'asset-pull' }) {
  const source = skeleton.json;
  if ((source.images ?? []).length > 0 || (source.textures ?? []).length > 0) {
    throw new Error('sources with images or textures are not supported yet');
  }
  const out = new Builder();
  const sceneIndex = source.scene ?? 0;
  const nodes = source.nodes.map((node) => {
    const copy = structuredClone(node);
    if (!mesh) {
      delete copy.mesh;
      delete copy.skin;
    }
    return copy;
  });
  const json = {
    asset: { version: '2.0', generator },
    scene: 0,
    scenes: [structuredClone(source.scenes[sceneIndex])],
    nodes,
  };
  if (mesh && source.materials) json.materials = structuredClone(source.materials);
  if (mesh && source.meshes) {
    json.meshes = source.meshes.map((m) => ({
      ...structuredClone(m),
      primitives: m.primitives.map((primitive) => remapPrimitive(primitive, skeleton, out)),
    }));
  }
  if (source.skins) {
    json.skins = source.skins.map((skin) => {
      const copy = structuredClone(skin);
      if (skin.inverseBindMatrices !== undefined) copy.inverseBindMatrices = out.accessor(skeleton, skin.inverseBindMatrices);
      return copy;
    });
  }

  const byName = new Map(source.nodes.map((node, index) => [node.name, index]));
  const seen = new Set();
  const animations = [];
  for (const { doc, name } of clips) {
    if (seen.has(name)) throw new Error(`clip "${name}" is listed twice`);
    seen.add(name);
    const animation = (doc.json.animations ?? []).find((a) => a.name === name);
    if (!animation) throw new Error(`no clip named "${name}"${suggest(name, clipNames(doc))}`);
    animations.push({
      name: animation.name,
      samplers: animation.samplers.map((sampler) => ({
        ...structuredClone(sampler),
        input: out.accessor(doc, sampler.input),
        output: out.accessor(doc, sampler.output),
      })),
      channels: animation.channels.map((channel) => {
        const copy = structuredClone(channel);
        if (channel.target.node !== undefined) {
          const nodeName = doc.json.nodes[channel.target.node].name;
          const target = doc === skeleton ? channel.target.node : byName.get(nodeName);
          if (target === undefined) throw new Error(`clip "${name}" animates "${nodeName}", which the skeleton lacks`);
          copy.target.node = target;
        }
        return copy;
      }),
    });
  }
  if (animations.length > 0) json.animations = animations;

  json.accessors = out.accessors;
  json.bufferViews = out.views;
  const bin = Buffer.concat(out.chunks);
  if (bin.length > 0) json.buffers = [{ byteLength: bin.length }];
  else {
    delete json.accessors;
    delete json.bufferViews;
  }
  return { json, bin };
}

function remapPrimitive(primitive, doc, out) {
  const copy = structuredClone(primitive);
  copy.attributes = Object.fromEntries(
    Object.entries(primitive.attributes).map(([key, index]) => [key, out.accessor(doc, index)]),
  );
  if (primitive.indices !== undefined) copy.indices = out.accessor(doc, primitive.indices);
  if (primitive.targets) {
    copy.targets = primitive.targets.map((target) =>
      Object.fromEntries(Object.entries(target).map(([key, index]) => [key, out.accessor(doc, index)])),
    );
  }
  return copy;
}

// Collects accessors and buffer views from several documents into one buffer, each
// copied once, in first-use order.
class Builder {
  constructor() {
    this.accessors = [];
    this.views = [];
    this.chunks = [];
    this.length = 0;
    this.accessorIds = new Map();
    this.viewIds = new Map();
    this.docIds = new Map();
  }

  key(doc, index) {
    if (!this.docIds.has(doc)) this.docIds.set(doc, this.docIds.size);
    return `${this.docIds.get(doc)}:${index}`;
  }

  accessor(doc, index) {
    const key = this.key(doc, index);
    if (this.accessorIds.has(key)) return this.accessorIds.get(key);
    const copy = structuredClone(doc.json.accessors[index]);
    if (copy.bufferView !== undefined) copy.bufferView = this.view(doc, copy.bufferView);
    if (copy.sparse) {
      copy.sparse.indices.bufferView = this.view(doc, copy.sparse.indices.bufferView);
      copy.sparse.values.bufferView = this.view(doc, copy.sparse.values.bufferView);
    }
    this.accessors.push(copy);
    this.accessorIds.set(key, this.accessors.length - 1);
    return this.accessors.length - 1;
  }

  view(doc, index) {
    const key = this.key(doc, index);
    if (this.viewIds.has(key)) return this.viewIds.get(key);
    const view = doc.json.bufferViews[index];
    if ((view.buffer ?? 0) !== 0) throw new Error('only single-buffer glTF files are supported');
    const start = view.byteOffset ?? 0;
    const bytes = doc.bin.subarray(start, start + view.byteLength);
    const padding = (4 - (this.length % 4)) % 4;
    if (padding) this.push(Buffer.alloc(padding));
    const copy = { ...structuredClone(view), buffer: 0, byteOffset: this.length };
    this.push(bytes);
    this.views.push(copy);
    this.viewIds.set(key, this.views.length - 1);
    return this.views.length - 1;
  }

  push(bytes) {
    this.chunks.push(bytes);
    this.length += bytes.length;
  }
}

function chunk(type, bytes) {
  const header = Buffer.alloc(8);
  header.writeUInt32LE(bytes.length, 0);
  header.writeUInt32LE(type, 4);
  return Buffer.concat([header, bytes]);
}

function pad(bytes, fill) {
  const extra = (4 - (bytes.length % 4)) % 4;
  return extra ? Buffer.concat([bytes, Buffer.alloc(extra, fill)]) : bytes;
}

function suggest(name, names) {
  const lower = name.toLowerCase();
  const close = names.filter((n) => n.toLowerCase().includes(lower) || lower.includes(n.toLowerCase().replace(/_loop$/, '')));
  return close.length ? ` (did you mean ${close.slice(0, 4).map((n) => `"${n}"`).join(', ')}?)` : '';
}
