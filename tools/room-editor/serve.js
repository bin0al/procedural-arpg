// Local server for the room editor: /editor/ is this folder, everything else is the web
// build in build/web/, the same layout as GitHub Pages. /editor/tiles/ is data/tiles/
// plus an index.json listing it, as CI deploys it. No dependencies.
//   node tools/room-editor/serve.js [--port=8070]
import { createServer } from 'node:http';
import { readFile, readdir, stat } from 'node:fs/promises';
import { dirname, extname, join, normalize, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const editorRoot = here;
const buildRoot = resolve(here, '../../build/web');
const tilesRoot = resolve(here, '../../data/tiles');
const port = Number((process.argv.find((a) => a.startsWith('--port=')) || '--port=8070').split('=')[1]);

const TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
  '.wasm': 'application/wasm',
  '.pck': 'application/octet-stream',
};

function inside(root, path) {
  const full = normalize(join(root, path));
  return full === root || full.startsWith(root + sep) ? full : null;
}

createServer(async (request, response) => {
  const url = new URL(request.url, 'http://localhost');
  let path = decodeURIComponent(url.pathname);
  if (path === '/editor') {
    response.writeHead(301, { Location: '/editor/' }).end();
    return;
  }
  if (path === '/editor/tiles/index.json') {
    const files = (await readdir(tilesRoot)).filter((f) => f.endsWith('.json')).sort();
    response.writeHead(200, { 'Content-Type': TYPES['.json'], 'Cache-Control': 'no-cache' }).end(JSON.stringify(files));
    return;
  }
  const fromTiles = path.startsWith('/editor/tiles/');
  const fromEditor = path.startsWith('/editor/');
  const root = fromTiles ? tilesRoot : fromEditor ? editorRoot : buildRoot;
  if (fromTiles) path = path.slice('/editor/tiles'.length);
  else if (fromEditor) path = path.slice('/editor'.length);
  if (path.endsWith('/')) path += 'index.html';
  const file = inside(root, path);
  try {
    if (!file || !(await stat(file)).isFile()) throw new Error('missing');
    const body = await readFile(file);
    response.writeHead(200, { 'Content-Type': TYPES[extname(file)] || 'application/octet-stream', 'Cache-Control': 'no-cache' });
    response.end(body);
  } catch {
    response.writeHead(404, { 'Content-Type': 'text/plain' }).end('Not found: ' + url.pathname);
  }
}).listen(port, '127.0.0.1', () => {
  console.log(`Room editor: http://localhost:${port}/editor/ (web build from ${buildRoot})`);
});
