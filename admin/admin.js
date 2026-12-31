// The staff's panel. It only shows and asks: every permission is checked by the server's tiles_admin_ functions.
if (top !== self) document.documentElement.remove();
const [cfg, data] = await Promise.all(['config.json', 'data.json'].map(f => fetch(f).then(r => r.json())));
const $ = s => document.querySelector(s), app = $('#app'), KEY = 'whsto-tiles-staff';
const ROLES = { viewer: 'مشاهد', moderator: 'مشرف', owner: 'مالك' }, LEVEL = { viewer: 1, moderator: 2, owner: 3 }, DIFF = { beginner: 'مبتدئ', medium: 'متوسط', advanced: 'متقدم', expert: 'احترافي' };
const ACTS = { ban: 'حظر من الترتيب', unban: 'إلغاء الحظر', reset_name: 'حذف الاسم', allow_name: 'السماح باسم جديد', clear_scores: 'حذف كل النتائج', close_reports: 'إغلاق البلاغات', delete: 'حذف الحساب', drop_score: 'حذف نتيجة', staff: 'تغيير صلاحية' };
const WHY = { offline: 'لا يوجد اتصال. تحقق من الإنترنت ثم أعد المحاولة.', invalid_credentials: 'البريد أو كلمة المرور غير صحيحة.', email_not_confirmed: 'هذا البريد غير مؤكد.', over_request_rate_limit: 'محاولات كثيرة. انتظر قليلاً ثم أعد المحاولة.', weak_password: 'اختر كلمة مرور أقوى.', same_password: 'هذه كلمة مرورك الحالية. اختر غيرها.', '42501': 'لا تملك صلاحية لهذه العملية.',
  gone: 'لم يعد هذا موجوداً. حدّث الصفحة.', staff: 'هذا الحساب من فريق الإدارة. أزل صلاحيته أولاً.', no_user: 'لا يوجد حساب مؤكد بهذا البريد. أنشئه أولاً في Supabase.', last_owner: 'يجب أن يبقى مالك واحد على الأقل.' };
let s = JSON.parse(localStorage.getItem(KEY) || 'null'), me = null, turn = 0, renewing = null;

/* small helpers: text only ever becomes text, never markup */
const h = (tag, props = {}, ...kids) => { const e = document.createElementNS(['svg', 'rect'].includes(tag) ? 'http://www.w3.org/2000/svg' : 'http://www.w3.org/1999/xhtml', tag); for (const [k, v] of Object.entries(props)) { if (k.startsWith('on')) e.addEventListener(k.slice(2), v); else if (v === true) e.setAttribute(k, ''); else if (v !== false && v != null) e.setAttribute(k, v); } e.append(...kids.flat().filter(x => x != null && x !== false)); return e; };
const num = n => h('span', { class: 'num' }, Number(n).toLocaleString('en-US'));
const date = t => t ? new Date(t).toLocaleString('ar-u-nu-latn', { dateStyle: 'medium', timeStyle: 'short' }).replace(/\u200f/g, '') : 'لا يوجد';
// signs that keep Latin codes, names and addresses in order inside Arabic text
const iso = t => `\u2068${t}\u2069`, tag = c => `\u2066#${c}\u2069`, called = p => p.name ? iso(p.name) : tag(p.code);
const why = c => WHY[c] || 'تعذر ذلك الآن. أعد المحاولة بعد قليل.', song = id => data.songs[id] || id, land = c => data.countries[c] || '', can = r => LEVEL[me.role] >= LEVEL[r];
const boardName = b => { const p = b.split(':'); if (p[0] === 'song') return `${song(p[1])}، ${DIFF[p[2]] || p[2]}`; const n = +p[1], day = new Date(p[0] === 'daily' ? n * 864e5 : (n * 7 - 3) * 864e5).toLocaleDateString('ar-u-nu-latn', { day: 'numeric', month: 'long', timeZone: 'UTC' }); return `${p[0] === 'daily' ? 'تحدي يوم' : 'تحدي أسبوع'} ${day}: ${song(p[2])}، ${DIFF[p[3]] || p[3]}`; };
const toast = t => { const e = $('#toast'); e.textContent = t; e.className = 'on'; clearTimeout(toast.t); toast.t = setTimeout(() => e.className = '', 3500); };
class Problem extends Error { constructor(code) { super(why(code)); this.code = code; } }

