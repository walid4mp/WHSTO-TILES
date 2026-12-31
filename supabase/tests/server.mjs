// Test only: the address a Supabase project has, in front of local services.
// /auth/v1 goes to the real auth server. /rest/v1 goes to PostgREST when POSTGREST_URL is set, and otherwise
// to a small stand-in that checks the token and calls the function as the role "authenticated".
import http from 'node:http'; import net from 'node:net'; import crypto from 'node:crypto'; import { execFile } from 'node:child_process'; import { readFileSync } from 'node:fs';
const { PORT, SMTP_PORT, AUTH_URL, POSTGREST_URL, JWT_SECRET, PGURL } = process.env; let mail = '';
const sql = q => new Promise((ok, no) => execFile('psql', [PGURL, '-qAt', '-v', 'ON_ERROR_STOP=1', '-v', 'VERBOSITY=sqlstate', '-c', q], (e, out, err) => e ? no(new Error(err.trim())) : ok(out.trim())));
const lit = v => v === null ? 'null' : typeof v === 'number' ? String(v) : "'" + (Array.isArray(v) && v.length ? `{${v.join(',')}}` : typeof v === 'object' ? JSON.stringify(v) : String(v)).replaceAll("'", "''") + "'";
function claims(req) {
  const [h, p, s] = (req.headers.authorization || '').replace('Bearer ', '').split('.');
  if (!s || crypto.createHmac('sha256', JWT_SECRET).update(`${h}.${p}`).digest('base64url') !== s) return null;
  const c = JSON.parse(Buffer.from(p, 'base64url')); return c.exp > Date.now() / 1000 ? c : null;
}
http.createServer(async (req, res) => {
  const chunks = []; for await (const c of req) chunks.push(c); const body = Buffer.concat(chunks); const u = new URL(req.url, 'http://x');
  const say = (code, data) => { res.writeHead(code, { 'content-type': 'application/json' }); res.end(data === undefined ? '' : JSON.stringify(data)); };
  const pass = async (base, path) => {
    const h = { 'content-type': 'application/json' }; if (req.headers.authorization) h.authorization = req.headers.authorization;
    const r = await fetch(base + path + u.search, { method: req.method, headers: h, body: ['GET', 'HEAD'].includes(req.method) ? undefined : body });
    res.writeHead(r.status, { 'content-type': 'application/json' }); res.end(Buffer.from(await r.arrayBuffer()));
  };
  try {
    if (u.pathname === '/test/wait') { await sql(`update public.tiles_runs set started_at = started_at - make_interval(secs => ${+u.searchParams.get('secs')})`); return say(200, true); }
    const page = u.pathname.match(/^\/test\/(recovery|confirmation)\.html$/)?.[1]; if (page) { res.writeHead(200, { 'content-type': 'text/html' }); return res.end(readFileSync(new URL(`../templates/${page}.html`, import.meta.url))); }
    const file = u.pathname.match(/^\/admin\/([a-z]+\.(html|css|js|json|png|woff2))?$/); // the staff's panel, pointed at this server
    if (file?.[1] === 'config.json') return say(200, { url: `http://127.0.0.1:${PORT}`, key: 'test' });
    if (file) { res.writeHead(200, { 'content-type': { css: 'text/css', js: 'text/javascript', json: 'application/json', png: 'image/png', woff2: 'font/woff2' }[file[2]] || 'text/html' }); return res.end(readFileSync(new URL(`../../admin/${file[1] || 'index.html'}`, import.meta.url))); }
    if (u.pathname === '/test/mail') return say(200, mail);
    if (u.pathname.startsWith('/auth/v1')) return await pass(AUTH_URL, u.pathname.slice(8));
    if (!u.pathname.startsWith('/rest/v1/')) return say(404, {});
    if (POSTGREST_URL) return await pass(POSTGREST_URL, u.pathname.slice(8));
    const fn = u.pathname.match(/^\/rest\/v1\/rpc\/(tiles_[a-z_]+)$/)?.[1]; const c = claims(req);
    if (!fn) return say(404, { code: 'PGRST202' }); if (!c) return say(401, { code: 'PGRST301' });
    const args = Object.entries(JSON.parse(body.length ? body : '{}')).map(([k, v]) => { if (!/^p_[a-z]+$/.test(k)) throw new Error('bad name'); return `${k} => ${lit(v)}`; });
    const out = await sql(`set role authenticated; do $$ begin perform set_config('request.jwt.claim.sub', '${c.sub}', false); end $$; select to_jsonb(public.${fn}(${args.join(', ')}))`);
    return out === '' ? say(204) : say(200, JSON.parse(out));
  } catch (e) { say(400, { code: String(e.message).slice(-5), message: e.message }); }
}).listen(+PORT, '127.0.0.1');
net.createServer(s => { let data = false, buf = ''; s.on('error', () => {}); s.write('220 test\r\n'); s.on('data', d => { buf += d; for (;;) {
  if (data) { const i = buf.indexOf('\r\n.\r\n'); if (i < 0) return; mail = buf.slice(0, i); buf = buf.slice(i + 5); data = false; s.write('250 ok\r\n'); continue; }
  const i = buf.indexOf('\r\n'); if (i < 0) return; const l = buf.slice(0, i).toUpperCase(); buf = buf.slice(i + 2);
  if (l === 'DATA') { data = true; s.write('354 go\r\n'); } else if (l === 'QUIT') { s.end('221 bye\r\n'); return; } else s.write('250 ok\r\n'); } }); }).listen(+SMTP_PORT, '127.0.0.1');
