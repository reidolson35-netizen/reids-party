// See the New Year's Eve pages on this Mac before they go live. Two terminals, both in nye-worker/:
//   npx wrangler dev --port 2028      the real backend code, with a throwaway local database
//   node preview.mjs                  the pages: http://localhost:2027/nye-list
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..'), BACK = 'http://127.0.0.1:2028';
const PAGES = { '/nye': 'nye.html', '/nye-list': 'nye-list.html' };
createServer(async (req, res) => {
  const path = new URL(req.url, 'http://x').pathname.replace(/\/$/, '') || '/';
  try {
    if (req.method === 'POST' && path === '/exec') {
      const parts = []; for await (const c of req) parts.push(c);
      const r = await fetch(BACK, { method: 'POST', body: Buffer.concat(parts) });
      res.writeHead(r.status, { 'Content-Type': 'application/json' }); return res.end(await r.text());
    }
    if (path === '/') { res.writeHead(302, { Location: '/nye-list' }); return res.end(); }
    const shot = path.match(/^\/nye-film\/((?:tall|wide)\/(?:(?:\d{3}|end)\.webp|motion\.bin)|card\.jpg)$/);
    const file = shot ? join(ROOT, 'nye-film', shot[1]) : PAGES[path] && join(ROOT, PAGES[path]);
    const body = file && await readFile(file).catch(() => null);
    if (!body) { res.writeHead(404); return res.end('Not found'); }
    res.writeHead(200, { 'Content-Type': shot ? ({ jpg: 'image/jpeg', bin: 'application/octet-stream' }[file.slice(-3)] || 'image/webp') : 'text/html; charset=utf-8', 'Cache-Control': 'no-store' }); res.end(body);
  } catch (e) { res.writeHead(502); res.end(String(e.message)); }
}).listen(2027, '127.0.0.1', () => console.log('http://localhost:2027/nye-list'));