/* server */
async function send(path, body, token, method = 'POST') {
  let r; try { r = await fetch(cfg.url + path, { method, headers: { apikey: cfg.key, 'content-type': 'application/json', ...(token && { authorization: `Bearer ${token}` }) }, body: JSON.stringify(body), signal: AbortSignal.timeout(20000) }); } catch { throw new Problem('offline'); }
  const text = await r.text(); let d = null; try { d = text ? JSON.parse(text) : null; } catch {}
  if (!r.ok) { const p = new Problem(d?.error_code || d?.code || 'server'); p.status = r.status; throw p; } return d;
}
const keep = d => { s = { access: d.access_token, refresh: d.refresh_token, until: Date.now() + d.expires_in * 1000, email: d.user.email }; localStorage.setItem(KEY, JSON.stringify(s)); };
const leave = () => { s = me = null; localStorage.removeItem(KEY); door(); };
async function renew() {
  // another tab may have renewed it already
  const other = JSON.parse(localStorage.getItem(KEY) || 'null'); if (other && other.refresh !== s.refresh && other.until - Date.now() > 60000) { s = other; return; }
  try { keep(await send('/auth/v1/token?grant_type=refresh_token', { refresh_token: s.refresh })); } catch (e) { if (e.status >= 400 && e.status < 500 && e.status !== 429) leave(); throw e; }
}
async function token(force) { if (force || s.until - Date.now() < 60000) await (renewing ??= renew().finally(() => renewing = null)); return s.access; }
async function call(fn, args = {}) {
  const go = async f => send(`/rest/v1/rpc/tiles_admin_${fn}`, args, await token(f));
  try { return await go(false); } catch (e) { if (e.status === 401 && s) return go(true); throw e; }
}
async function change(fn, args, done) { const r = await call(fn, args); if (!r.ok) throw new Problem(r.why); toast(done); }

/* a question before every change; `reason` asks for a note for the log */
function ask({ title, text, yes, bad, reason, run }) {
  const d = $('#ask'), note = reason && h('input', { maxlength: 200, placeholder: 'مثال: نتيجة مستحيلة' }), err = h('p', { class: 'error', role: 'alert' }), ok = h('button', { class: `btn ${bad ? 'bad' : 'main'}` }, yes);
  const f = h('form', { onsubmit: async e => { e.preventDefault(); ok.disabled = true; err.textContent = ''; try { await run(note ? note.value : ''); d.close(); draw(); } catch (x) { if (!s) return d.close(); err.textContent = x.message; ok.disabled = false; } } },
    h('div', {}, h('h2', {}, title), h('p', { class: 'mute' }, text)), note && h('label', {}, 'السبب (يُحفظ في السجل)', note), err, h('div', { class: 'acts' }, ok, h('button', { type: 'button', class: 'btn', onclick: () => d.close() }, 'إلغاء')));
  d.replaceChildren(f); d.showModal();
}
const TEXT = { ban: 'يختفي من كل قوائم الترتيب ويستطيع متابعة اللعب. يمكن إلغاء ذلك لاحقاً، وتُغلق بلاغاته.', unban: 'تعود نتائجه إلى الترتيب.', reset_name: 'يظهر للاعبين برمزه بدل الاسم، ولا يستطيع كتابة اسم جديد حتى تسمح له.', allow_name: 'يستطيع اللاعب كتابة اسم من جديد.', clear_scores: 'تُحذف كل نتائجه من الترتيب نهائياً. يبقى تقدمه في اللعبة.', close_reports: 'تُغلق البلاغات دون إجراء على اللاعب.', delete: 'يُحذف الحساب ونتائجه وأصدقاؤه وحفظه السحابي نهائياً. لا يمكن التراجع.' };
const act = (p, a) => h('button', { class: `btn slim ${['ban', 'clear_scores', 'delete'].includes(a) ? 'bad' : ''}`, onclick: () => ask({ title: `${ACTS[a]}: ${called(p)}`, text: TEXT[a], yes: ACTS[a], bad: ['ban', 'clear_scores', 'delete'].includes(a), reason: true, run: async r => { await change('act', { p_id: p.id, p_action: a, p_reason: r }, 'تم، وسُجلت العملية.'); if (a === 'delete') location.hash = '#/players'; } }) }, ACTS[a]);

