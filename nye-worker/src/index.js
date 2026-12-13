/* New Year's Eve RSVPs. One endpoint: POST {action, ...}.
 *   guest  nye {g}                     their invite
 *          nyeRsvp {g, reply, bring}   'yes' or 'no', and how many they bring
 *   host   nyeList, nyeAdd {people:[{name, plus}]}, nyePlus {id, plus}, nyeSent {id, sent}, nyeRemove {id}
 *          all need {pass}
 * Wrong links and wrong passcodes are counted per address per hour, then refused. */
const ORIGINS = ['https://reidsparty.com', 'https://www.reidsparty.com'];
const MAX_PLUS = 10, MAX_GUESTS = 1000, BAD_LINKS = 40, BAD_PASSES = 10;
const ABC = 'abcdefghjkmnpqrstuvwxyz23456789';   // no 0/o/1/l/i, so a link can be read out loud

const whole = (v) => Math.max(0, Math.min(MAX_PLUS, Math.floor(Number(v)) || 0));
const hash = async (s) => new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s)));
const hex = (b) => [...b].map((x) => x.toString(16).padStart(2, '0')).join('');

function makeId(name) {
  const slug = name.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().split(/\s+/)[0].replace(/[^a-z0-9]/g, '').slice(0, 24) || 'guest';
  let tail = '';
  while (tail.length < 5) { const [r] = crypto.getRandomValues(new Uint8Array(1)); if (r < 248) tail += ABC[r % ABC.length]; }
  return slug + '-' + tail;
}

/* how often this address got it wrong in the last hour; add = count one more */
async function wrong(env, kind, ip, limit, add) {
  const hour = Math.floor(Date.now() / 36e5), k = kind + hex((await hash(env.PASS + ip)).slice(0, 12)) + hour;
  if (!add) return ((await env.DB.prepare('SELECT n FROM tries WHERE k = ?').bind(k).first('n')) || 0) >= limit;
  await env.DB.batch([
    env.DB.prepare('INSERT INTO tries (k, n, hour) VALUES (?, 1, ?) ON CONFLICT (k) DO UPDATE SET n = n + 1').bind(k, hour),
    env.DB.prepare('DELETE FROM tries WHERE hour < ?').bind(hour - 1)
  ]);
}

const rows = async (env) => (await env.DB.prepare('SELECT id, name, plus, reply, bring, seen, sent FROM guests ORDER BY made, rowid').all()).results;

async function act(p, env, ip) {
  if (p.action === 'nye' || p.action === 'nyeRsvp') {
    if (await wrong(env, 'g', ip, BAD_LINKS)) return { ok: false, error: 'slow down' };
    const id = String(p.g || '').toLowerCase().slice(0, 60);
    const guest = id && await env.DB.prepare('SELECT id, name, plus, reply, bring, seen FROM guests WHERE id = ?').bind(id).first();
    if (!guest) { await wrong(env, 'g', ip, 0, true); return { ok: false, error: 'invalid link' }; }
    if (p.action === 'nyeRsvp') {
      if (p.reply !== 'yes' && p.reply !== 'no') return { ok: false, error: 'bad reply' };
      guest.reply = p.reply; guest.bring = p.reply === 'yes' ? Math.min(guest.plus, whole(p.bring)) : 0;
      await env.DB.prepare('UPDATE guests SET reply = ?, bring = ?, seen = 1, replied = ? WHERE id = ?').bind(guest.reply, guest.bring, Date.now(), id).run();
    } else if (!guest.seen) await env.DB.prepare('UPDATE guests SET seen = 1 WHERE id = ?').bind(id).run();
    return { ok: true, name: guest.name, plus: guest.plus, reply: guest.reply, bring: guest.bring, party: JSON.parse(env.PARTY) };
  }

  if (await wrong(env, 'p', ip, BAD_PASSES)) return { ok: false, error: 'slow down' };
  const [a, b] = await Promise.all([hash(String(p.pass || '')), hash(env.PASS)]);
  if (!env.PASS || !crypto.subtle.timingSafeEqual(a, b)) { if (p.pass) await wrong(env, 'p', ip, 0, true); return { ok: false, error: 'passcode' }; }

  if (p.action === 'nyeAdd') {
    const people = (Array.isArray(p.people) ? p.people : []).map((x) => ({ name: String(x?.name || '').trim().replace(/\s+/g, ' ').slice(0, 60), plus: whole(x?.plus) })).filter((x) => x.name).slice(0, 300);
    const have = await env.DB.prepare('SELECT COUNT(*) AS n FROM guests').first('n');
    if (have + people.length > MAX_GUESTS) return { ok: false, error: 'full' };
    const now = Date.now(), add = env.DB.prepare('INSERT INTO guests (id, name, plus, made) VALUES (?, ?, ?, ?)');
    if (people.length) await env.DB.batch(people.map((x) => add.bind(makeId(x.name), x.name, x.plus, now)));
  } else if (p.action === 'nyePlus') {
    const n = whole(p.plus);
    await env.DB.prepare('UPDATE guests SET plus = ?1, bring = MIN(bring, ?1) WHERE id = ?2').bind(n, String(p.id || '')).run();
  } else if (p.action === 'nyeSent') {
    await env.DB.prepare('UPDATE guests SET sent = ? WHERE id = ?').bind(p.sent ? 1 : 0, String(p.id || '')).run();
  } else if (p.action === 'nyeRemove') {
    await env.DB.prepare('DELETE FROM guests WHERE id = ?').bind(String(p.id || '')).run();
  } else if (p.action !== 'nyeList') return { ok: false, error: 'unknown action' };
  return { ok: true, rows: await rows(env) };
}

export default {
  async fetch(req, env) {
    const origin = req.headers.get('Origin'), head = { 'Content-Type': 'application/json', 'Cache-Control': 'no-store', 'Vary': 'Origin' };
    if (ORIGINS.includes(origin)) head['Access-Control-Allow-Origin'] = origin;
    const send = (o, status = 200) => new Response(JSON.stringify(o), { status, headers: head });
    if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: { ...head, 'Access-Control-Allow-Methods': 'POST', 'Access-Control-Allow-Headers': 'Content-Type' } });
    if (req.method !== 'POST') return send({ ok: false, error: 'not found' }, 404);
    try {
      const text = await req.text(); if (text.length > 1e5) return send({ ok: false, error: 'too big' }, 413);
      const p = JSON.parse(text); if (!p || typeof p !== 'object') return send({ ok: false, error: 'bad request' }, 400);
      return send(await act(p, env, req.headers.get('CF-Connecting-IP') || 'local'));
    } catch (e) {
      if (e instanceof SyntaxError) return send({ ok: false, error: 'bad request' }, 400);
      console.error(e.message); return send({ ok: false, error: 'server' }, 500);
    }
  }
};
