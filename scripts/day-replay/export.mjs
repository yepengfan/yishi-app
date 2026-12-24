// Exports the approved day replay prototype (three.js) into the assets the RealityKit scene loads.
//   npm install --prefix <dir> playwright-core && node scripts/day-replay/export.mjs <prototype.html> <node_modules dir> [out]
// Geometry is dumped straight from the prototype's scene graph so nothing is remodelled by hand.
// USDZExporter was not used: it drops bump maps, instanced meshes and double-sided flags.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import {createRequire} from 'node:module';

const [html, modules, outArg] = process.argv.slice(2);
if (!html || !modules) throw new Error('usage: export.mjs <prototype.html> <node_modules> [out]');
const {chromium} = createRequire(path.resolve(modules, 'x.js'))('playwright-core');
const out = outArg ?? new URL('../../apple/Sources/YishiReplayRoom/Assets', import.meta.url).pathname;
fs.mkdirSync(out, {recursive: true});

const cache = `${process.env.HOME}/Library/Caches/ms-playwright`;
const find = (dir, test) => fs.readdirSync(dir).filter(test).map(x => `${dir}/${x}`);
const executablePath = process.env.CHROMIUM ?? (() => {
  const root = find(cache, x => /^chromium-\d+$/.test(x)).sort().pop() + '/chrome-mac-arm64';
  return find(find(root, x => x.endsWith('.app'))[0] + '/Contents/MacOS', () => true)[0];
})();

const names = ['ren', 'RoomEnvironment', 'S', 'THREE', 'V', 'parts', 'hem', 'col', 'cfl', 'cfr', 'pcl', 'pcr', 'hL', 'hR', 'head', 'eyes', 'lids', 'brows', 'mouth', 'mouthO',
  'hs', 'pen', 'slip', 'cat', 'cb2', 'ch', 'toms', 'book', 'flip', 'lap', 'lid', 'scr', 'mugH', 'hh', 'mh', 'sh2', 'cg', 'bg', 'bulbM', 'disc', 'bulb',
  'bMat', 'sky', 'shaft', 'dust', 'steam', 'fx', 'block', 'top', 'topT', 'pants', 'sock', 'lamp', 'T'];
const source = fs.readFileSync(html, 'utf8');
const end = source.lastIndexOf('</script>');
const temp = path.join(path.dirname(path.resolve(html)), `.export-${process.pid}.html`);
const work = fs.mkdtempSync('/tmp/day-replay-export-');
const page_ = path.join(work, path.basename(temp));
fs.writeFileSync(page_, source.slice(0, end) + `\n;window.__x={${names.join(',')}};` + source.slice(end));