/* pieces */
const name = p => h('strong', {}, called(p), p.banned && h('span', { class: 'tag bad' }, 'محظور'), p.reports > 0 && h('span', { class: 'tag warn' }, `بلاغات: ${p.reports}`));
const playerRow = (p, end, rank) => h('li', {}, h('a', { href: `#/player/${p.id}` }, rank && h('span', { class: 'rank num' }, rank), h('span', { class: 'who' }, name(p), h('span', { class: 'mute small' }, [land(p.country), !rank && `انضم ${date(p.created_at)}`].filter(Boolean).join('، '))), h('span', { class: 'end' }, end)));
const empty = t => h('p', { class: 'empty' }, t);
const facts = list => h('dl', { class: 'facts' }, list.map(([k, v, word]) => h('div', {}, h('dt', {}, k), h('dd', { class: word ? 'word' : '' }, typeof v === 'number' ? num(v) : v))));
const bars = (rows, label, none) => rows.length ? h('ul', { class: 'bars' }, rows.map(r => h('li', {}, h('span', {}, label(r)), num(r.n), h('progress', { max: rows[0].n, value: r.n, 'aria-hidden': 'true' })))) : empty(none);
const logRow = l => { const d = l.detail; return h('li', { class: 'line' }, h('span', { class: 'who' }, h('strong', {}, ACTS[l.action] || l.action, l.action === 'staff' ? `: ${iso(d.email)}، ${ROLES[d.to] || 'بلا صلاحية'}` : ''), l.target && h('a', { class: 'small', href: `#/player/${l.target}` }, `اللاعب ${l.target_name ? iso(l.target_name) : tag(d.code || '')}`), h('span', { class: 'mute small' }, h('br'), [d.name && `الاسم المحذوف: ${iso(d.name)}`, d.board && `${boardName(d.board)}: ${Number(d.score).toLocaleString('en-US')}`, d.reason && `السبب: ${d.reason}`].filter(Boolean).join('، '), (d.name || d.board || d.reason) && h('br'), `${iso(l.actor_email)}، ${date(l.at)}`))); };
const tabs = (list, on, pick) => h('div', { class: 'tabs' }, list.map(([k, t]) => h('button', { 'aria-pressed': String(k === on), onclick: () => pick(k) }, t)));

