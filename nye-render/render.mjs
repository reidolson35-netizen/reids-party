// Renders the scroll film for nye.html into ../nye-film/: one sharp picture per step, plus motion.bin, which says
// how everything moves from each picture to the next so the page can slide between them. Needs Google Chrome.
//   node render.mjs tall|wide [samples]          all frames (skips ones already there)
//   node render.mjs tall|wide [samples] 0,.4,.7  just these scroll positions, as stills in ./stills/
import { spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { readFile, writeFile, mkdir, access, mkdtemp } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { gzipSync } from 'node:zlib';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
const HERE = dirname(fileURLToPath(import.meta.url)), [shape = 'tall', spp = '40', only] = process.argv.slice(2);
const LOOKS = {
  tall: { w: 810, h: 1440, tall: .600, y: .012, end: .72, size: .0800, lines: [['New Year’s', .3700], ['Eve party', .4424]] },
  wide: { w: 1600, h: 900, tall: .735, y: -.010, end: .80, size: .1900, lines: [['New Year’s', .3450], ['Eve party', .5150]] }
};
// scroll positions of the frames: more where more happens
const line = (a, b, n) => Array.from({ length: n }, (_, i) => a + (b - a) * i / n);
export const STEPS = [...line(.03, .43, 112), ...line(.43, .65, 104), ...line(.65, .972, 168), .972];   // 385; nye.html has the same list
const TYPES = { html: 'text/html', json: 'application/json', glsl: 'text/plain' };
const srv = createServer(async (q, r) => { const f = q.url === '/' ? 'index.html' : q.url.slice(1); if (!/^[\w.-]+$/.test(f)) return r.writeHead(404).end();
  try { const b = await readFile(join(HERE, f)); r.writeHead(200, { 'Content-Type': TYPES[f.split('.').pop()] || 'text/plain' }).end(b); } catch { r.writeHead(404).end(); } }).listen(0, '127.0.0.1');
await new Promise((r) => srv.on('listening', r));
const port = 9400 + (shape === 'wide' ? 1 : 0), prof = await mkdtemp(join(tmpdir(), 'nye-render-'));
const ch = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--remote-debugging-port=' + port, '--user-data-dir=' + prof, '--no-first-run', '--use-angle=metal', `http://127.0.0.1:${srv.address().port}/`], { stdio: 'ignore' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms)); let ws;
for (let i = 0; i < 80 && !ws; i++) { try { const pg = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((x) => x.type === 'page'); if (pg) ws = new WebSocket(pg.webSocketDebuggerUrl); } catch {} await sleep(150); }
await new Promise((r) => { if (ws.readyState === 1) r(); else ws.onopen = r; }); let n = 0; const wait = new Map();
ws.onmessage = (m) => { const d = JSON.parse(m.data); if (d.id) { wait.get(d.id)(d.result ?? d.error); wait.delete(d.id); } else if (/exceptionThrown|consoleAPICalled/.test(d.method)) console.log(JSON.stringify(d.params).slice(0, 900)); };
const cdp = (method, params = {}) => new Promise((r) => { const id = ++n; wait.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
const js = async (e) => { const r = await cdp('Runtime.evaluate', { expression: e, returnByValue: true, awaitPromise: true }); if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails).slice(0, 600)); return r.result.value; };
await cdp('Runtime.enable'); for (let i = 0; i < 100 && !(await js('!!window.ready')); i++) await sleep(150);
await js(`begin(${JSON.stringify(LOOKS[shape])})`);
const out = only ? join(HERE, 'stills') : join(HERE, '..', 'nye-film', shape); await mkdir(out, { recursive: true });
const list = only ? only.split(',').map((p) => [+p, `${shape}-${String(Math.round(p * 1000)).padStart(4, '0')}.webp`]) : STEPS.map((p, i) => [p, String(i).padStart(3, '0') + '.webp']);
let bytes = 0; const t0 = Date.now();
for (const [p, name] of list) {
  const f = join(out, name); if (!only) { try { await access(f); continue; } catch {} }
  const b = Buffer.from(await js(`shoot(${p}, ${+spp}, ${only ? .95 : .74})`), 'base64'); bytes += b.length; await writeFile(f, b);
}
if (!only) { const b = Buffer.from(await js(`shoot(1, ${+spp}, .74, 0)`), 'base64'); await writeFile(join(out, 'end.webp'), b); }   // the last view without its headline
if (!only) {
  /* motion.bin: a grid of one cell per 6 pixels, x then y for each step, stored as the difference from what its
     neighbours predict (the PNG trick) and gzipped. nye.html undoes it. */
  const w = Math.round(LOOKS[shape].w / 6), h = Math.round(LOOKS[shape].h / 6), all = [];
  for (let i = 0; i + 1 < STEPS.length; i++) {
    const b = Buffer.from(await js(`motion(${STEPS[i]}, ${STEPS[i + 1]}, ${w}, ${h})`), 'base64'), d = Buffer.alloc(b.length);
    for (let j = 0; j < b.length; j++) { const x = j % w, y = Math.floor(j / w) % h, l = x ? b[j - 1] : y ? b[j - w] : 128, u = y ? b[j - w] : l, c = x && y ? b[j - w - 1] : u; d[j] = b[j] - Math.max(Math.min(l, u), Math.min(Math.max(l, u), l + u - c)); }
    all.push(d);
  }
  const z = gzipSync(Buffer.concat(all), { level: 9 }); await writeFile(join(out, 'motion.bin'), z); console.log(shape, 'motion', w + 'x' + h, (z.length / 1e6).toFixed(1) + ' MB');
}
if (!only) await writeFile(join(out, '..', 'steps.json'), JSON.stringify(STEPS.map((p) => +p.toFixed(4))));
console.log(shape, list.length, 'frames', (bytes / 1e6).toFixed(1) + ' MB', ((Date.now() - t0) / 1000).toFixed(0) + ' s');
await cdp('Browser.close').catch(() => {}); ch.kill(); srv.close(); process.exit(0);