const browser = await chromium.launch({executablePath, headless: true, args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist']});
const page = await browser.newPage({viewport: {width: 900, height: 900}});
page.on('pageerror', e => { throw e; });
await page.goto('file://' + page_ + '#t=2');
await page.waitForFunction('window.__x', null, {timeout: 60000});

const result = await page.evaluate(async () => {
  const x = window.__x, {S, THREE, V} = x;
  const node = new Map();            // object -> dynamic node name
  const mark = (o, n) => node.set(o, n);
  const moved = fn => {              // finds the meshes a closure drives by watching what it moves
    const list = S.children.filter(o => o.isMesh), key = o => [...o.position, ...o.quaternion, ...o.scale].join();
    fn(V(9, 9, 9), V(9, 10, 9)); const a = list.map(key); fn(V(-7, 5, 3), V(-6, 5, 4));
    return list.filter((o, i) => key(o) != a[i]);
  };
  for (const k in x.parts) moved(x.parts[k]).forEach((o, i) => mark(o, `${k}.${'cab'[i]}`));
  for (const k of ['hem', 'col', 'cfl', 'cfr', 'pcl', 'pcr']) moved((p, q) => x[k](p, q, .5)).forEach(o => mark(o, k));
  for (const k of ['hL', 'hR', 'head', 'mouth', 'mouthO', 'hs', 'pen', 'slip', 'cat', 'cb2', 'ch', 'book', 'flip', 'lap', 'lid', 'scr', 'mugH', 'hh', 'mh', 'sh2', 'disc', 'bulb']) mark(x[k], k);
  for (const k of ['eyes', 'lids', 'brows']) x[k].forEach((o, i) => mark(o, `${k}.${i}`));
  S.children.forEach(o => { if (o.geometry == x.bg) mark(o, 'bg'); const i = x.cg.indexOf(o.geometry); if (o.isMesh && i >= 0) mark(o, `cg.${i}`); });
  x.toms.forEach((o, i) => mark(o.g, `tom.${i}`));
  const skip = new Set([...x.block, x.sky, x.shaft, x.dust, ...x.steam]);
  const tint = new Map([[x.top, 'top'], [x.topT, 'trim'], [x.pants, 'pants'], [x.sock, 'sock']]);
  const kind = m => m == x.bMat ? 1 : m == x.bulbM ? 2 : m == x.disc.material ? 3 : m == x.scr.material ? 4 : m.isMeshBasicMaterial ? (m.map ? 7 : 6) : 0;

  const textures = [], texID = t => { if (!t) return -1; let i = textures.findIndex(e => e.image == t.image); if (i < 0) { { const c = t.image, data = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; textures.push({image: c, color: t.colorSpace == THREE.SRGBColorSpace, alpha: data.some((v, i) => i % 4 == 3 && v < 255)}); } i = textures.length - 1; } return i; };
  // Reset the driven nodes to identity so geometry is stored in node space.
  const parentNode = o => { for (let p = o.parent; p && p != S; p = p.parent) if (node.has(p)) return p; return null; };
  const nodes = new Map([['static', {parent: null, position: [0, 0, 0], rotation: [0, 0, 0, 1], scale: [1, 1, 1], surfaces: new Map()}]]);
  S.updateMatrixWorld(true);
  for (const [o, n] of node) {
    const p = parentNode(o), m = new THREE.Matrix4().copy(o.matrixWorld);
    if (p) m.premultiply(new THREE.Matrix4().copy(p.matrixWorld).invert());
    const t = new THREE.Vector3(), q = new THREE.Quaternion(), s = new THREE.Vector3();
    if (!o.parent || o.parent == S || o.parent == p) { t.copy(o.position); q.copy(o.quaternion); s.copy(o.scale); } else m.decompose(t, q, s);
    nodes.set(n, {parent: p ? node.get(p) : null, position: [...t], rotation: [q.x, q.y, q.z, q.w], scale: [...s], surfaces: new Map()});
  }
  const stats = {meshes: 0, instances: 0, skipped: 0};
  S.traverse(o => {
    if (!o.isMesh) return;
    if (skip.has(o) || (o.material.transparent && !node.has(o) && o.material.map && o.parent == S)) { stats.skipped++; return; }
    let owner = o; while (owner && !node.has(owner)) owner = owner.parent;
    const name = owner ? node.get(owner) : 'static', dst = nodes.get(name).surfaces;
    const chain = new THREE.Matrix4();
    for (let p = o; p && p != owner && p != S; p = p.parent) { p.updateMatrix(); chain.premultiply(p.matrix); }
    if (name == 'hL') chain.premultiply(new THREE.Matrix4().makeScale(-1, 1, 1));   // bake the mirrored hand
    const m = o.material, k = kind(m), t = m.map ?? m.bumpMap, rep = t ? t.repeat : {x: 1, y: 1}, brep = m.bumpMap ? m.bumpMap.repeat : rep;
    const desc = {map: texID(m.map), bump: texID(m.bumpMap), bumpScale: m.bumpMap ? m.bumpScale : 0, bumpRatio: [brep.x / rep.x, brep.y / rep.y], double: m.side == 2, kind: k, tint: tint.get(m) ?? null, shadow: o.castShadow};
    const key = JSON.stringify(desc);
    if (!dst.has(key)) dst.set(key, {desc, position: [], normal: [], uv: [], color: [], rm: [], index: []});
    const s = dst.get(key), g = o.geometry, P = g.attributes.position, N = g.attributes.normal, U = g.attributes.uv;
    const c = desc.tint || k == 2 || k == 3 || k == 4 ? {r: 1, g: 1, b: 1} : m.color.clone().convertLinearToSRGB();
    const emit = mat => {
      const base = s.position.length / 3, nm = new THREE.Matrix3().getNormalMatrix(mat), v = new THREE.Vector3(), flip = mat.determinant() < 0;
      for (let i = 0; i < P.count; i++) {
        v.fromBufferAttribute(P, i).applyMatrix4(mat); s.position.push(v.x, v.y, v.z);
        v.fromBufferAttribute(N, i).applyMatrix3(nm).normalize(); s.normal.push(v.x, v.y, v.z);
        s.uv.push((U ? U.getX(i) : 0) * rep.x, (U ? U.getY(i) : 0) * rep.y);
        s.color.push(c.r, c.g, c.b); s.rm.push(m.roughness ?? 1, m.metalness ?? 0);
      }
      const ix = g.index ? [...g.index.array] : [...Array(P.count).keys()];
      for (let i = 0; i < ix.length; i += 3) flip ? s.index.push(base + ix[i], base + ix[i + 2], base + ix[i + 1]) : s.index.push(base + ix[i], base + ix[i + 1], base + ix[i + 2]);
      stats.meshes++;
    };
    if (o.isInstancedMesh) for (let i = 0; i < o.count; i++) { const im = new THREE.Matrix4(); o.getMatrixAt(i, im); emit(im.premultiply(chain)); stats.instances++; }
    else emit(chain);
  });
  const f = a => { const b = new Uint8Array(new Float32Array(a).buffer); let s = ''; for (let i = 0; i < b.length; i += 32768) s += String.fromCharCode(...b.subarray(i, i + 32768)); return btoa(s); };
  // Second-order spherical harmonics of the environment three.js lights with.
  const {LightProbeGenerator} = await import('https://cdn.jsdelivr.net/npm/three@0.170.0/examples/jsm/lights/LightProbeGenerator.js');
  const target = new THREE.WebGLCubeRenderTarget(128, {type: THREE.HalfFloatType}), tone = x.ren.toneMapping; x.ren.toneMapping = THREE.NoToneMapping;
  new THREE.CubeCamera(.1, 100, target).update(x.ren, new x.RoomEnvironment()); x.ren.toneMapping = tone;
  const probe = (await LightProbeGenerator.fromCubeRenderTarget(x.ren, target)).sh.coefficients.map(c => [c.x, c.y, c.z]);
  return {
    probe, stats, nodes: [...nodes].map(([name, n]) => ({name, parent: n.parent, position: n.position, rotation: n.rotation, scale: n.scale,
      surfaces: [...n.surfaces.values()].map(s => ({...s.desc, position: f(s.position), normal: f(s.normal), uv: f(s.uv), color: f(s.color), rm: f(s.rm), index: f(s.index)}))})),
    textures: textures.map(t => ({color: t.color, alpha: t.alpha, width: t.image.width, height: t.image.height, png: t.image.toDataURL('image/png').split(',')[1], jpg: t.image.toDataURL('image/jpeg', .92).split(',')[1]})),
  };
});
await browser.close();
fs.rmSync(work, {recursive: true});

// room.bin: per surface, 20-byte vertices (u16 position in the surface bounds, i16 octahedral normal, f32->f16 uv, rgb8 + pad, rough8, metal8) then u32 indices.
const half = v => { const b = new ArrayBuffer(4); new Float32Array(b)[0] = v; const x = new Uint32Array(b)[0], s = (x >> 16) & 0x8000; let e = ((x >> 23) & 255) - 112, m = (x >> 13) & 0x3ff; if (e <= 0) return s; if (e > 30) return s | 0x7bff; const r = (x >> 12) & 1; return s | (((e << 10) | m) + r); };
const chunks = []; let offset = 0, tris = 0, verts = 0;
const decode = s => new Float32Array(new Uint8Array(Buffer.from(s, 'base64')).buffer);
const manifest = {nodes: result.nodes.map(n => ({...n, surfaces: n.surfaces.map(s => {
  const [p, nn, uv, c, rm, ix] = ['position', 'normal', 'uv', 'color', 'rm', 'index'].map(k => decode(s[k])), count = p.length / 3;
  const min = [0, 1, 2].map(a => { let v = 1e9; for (let i = a; i < p.length; i += 3) v = Math.min(v, p[i]); return v; }), max = [0, 1, 2].map(a => { let v = -1e9; for (let i = a; i < p.length; i += 3) v = Math.max(v, p[i]); return v; });
  const vb = Buffer.alloc(count * 20);
  for (let i = 0; i < count; i++) {
    const o = i * 20;
    for (let a = 0; a < 3; a++) vb.writeUInt16LE(Math.round((p[i * 3 + a] - min[a]) / Math.max(1e-9, max[a] - min[a]) * 65535), o + a * 2);
    let [x, y, z] = [nn[i * 3], nn[i * 3 + 1], nn[i * 3 + 2]]; const l = Math.abs(x) + Math.abs(y) + Math.abs(z) || 1; x /= l; y /= l;
    if (z < 0) [x, y] = [(1 - Math.abs(y)) * (x >= 0 ? 1 : -1), (1 - Math.abs(x)) * (y >= 0 ? 1 : -1)];
    vb.writeInt16LE(Math.round(x * 32767), o + 6); vb.writeInt16LE(Math.round(y * 32767), o + 8);
    vb.writeUInt16LE(half(uv[i * 2]), o + 10); vb.writeUInt16LE(half(uv[i * 2 + 1]), o + 12);
    for (let a = 0; a < 3; a++) vb[o + 14 + a] = Math.round(c[i * 3 + a] * 255);
    vb[o + 17] = Math.round(rm[i * 2] * 255); vb[o + 18] = Math.round(rm[i * 2 + 1] * 255);
  }
  // Weld vertices that encode identically: RoundedBoxGeometry is stored without an index.
  const seen = new Map(), remap = new Uint32Array(count), keep = [];
  for (let i = 0; i < count; i++) { const k = vb.toString('latin1', i * 20, i * 20 + 20); let j = seen.get(k); if (j === undefined) { j = keep.length; seen.set(k, j); keep.push(i); } remap[i] = j; }
  const welded = Buffer.alloc(keep.length * 20); keep.forEach((i, j) => vb.copy(welded, j * 20, i * 20, i * 20 + 20));
  const grid = s.kind == 0 && ['bg', 'cg.0', 'cg.1'].includes(n.name);   // deformed at runtime, keeps its row order
  const data = grid ? vb : welded, used = grid ? count : keep.length;
  const ib = Buffer.alloc(ix.length * 4); ix.forEach((v, i) => ib.writeUInt32LE(grid ? v : remap[v], i * 4));
  const entry = {map: s.map, bump: s.bump, bumpScale: s.bumpScale, bumpRatio: s.bumpRatio, double: s.double, kind: s.kind, tint: s.tint, shadow: s.shadow, min, max, offset, vertices: used, indices: ix.length};
  chunks.push(data, ib); offset += data.length + ib.length; tris += ix.length / 3; verts += used; return entry;
})})), textures: result.textures.map((t, i) => ({file: `replay-tex-${i}.${t.color && !t.alpha ? 'jpg' : 'png'}`, color: t.color}))};
result.textures.forEach((t, i) => fs.writeFileSync(`${out}/${manifest.textures[i].file}`, Buffer.from(manifest.textures[i].file.endsWith('jpg') ? t.jpg : t.png, 'base64')));
fs.writeFileSync(`${out}/replay-room.bin`, zlib.deflateRawSync(Buffer.concat(chunks), {level: 9}));
fs.writeFileSync(`${out}/replay-room.json`, JSON.stringify(manifest));
// The probe is written out by hand as `sh` in DayReplay.metal. It only changes with the prototype's lighting.
console.log('probe', JSON.stringify(result.probe));
console.log({...result.stats, nodes: manifest.nodes.length, surfaces: manifest.nodes.reduce((a, n) => a + n.surfaces.length, 0), tris, verts, raw: offset, textures: manifest.textures.length});