/* pages: each returns [title, ...content] */
const pages = {
  async ''() {
    const o = await call('overview'), top = Math.max(1, ...o.days.map(d => d.n));
    return ['الملخص', facts([['اللاعبون', o.players], ['جدد اليوم', o.new_today], ['نشطون خلال 24 ساعة', o.active_day], ['نشطون خلال 7 أيام', o.active_week], ['أرقام قياسية اليوم', o.scores_today], ['محظورون', o.banned]]),
      h('h2', {}, 'اللاعبون الجدد في آخر 14 يوماً'), h('ol', { class: 'days' }, o.days.map(d => { const y = Math.round(d.n / top * 130); return h('li', { title: d.day }, h('span', { class: 'num' }, d.n || ''), h('svg', { viewBox: '0 0 20 130', preserveAspectRatio: 'none', 'aria-hidden': 'true' }, h('rect', { x: 0, width: 20, y: 130 - Math.max(y, 2), height: Math.max(y, 2) })), h('span', {}, +d.day.slice(8))); })),
      h('div', { class: 'pair' }, h('section', {}, h('h2', {}, 'الأغاني الأكثر لاعبين'), bars(o.songs, r => song(r.song), 'لا نتائج بعد.')), h('section', {}, h('h2', {}, 'البلدان'), bars(o.countries, r => land(r.country) || r.country, 'لم يختر أي لاعب بلده بعد.')))];
  },
  async reports() {
    const list = await call('reports');
    return ['البلاغات', list.length ? h('ul', { class: 'rows' }, list.map(p => h('li', { class: 'report' }, h('a', { href: `#/player/${p.id}` }, h('strong', {}, called(p)), p.banned && h('span', { class: 'tag bad' }, 'محظور')), h('p', { class: 'mute small' }, [p.name_reports && `اسم غير لائق: ${p.name_reports}`, p.cheat_reports && `غش: ${p.cheat_reports}`, `آخر بلاغ ${date(p.last_at)}`].filter(Boolean).join('، ')),
      can('moderator') && h('div', { class: 'acts' }, p.name && act(p, 'reset_name'), !p.banned && act(p, 'ban'), act(p, 'close_reports'))))) : empty('لا توجد بلاغات مفتوحة.')];
  },
  async players(q = '', sort = 'new', page = '0') {
    q = decodeURIComponent(q); const r = await call('players', { p_query: q, p_sort: sort, p_page: +page }), go = (a, b, c) => location.hash = `#/players/${encodeURIComponent(a)}/${b}/${c}`, box = h('input', { type: 'search', value: q, placeholder: 'اسم اللاعب أو رمز الصداقة', 'aria-label': 'بحث عن لاعب' });
    return ['اللاعبون', h('form', { class: 'find', onsubmit: e => { e.preventDefault(); go(box.value.trim(), sort, 0); } }, box, h('button', { class: 'btn' }, 'بحث')), tabs([['new', 'الأحدث'], ['points', 'الأعلى نقاطاً'], ['banned', 'المحظورون']], sort, k => go(q, k, 0)),
      r.rows.length ? h('ul', { class: 'rows' }, r.rows.map(p => playerRow(p, num(p.points)))) : empty(q ? 'لا يوجد لاعب بهذا الاسم أو الرمز.' : 'لا يوجد لاعبون هنا بعد.'),
      h('div', { class: 'acts' }, +page > 0 && h('button', { class: 'btn', onclick: () => go(q, sort, +page - 1) }, 'السابق'), r.more && h('button', { class: 'btn', onclick: () => go(q, sort, +page + 1) }, 'التالي'))];
  },
  async player(id) {
    const p = await call('player', { p_id: id }); if (!p) return ['لاعب', empty('هذا الحساب غير موجود أو حُذف.')];
    return [called(p), facts([['النقاط', p.points], ['الأصدقاء', p.friends], ['الترتيب', p.banned ? 'محظور' : 'ظاهر', 1], ['البلد', land(p.country) || 'غير محدد', 1], ['نوع الحساب', p.guest ? 'ضيف' : 'ببريد', 1], ['رمز الصداقة', h('span', { class: 'num' }, p.code), 1], ['انضم', date(p.created_at), 1], ['آخر حفظ', date(p.seen_at), 1]]),
      can('moderator') && [h('h2', {}, 'الإجراءات'), h('div', { class: 'acts' }, act(p, p.banned ? 'unban' : 'ban'), p.name_locked ? act(p, 'allow_name') : p.name && act(p, 'reset_name'), p.scores.length > 0 && act(p, 'clear_scores'), p.reports > 0 && act(p, 'close_reports'), can('owner') && act(p, 'delete'))],
      h('h2', {}, 'النتائج'), p.scores.length ? h('ul', { class: 'rows' }, p.scores.map(x => h('li', { class: 'line' }, h('span', { class: 'who' }, h('strong', {}, boardName(x.board)), h('span', { class: 'mute small' }, `الدقة ${(x.accuracy * 100).toFixed(1)}%، كومبو ${x.combo}، ${date(x.at)}`)), num(x.score), can('moderator') && h('button', { class: 'btn slim', onclick: () => ask({ title: 'حذف هذه النتيجة؟', text: `${boardName(x.board)}: ${x.score.toLocaleString('en-US')}. لا يمكن التراجع.`, yes: 'حذف النتيجة', bad: true, reason: true, run: r => change('drop_score', { p_id: p.id, p_board: x.board, p_reason: r }, 'حُذفت النتيجة، وسُجلت العملية.') }) }, 'حذف')))) : empty('لا توجد نتائج.'),
      p.against.length > 0 && [h('h2', {}, 'البلاغات عنه'), h('ul', { class: 'rows' }, p.against.map(r => h('li', { class: 'line' }, h('span', { class: 'who' }, r.reason === 'name' ? 'اسم غير لائق' : 'غش', r.open && h('span', { class: 'tag warn' }, 'مفتوح')), h('span', { class: 'mute small' }, date(r.at)))))],
      p.log.length > 0 && [h('h2', {}, 'ما فعله الفريق'), h('ul', { class: 'rows' }, p.log.map(l => logRow({ ...l, target: null })))]];
  },
  async boards(b = 'total') {
    b = decodeURIComponent(b); const [rows, recent] = await Promise.all([call('board', { p_board: b }), call('boards')]), go = v => location.hash = `#/boards/${encodeURIComponent(v)}`, parts = b.split(':'), one = parts[0] === 'song', opt = (v, t, on) => h('option', { value: v, selected: v === on }, t);
    const s1 = h('select', { onchange: () => go(`song:${s1.value}:${s2.value}`) }, Object.entries(data.songs).map(([k, t]) => opt(k, t, parts[1]))), s2 = h('select', { onchange: () => go(`song:${s1.value}:${s2.value}`) }, Object.entries(DIFF).map(([k, t]) => opt(k, t, one ? parts[2] : 'medium'))), s3 = h('select', { 'aria-label': 'التحدي', onchange: () => go(s3.value) }, recent.map(r => opt(r.board, boardName(r.board), b)));
    const kind = b === 'total' ? 'total' : one ? 'song' : 'daily';
    return ['الترتيب', tabs([['total', 'العام'], ['song', 'أغنية'], ['daily', 'التحديات']], kind, k => go(k === 'total' ? k : k === 'song' ? `song:${Object.keys(data.songs)[0]}:medium` : recent[0]?.board || 'daily:')), one ? h('div', { class: 'two' }, h('label', {}, 'الأغنية', s1), h('label', {}, 'الصعوبة', s2)) : kind === 'daily' && recent.length > 0 && s3,
      rows.length ? h('ul', { class: 'rows' }, rows.map((p, i) => playerRow(p, num(p.score), i + 1))) : empty(kind === 'daily' && !recent.length ? 'لم يلعب أحد تحدياً بعد.' : 'لا نتائج هنا بعد.')];
  },
  async log(before) {
    const list = await call('log', before ? { p_before: +before } : {});
    return ['سجل العمليات', list.length ? h('ul', { class: 'rows' }, list.map(logRow)) : empty('لا عمليات بعد.'), list.length === 50 && h('a', { class: 'btn', href: `#/log/${list.at(-1).id}` }, 'عمليات أقدم')];
  },
  async team() {
    const word = h('input', { type: 'password', autocomplete: 'new-password', minlength: 10, required: true }), say = h('p', { class: 'error', role: 'alert' });
    const mine = [h('h2', {}, 'حسابي'), h('p', { class: 'mute' }, h('span', { class: 'num' }, s.email), `، ${ROLES[me.role]}`), h('br'), h('form', { onsubmit: async e => { e.preventDefault(); say.textContent = ''; try { await send('/auth/v1/user', { password: word.value }, await token(), 'PUT'); word.value = ''; toast('تغيرت كلمة المرور.'); } catch (x) { say.textContent = x.message; } } }, h('label', {}, 'كلمة مرور جديدة (10 أحرف على الأقل)', word), say, h('div', { class: 'acts' }, h('button', { class: 'btn' }, 'تغيير كلمة المرور'), h('button', { type: 'button', class: 'btn', onclick: async () => { const t = s.access; leave(); send('/auth/v1/logout?scope=local', {}, t).catch(() => {}); } }, 'تسجيل الخروج')))];
    if (!can('owner')) return ['الفريق', mine];
    const list = await call('staff'), mail = h('input', { type: 'email', required: true, dir: 'ltr', autocomplete: 'off' }), role = h('select', {}, Object.entries(ROLES).map(([k, t]) => h('option', { value: k }, t)));
    const set = (email, r) => ask({ title: r ? `${ROLES[r]}: ${iso(email)}` : `إزالة ${iso(email)}`, text: { viewer: 'يرى كل الصفحات ولا يغير شيئاً.', moderator: 'يحظر اللاعبين ويحذف الأسماء والنتائج.', owner: 'يملك كل الصلاحيات، ومنها إدارة الفريق وحذف الحسابات.' }[r] || 'يفقد الدخول إلى اللوحة فوراً.', yes: r ? 'منح الصلاحية' : 'إزالة', bad: !r, run: () => change('set_staff', { p_email: email, p_role: r }, 'تم، وسُجلت العملية.') });
    return ['الفريق', h('ul', { class: 'rows' }, list.map(x => h('li', { class: 'line' }, h('span', { class: 'who' }, h('strong', {}, h('span', { class: 'num' }, x.email), h('span', { class: 'tag' }, ROLES[x.role])), h('span', { class: 'mute small' }, `آخر دخول ${date(x.last_at)}`)), !x.me && h('button', { class: 'btn slim', onclick: () => set(x.email, null) }, 'إزالة')))),
      h('h2', {}, 'إضافة عضو أو تغيير صلاحيته'), h('form', { onsubmit: e => { e.preventDefault(); set(mail.value.trim(), role.value); } }, h('p', { class: 'mute small' }, 'أنشئ حسابه أولاً في Supabase: Authentication ثم Users ثم Add user، مع تفعيل Auto Confirm User.'), h('div', { class: 'two' }, h('label', {}, 'البريد', mail), h('label', {}, 'الصلاحية', role)), h('div', { class: 'acts' }, h('button', { class: 'btn main' }, 'متابعة'))), mine];
  },
};

function door(message = '') {
  turn++; document.body.className = ''; const mail = h('input', { type: 'email', required: true, dir: 'ltr', autocomplete: 'username' }), word = h('input', { type: 'password', required: true, dir: 'ltr', autocomplete: 'current-password' }), err = h('p', { class: 'error', role: 'alert' }, message), ok = h('button', { class: 'btn main' }, 'تسجيل الدخول');
  app.replaceChildren(h('div', { class: 'door' }, h('img', { src: 'icon.png', alt: '' }), h('h1', {}, 'إدارة WHSTO TILES'), h('p', { class: 'mute' }, 'الدخول لفريق WHSTO فقط.'), h('form', { onsubmit: async e => { e.preventDefault(); ok.disabled = true; err.textContent = ''; try { keep(await send('/auth/v1/token?grant_type=password', { email: mail.value.trim(), password: word.value })); await start(); } catch (x) { err.textContent = x.message; } ok.disabled = false; } }, h('label', {}, 'البريد الإلكتروني', mail), h('label', {}, 'كلمة المرور', word), err, ok)));
}
async function draw() {
  if (!me) return; const t = ++turn, [, page = '', ...args] = location.hash.split('/'), known = Object.hasOwn(pages, page) ? page : '', on = known === 'player' ? 'players' : known;
  const main = h('main', { 'aria-busy': 'true' }), nav = h('nav', { 'aria-label': 'الأقسام' }, [['', 'الملخص'], ['reports', 'البلاغات'], ['players', 'اللاعبون'], ['boards', 'الترتيب'], ['log', 'السجل'], ['team', 'الفريق']].map(([k, x]) => h('a', { href: `#/${k}`, 'aria-current': k === on && 'page' }, x, k === 'reports' && me.reports > 0 && h('b', {}, me.reports))));
  document.body.className = 'in'; const old = app.querySelector('main'); if (old && draw.at === location.hash) old.setAttribute('aria-busy', 'true'); else { main.append(empty('جارٍ التحميل…')); app.replaceChildren(nav, main); scrollTo(0, 0); }
  draw.at = location.hash;
  try { const [out, now] = await Promise.all([pages[known](...args), call('me')]); if (t !== turn) return; if (!now.role) { leave(); return; } if (now.reports !== me.reports || now.role !== me.role) { me = now; return draw(); } const [title, ...body] = out; document.title = `${title} | إدارة WHSTO TILES`; app.replaceChildren(nav, h('main', {}, h('header', {}, h('h1', {}, title)), body.flat(9).filter(Boolean))); }
  catch (e) { if (t !== turn || !s) return; app.replaceChildren(nav, h('main', {}, h('div', { class: 'empty' }, h('p', { class: 'error', role: 'alert' }, e instanceof Problem ? e.message : why('')), h('br'), h('button', { class: 'btn', onclick: draw }, 'أعد المحاولة')))); if (!(e instanceof Problem)) throw e; }
}
async function start() { const r = await call('me'); if (!r.role) { const t = s.access; s = null; localStorage.removeItem(KEY); send('/auth/v1/logout?scope=local', {}, t).catch(() => {}); door('هذا الحساب ليس من فريق الإدارة.'); return; } me = r; await draw(); }
addEventListener('hashchange', draw);
if (s) start().catch(e => { if (s) door(e.message); }); else door();
