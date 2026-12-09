// Task505 · IndieFeedback 匿名遥测平台 v3 —— 模块化多项目版（Cloudflare Worker，单文件模块 Worker）。
//
// 设计目标（用户钦定）：「模块化设计，也要更多功能，方便我后面接入其他项目」。
//   M0 core      —— 工具与限额
//   M1 schema    —— 自举 + v2→v3 幂等迁移（projects / ingest_tokens 注册表 + events 加列回填）
//   M2 auth      —— 管理台三通道鉴权（?key= / Bearer / 登录 Cookie 会话）
//   M3 ingest    —— 令牌→项目解析（legacy env 令牌 = prisma2；ingest_tokens 表 = 新项目）
//   M4 queries   —— 服务端聚合（KPI/时间线/新设备/项目榜/设备榜/分页事件流/崩溃清单）
//   M5 pages     —— 分析台六视图（总览/事件流/崩溃/设备/项目/接入文档），深色玻璃拟态零 CDN
//   M6 client    —— 内联图表（时间线/新设备/四分布/设置画像，ES5 引号风格零反引号冲突）
//   M7 api       —— /api/v1/* 版本化 JSON API（未来项目/工具消费面）
//   M8 manage    —— 项目/令牌/清理 POST 管理面（创建项目、签发/吊销令牌、selftest/项目/限期清除）
//   M9 export    —— CSV / JSON 导出（带筛选）
//   M10 router   —— 路由分发
//
// 部署绑定（密钥只在 Cloudflare 侧，绝不入仓库）：
//   DB           -> D1 数据库 indie-feedback-db
//   INGEST_TOKEN -> legacy 客户端上报令牌（随 IPA 分发；映射项目 prisma2；字面量不入本文件）
//   ADMIN_KEY    -> 管理台密码（登录页 / ?key= / Bearer 三通道；字面量不入本文件）
//
// 多项目模型：
//   projects(slug PK, name, note, enabled, created_at)          —— 项目注册表（prisma2 种子行幂等）
//   ingest_tokens(token PK, project, label, enabled, created_at) —— 每项目多令牌，可吊销
//   events(+ project TEXT / app TEXT / build_tag TEXT)           —— v2 遗留行回填 project='prisma2'
//   上报归属 = 令牌解析出的 project，客户端 payload 不可越权指定项目。
//
// 路由总表：
//   POST /ingest                       上报（X-IndieFeedback-Token 或 Bearer；{ok,project}）
//   GET  /health                       健康检查（schema:3 + 自举）
//   GET  /admin                        分析台（未登录 = 登录页；?tab=overview|events|crashes|devices|projects|docs）
//   GET  /admin/logout                 退出登录（清 Cookie）
//   POST /admin/login                  登录（password 表单 → HttpOnly 会话 Cookie 7 天）
//   POST /admin/project/create         创建项目（slug/name/note）
//   POST /admin/project/token/new      签发项目令牌（project/label；仅创建响应展示一次）
//   POST /admin/project/token/revoke   吊销令牌（token + confirm=项目 slug）
//   POST /admin/project/delete         删除项目及其事件/令牌（slug + confirm=slug）
//   POST /admin/purge                  清理（scope=selftest|project|older）
//   GET  /admin?format=csv|json        全量导出（v2 兼容）
//   GET  /api/v1/summary|events|devices|projects   版本化 JSON API（鉴权同管理台）
//
// 客户端契约（Natives/AmeTelemetry.m 不变，v3 全兼容）：
//   公共 = type/app/appVersion/appBuild/buildTag/ts/anonId；session 另带
//   environment{device,os,ramMB}/language{app,system[]}/settings{白名单档位}；
//   crash 另带 kind/signal/isOOM/blamedRenderer/problematicFrame(/file/header/reason)
//   （顶层或 crash 对象均可，服务端合并收敛进 crash 列 JSON）。v3 新收编 v2 丢弃的
//   app/buildTag 字段入列（app/build_tag），供多项目内子应用/构建谱系分析。
//
// 匿名红线：无账号/无路径/无用户名/无个人数据；服务端逐字段截断入库。

// ══════════════════════════ M0 · core ══════════════════════════

const CORS = { 'access-control-allow-origin': '*' };

function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', ...CORS },
  });
}

function str(v, max) {
  if (v === null || v === undefined) return null;
  const s = typeof v === 'string' ? v : JSON.stringify(v);
  return s.slice(0, max);
}

function esc(s) {
  return String(s ?? '').replace(/[&<>"']/g, (c) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  }[c]));
}

function nowISO() { return new Date().toISOString(); }

function cutoffISO(days) {
  return new Date(Date.now() - Math.max(1, days) * 864e5).toISOString();
}

function prettyJson(s, fallback) {
  try { return JSON.stringify(JSON.parse(s), null, 2); } catch (e) { return fallback ?? String(s ?? ''); }
}

const MAX = {
  type: 24, app: 32, appVersion: 24, appBuild: 16, buildTag: 64,
  anonId: 64, ts: 40, environment: 1024, language: 256,
  settings: 6144, crash: 12288, extra: 2048,
};

const SLUG_RE = /^[a-z0-9][a-z0-9_-]{1,31}$/;

// 筛选装配：编号占位符严格递增（D1/node:sqlite 位置绑定语义；同一参数不复用）。
function filt(o) {
  const w = [], a = [];
  if (o.project) { a.push(o.project); w.push('project = ?' + a.length); }
  if (o.type) { a.push(o.type); w.push('type = ?' + a.length); }
  if (o.ver) { a.push(String(o.ver).replace(/[%_\\]/g, (m) => '\\' + m) + '%'); w.push("app_version LIKE ?" + a.length + " ESCAPE '\\'"); }
  if (o.anon) { a.push(o.anon); w.push('anon_id = ?' + a.length); }
  if (o.days) { a.push(cutoffISO(o.days)); w.push('received_at >= ?' + a.length); }
  return { where: w.length ? ' WHERE ' + w.join(' AND ') : '', args: a };
}

// ══════════════════════════ M1 · schema ══════════════════════════

const SCHEMA_V3 = [
  `CREATE TABLE IF NOT EXISTS projects (
     slug TEXT PRIMARY KEY, name TEXT NOT NULL, note TEXT DEFAULT '',
     enabled INTEGER DEFAULT 1, created_at TEXT)`,
  `CREATE TABLE IF NOT EXISTS ingest_tokens (
     token TEXT PRIMARY KEY, project TEXT NOT NULL, label TEXT DEFAULT '',
     enabled INTEGER DEFAULT 1, created_at TEXT)`,
  `CREATE INDEX IF NOT EXISTS idx_tokens_project ON ingest_tokens(project)`,
  `CREATE TABLE IF NOT EXISTS events (
     id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT, app_version TEXT, app_build TEXT,
     anon_id TEXT, ts TEXT, environment TEXT, language TEXT, settings TEXT, crash TEXT,
     extra TEXT, received_at TEXT, project TEXT DEFAULT '', app TEXT, build_tag TEXT)`,
  `CREATE INDEX IF NOT EXISTS idx_events_received ON events(received_at)`,
  `CREATE INDEX IF NOT EXISTS idx_events_type ON events(type)`,
  `CREATE INDEX IF NOT EXISTS idx_events_anon ON events(anon_id)`,
];

// 依赖 ALTER 后才存在的索引：必须排在迁移之后（v2 遗留库 events 无 project 列）。
const SCHEMA_POST = [
  `CREATE INDEX IF NOT EXISTS idx_events_project ON events(project)`,
];

// v2 遗留库迁移：逐条 ALTER（重复列报错吞掉 = 幂等）。
const ALTERS_V3 = [
  `ALTER TABLE events ADD COLUMN project TEXT DEFAULT ''`,
  `ALTER TABLE events ADD COLUMN app TEXT`,
  `ALTER TABLE events ADD COLUMN build_tag TEXT`,
];

const DEFAULT_PROJECT = 'prisma2';

// 迁移完成标记按 env.DB 记账（WeakSet）：同一 isolate 多绑定/多库各自自举，互不串门。
const _schemaDone = new WeakSet();
async function ensureSchema(env) {
  if (!env.DB || _schemaDone.has(env.DB)) return;
  await env.DB.batch(SCHEMA_V3.map((s) => env.DB.prepare(s)));
  for (const s of ALTERS_V3) {
    try { await env.DB.prepare(s).run(); } catch (e) { /* duplicate column = 已迁移 */ }
  }
  await env.DB.batch(SCHEMA_POST.map((s) => env.DB.prepare(s)));
  try {
    const r = await env.DB.prepare(
      `SELECT COUNT(*) AS n FROM events WHERE project = '' OR project IS NULL`).first();
    if (r && r.n > 0) {
      await env.DB.prepare(
        `UPDATE events SET project = ?1 WHERE project = '' OR project IS NULL`
      ).bind(DEFAULT_PROJECT).run();
    }
  } catch (e) { /* 列尚不存在 = 空库新表已带列 */ }
  try {
    await env.DB.prepare(
      `INSERT OR IGNORE INTO projects (slug, name, note, enabled, created_at)
       VALUES (?1, 'Prisma Launcher 2', '二代 iOS 启动器（默认项目）', 1, ?2)`
    ).bind(DEFAULT_PROJECT, nowISO()).run();
  } catch (e) {}
  _schemaDone.add(env.DB);
}

// ══════════════════════════ M2 · auth ══════════════════════════

const COOKIE_NAME = 'ame_admin';

async function sha256hex(s) {
  const dig = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s));
  return [...new Uint8Array(dig)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function cookieVal(header, name) {
  if (!header) return '';
  for (const part of header.split(/;\s*/)) {
    const i = part.indexOf('=');
    if (i > 0 && part.slice(0, i).trim() === name) return part.slice(i + 1).trim();
  }
  return '';
}

// 三通道鉴权：?key= / Bearer / 登录 Cookie。key 通道比对 ADMIN_KEY 原值，
// Cookie 通道比对派生哈希（两者均可通过 = 互换语义）。
async function authCtx(request, url, env, formKey) {
  const supplied = url.searchParams.get('key')
    || (request.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '').trim()
    || (formKey || '')
    || cookieVal(request.headers.get('Cookie'), COOKIE_NAME);
  if (!supplied || !env.ADMIN_KEY) return { ok: false, via: '', key: '' };
  if (supplied === env.ADMIN_KEY) return { ok: true, via: url.searchParams.get('key') ? 'key' : 'bearer', key: url.searchParams.get('key') || '' };
  const h = await sha256hex('ame505|' + env.ADMIN_KEY);
  if (supplied === h) return { ok: true, via: 'cookie', key: '' };
  return { ok: false, via: '', key: '' };
}

// 生成 ift_ 前缀上报令牌（与 Cloudflare 令牌格式无交集，防 Push Protection 撞车判例）。
function newToken() {
  const b = new Uint8Array(16);
  crypto.getRandomValues(b);
  return 'ift_' + [...b].map((x) => x.toString(16).padStart(2, '0')).join('');
}

function maskToken(t) {
  return String(t || '').slice(0, 6) + '…' + String(t || '').slice(-4);
}

// ══════════════════════════ M3 · ingest ══════════════════════════

async function resolveProject(env, token) {
  if (!token) return null;
  if (token === env.INGEST_TOKEN) return DEFAULT_PROJECT;
  const r = await env.DB.prepare(
    `SELECT t.project AS p, pr.enabled AS en
     FROM ingest_tokens t LEFT JOIN projects pr ON pr.slug = t.project
     WHERE t.token = ?1 AND t.enabled = 1 LIMIT 1`
  ).bind(token).first();
  if (!r || !r.en || !r.p) return null;
  return r.p;
}

function crashEnvelope(body) {
  const src = (body.crash && typeof body.crash === 'object' && !Array.isArray(body.crash)) ? body.crash : {};
  return {
    kind: src.kind ?? body.kind ?? null,
    signal: src.signal ?? body.signal ?? null,
    isOOM: !!(src.isOOM ?? body.isOOM),
    blamedRenderer: src.blamedRenderer ?? body.blamedRenderer ?? null,
    problematicFrame: src.problematicFrame ?? body.problematicFrame ?? null,
    file: src.file ?? body.file ?? null,
    header: src.header ?? body.header ?? null,
    reason: src.reason ?? body.reason ?? null,
    // ★Task507：结构化崩溃分析（ame273_popup 二次启动弹窗 / plcrashview 崩溃页
    // 双通道实时上报；字段 = source/exitCode/category/category_cn/category_en/
    // headline/fix/details[]/crashType/detail/signal/…；12KB 钳制同信封整体）
    analysis: (src.analysis && typeof src.analysis === 'object' && !Array.isArray(src.analysis))
      ? src.analysis : ((body.analysis && typeof body.analysis === 'object' && !Array.isArray(body.analysis)) ? body.analysis : null),
  };
}

async function handleIngest(env, request) {
  const t = request.headers.get('X-IndieFeedback-Token')
    || (request.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '').trim();
  let project;
  try { project = await resolveProject(env, t); } catch (e) { return json({ error: 'storage down' }, 503); }
  if (!project) return json({ error: 'unauthorized' }, 401);

  let body;
  try { body = await request.json(); } catch (e) { return json({ error: 'bad json' }, 400); }
  if (!body || typeof body !== 'object' || Array.isArray(body)) return json({ error: 'bad json' }, 400);
  if (!body.type) return json({ error: 'type required' }, 400);

  const rec = {
    type: str(body.type, MAX.type) || 'custom',
    project: str(project, 32),
    app: str(body.app, MAX.app),
    appVersion: str(body.appVersion, MAX.appVersion),
    appBuild: str(body.appBuild, MAX.appBuild),
    buildTag: str(body.buildTag, MAX.buildTag),
    anonId: str(body.anonId, MAX.anonId) || 'unknown',
    ts: str(body.ts, MAX.ts),
    environment: str(body.environment, MAX.environment),
    language: str(body.language, MAX.language),
    settings: str(body.settings, MAX.settings),
    crash: null,
    extra: str(body.extra, MAX.extra),
  };
  if (rec.type === 'crash') {
    rec.crash = str(JSON.stringify(crashEnvelope(body)), MAX.crash);
  } else if (body.crash !== undefined && body.crash !== null) {
    rec.crash = str(body.crash, MAX.crash);
  }

  await ensureSchema(env);
  const ins = await env.DB.prepare(
    `INSERT INTO events (type, project, app, app_version, app_build, build_tag,
       anon_id, ts, environment, language, settings, crash, extra, received_at)
     VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14)`
  ).bind(rec.type, rec.project, rec.app, rec.appVersion, rec.appBuild, rec.buildTag,
    rec.anonId, rec.ts, rec.environment, rec.language, rec.settings, rec.crash,
    rec.extra, nowISO()).run();
  return json({ ok: true, project: rec.project, id: ins && ins.meta ? (ins.meta.last_row_id ?? null) : null });
}

// ══════════════════════════ M4 · queries ══════════════════════════

async function qKpis(env, o) {
  const f = filt(o);
  const total = (await env.DB.prepare(`SELECT COUNT(*) AS n FROM events` + f.where).bind(...f.args).first()).n;
  const devs = (await env.DB.prepare(`SELECT COUNT(DISTINCT anon_id) AS n FROM events` + f.where).bind(...f.args).first()).n;
  const byType = (await env.DB.prepare(
    `SELECT type, COUNT(*) AS n FROM events` + f.where + ` GROUP BY type`).bind(...f.args).all()).results;
  const last24 = (await env.DB.prepare(
    `SELECT COUNT(*) AS n FROM events` + (f.where ? f.where + ' AND ' : ' WHERE ') +
    `received_at >= ?` + (f.args.length + 1)
  ).bind(...f.args, cutoffISO(1)).first()).n;
  const last7 = (await env.DB.prepare(
    `SELECT COUNT(*) AS n FROM events` + (f.where ? f.where + ' AND ' : ' WHERE ') +
    `received_at >= ?` + (f.args.length + 1)
  ).bind(...f.args, cutoffISO(7)).first()).n;
  const sessions = (byType.find((r) => r.type === 'session') || {}).n || 0;
  const crashes = (byType.find((r) => r.type === 'crash') || {}).n || 0;
  const pings = (byType.find((r) => r.type === 'ping') || {}).n || 0;
  const others = byType.filter((r) => !['session', 'crash', 'ping'].includes(r.type)).reduce((s, r) => s + r.n, 0);
  return { total, devs, sessions, crashes, pings, others, last24, last7 };
}

async function qTimeline(env, days, o) {
  const f = filt(o);
  const rows = (await env.DB.prepare(
    `SELECT substr(received_at, 1, 10) AS d,
       SUM(CASE WHEN type = 'crash' THEN 1 ELSE 0 END) AS c,
       SUM(CASE WHEN type = 'session' THEN 1 ELSE 0 END) AS s,
       SUM(CASE WHEN type NOT IN ('crash','session') THEN 1 ELSE 0 END) AS o
     FROM events` + (f.where ? f.where + ' AND ' : ' WHERE ') + `received_at >= ?` + (f.args.length + 1) +
    ` GROUP BY d ORDER BY d`
  ).bind(...f.args, cutoffISO(days)).all()).results;
  const byDay = new Map(rows.map((r) => [r.d, r]));
  const out = [];
  for (let i = days - 1; i >= 0; i--) {
    const d = new Date(Date.now() - i * 864e5).toISOString().slice(0, 10);
    const r = byDay.get(d) || {};
    out.push({ d, s: Number(r.s || 0), c: Number(r.c || 0), o: Number(r.o || 0) });
  }
  return out;
}

// 新设备/日（窗口内首见设备的按日计数）。
async function qNewDevices(env, days, o) {
  const f = filt(o);
  const rows = (await env.DB.prepare(
    `SELECT fd AS d, COUNT(*) AS n FROM (
       SELECT anon_id, MIN(substr(received_at, 1, 10)) AS fd
       FROM events` + (f.where ? f.where + ' AND ' : ' WHERE ') + `received_at >= ?` + (f.args.length + 1) +
      ` GROUP BY anon_id)
     GROUP BY d ORDER BY d`
  ).bind(...f.args, cutoffISO(days)).all()).results;
  const byDay = new Map(rows.map((r) => [r.d, Number(r.n)]));
  const out = [];
  for (let i = days - 1; i >= 0; i--) {
    const d = new Date(Date.now() - i * 864e5).toISOString().slice(0, 10);
    out.push({ d, n: byDay.get(d) || 0 });
  }
  return out;
}

async function qProjectStats(env) {
  return (await env.DB.prepare(
    `SELECT COALESCE(NULLIF(project, ''), ?1) AS p, COUNT(*) AS n,
       COUNT(DISTINCT anon_id) AS devs, MAX(received_at) AS last
     FROM events GROUP BY p ORDER BY n DESC`
  ).bind(DEFAULT_PROJECT).all()).results;
}

async function qProjects(env) {
  return (await env.DB.prepare(
    `SELECT slug, name, note, enabled, created_at FROM projects ORDER BY created_at ASC`).all()).results;
}

async function qTokens(env, project) {
  return (await env.DB.prepare(
    `SELECT token, project, label, enabled, created_at FROM ingest_tokens
     WHERE project = ?1 ORDER BY created_at ASC`
  ).bind(project).all()).results;
}

async function qAllTokens(env) {
  return (await env.DB.prepare(
    `SELECT token, project, label, enabled, created_at FROM ingest_tokens ORDER BY created_at ASC`).all()).results;
}

async function qDevices(env, o, limit) {
  const f = filt(o);
  return (await env.DB.prepare(
    `SELECT anon_id, COUNT(*) AS n,
       SUM(CASE WHEN type = 'session' THEN 1 ELSE 0 END) AS ses,
       SUM(CASE WHEN type = 'crash' THEN 1 ELSE 0 END) AS crs,
       MIN(received_at) AS first, MAX(received_at) AS last
     FROM events` + f.where + ` GROUP BY anon_id ORDER BY last DESC LIMIT ?` + (f.args.length + 1)
  ).bind(...f.args, Math.min(500, Math.max(1, limit || 200))).all()).results;
}

// 每台设备最近一次 session 的环境/语言快照（SQLite min/max 裸列语义取整行）。
async function qLatestSessions(env, o) {
  const f = filt({ ...o, type: 'session' });
  return (await env.DB.prepare(
    `SELECT anon_id, MAX(id) AS mid, app_version, environment, language, settings
     FROM events` + f.where + ` GROUP BY anon_id`
  ).bind(...f.args).all()).results;
}

async function qDeviceEvents(env, anonId, project, limit) {
  const a = [anonId];
  let where = ' WHERE anon_id = ?1';
  if (project) { a.push(project); where += ' AND project = ?2'; }
  return (await env.DB.prepare(
    `SELECT id, received_at, type, project, app, app_version, app_build, build_tag,
       environment, language, settings, crash, ts
     FROM events` + where + ` ORDER BY id DESC LIMIT ?` + (a.length + 1)
  ).bind(...a, Math.min(200, Math.max(1, limit || 60))).all()).results;
}

async function qCrashList(env, o, limit) {
  const f = filt({ ...o, type: 'crash' });
  return (await env.DB.prepare(
    `SELECT id, received_at, project, app_version, app_build, build_tag, anon_id,
       environment, language, crash, ts
     FROM events` + f.where + ` ORDER BY id DESC LIMIT ?` + (f.args.length + 1)
  ).bind(...f.args, Math.min(300, Math.max(1, limit || 100))).all()).results;
}

async function qEventsPage(env, o, page, per) {
  const f = filt(o);
  const total = (await env.DB.prepare(`SELECT COUNT(*) AS n FROM events` + f.where).bind(...f.args).first()).n;
  const rows = (await env.DB.prepare(
    `SELECT id, received_at, type, project, app, app_version, app_build, build_tag,
       anon_id, ts, environment, language, settings, crash, extra
     FROM events` + f.where + ` ORDER BY id DESC LIMIT ?` + (f.args.length + 1) +
    ` OFFSET ?` + (f.args.length + 2)
  ).bind(...f.args, per, (Math.max(1, page) - 1) * per).all()).results;
  return { total, rows };
}

async function qSettingsSessions(env, o, limit) {
  const f = filt({ ...o, type: 'session' });
  return (await env.DB.prepare(
    `SELECT id, received_at, project, app_version, anon_id, environment, language, settings
     FROM events` + f.where + ` ORDER BY id DESC LIMIT ?` + (f.args.length + 1)
  ).bind(...f.args, limit).all()).results;
}

// ══════════════════════════ M5 · pages · 公共壳 ══════════════════════════

const TABS = [
  ['overview', '总览'], ['events', '事件流'], ['crashes', '崩溃'],
  ['devices', '设备'], ['projects', '项目'], ['docs', '接入文档'],
];

// 导航链接：key 通道时全链携带 key（无 Cookie 环境可用）；Cookie 通道零参数。
function navQ(auth, params) {
  const sp = new URLSearchParams();
  for (const [k, v] of Object.entries(params)) if (v !== undefined && v !== null && v !== '') sp.set(k, v);
  if (auth && auth.via === 'key' && auth.key) sp.set('key', auth.key);
  const q = sp.toString();
  return q ? '?' + q : '';
}

function pageCss() {
  return `*{box-sizing:border-box;margin:0;padding:0}
body{font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text","Segoe UI","PingFang SC","Noto Sans SC",sans-serif;background:#0a0e17;color:#e8eaf2;min-height:100vh}
.bg{position:fixed;inset:0;z-index:-1;background:radial-gradient(720px 420px at 12% -6%,rgba(109,92,255,.22),transparent 60%),radial-gradient(680px 400px at 92% 4%,rgba(0,194,255,.14),transparent 60%),radial-gradient(560px 420px at 50% 110%,rgba(255,84,112,.10),transparent 60%),#0a0e17}
.wrap{max-width:1180px;margin:0 auto;padding:26px 20px 56px}
.hdr{display:flex;flex-wrap:wrap;gap:12px;align-items:baseline;justify-content:space-between;margin-bottom:8px}
.brand{font-size:21px;font-weight:700;letter-spacing:.2px}
.brand b{background:linear-gradient(90deg,#8f7bff,#00c2ff);-webkit-background-clip:text;background-clip:text;color:transparent}
.v3{font-size:10.5px;color:#8f7bff;border:1px solid rgba(143,123,255,.45);border-radius:999px;padding:2px 9px;margin-left:8px;letter-spacing:1px;vertical-align:2px}
.sub{font-size:12.5px;color:#9aa3b8;margin-bottom:14px}
.nav{display:flex;gap:6px;flex-wrap:wrap;margin-bottom:16px}
.nav a{font-size:13px;color:#c7cdf0;text-decoration:none;padding:8px 15px;border-radius:11px;border:1px solid rgba(255,255,255,.10);background:rgba(255,255,255,.04);transition:.15s}
.nav a:hover{background:rgba(255,255,255,.10)}
.nav a.on{background:linear-gradient(90deg,rgba(143,123,255,.28),rgba(0,194,255,.22));border-color:rgba(143,123,255,.55);color:#fff;font-weight:600}
.acts{display:flex;gap:8px;flex-wrap:wrap;margin-bottom:14px}
.acts a,.acts button,.btn{font-size:12.5px;color:#c7cdf0;text-decoration:none;padding:7px 13px;border-radius:10px;border:1px solid rgba(255,255,255,.12);background:rgba(255,255,255,.05);cursor:pointer;transition:.15s;font-family:inherit}
.acts a:hover,.acts button:hover,.btn:hover{background:rgba(255,255,255,.11);border-color:rgba(255,255,255,.24)}
.btn.warn{color:#ffb3c0;border-color:rgba(255,84,112,.4);background:rgba(255,84,112,.10)}
.btn.warn:hover{background:rgba(255,84,112,.2)}
.card{background:rgba(255,255,255,.045);border:1px solid rgba(255,255,255,.08);border-radius:16px;padding:18px 20px;backdrop-filter:blur(12px);-webkit-backdrop-filter:blur(12px);margin-top:14px}
.card h2{font-size:13.5px;font-weight:600;color:#aeb6cc;letter-spacing:.4px;margin-bottom:14px}
.card h2 i{font-style:normal;color:#6f7890;font-weight:400;font-size:11.5px;margin-left:6px}
.kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:12px;margin-bottom:2px}
.kpi{background:rgba(255,255,255,.045);border:1px solid rgba(255,255,255,.08);border-radius:16px;padding:16px 18px;position:relative;overflow:hidden}
.kpi:before{content:"";position:absolute;inset:0 0 auto 0;height:2px;background:linear-gradient(90deg,#8f7bff,#00c2ff);opacity:.85}
.kpi.kc:before{background:linear-gradient(90deg,#ff5470,#ff9a5a)}
.kpi b{display:block;font-size:26px;font-weight:700;letter-spacing:.3px}
.kpi span{font-size:11.5px;color:#9aa3b8;letter-spacing:.5px}
.grid2{display:grid;grid-template-columns:repeat(auto-fit,minmax(330px,1fr));gap:14px}
.pstrip{display:flex;gap:10px;flex-wrap:wrap;margin-top:14px}
.pcard{flex:1 1 190px;background:rgba(255,255,255,.04);border:1px solid rgba(255,255,255,.09);border-radius:13px;padding:12px 15px}
.pcard b{font-size:15px;color:#fff}
.pcard .pn{font-size:11px;color:#8f7bff;letter-spacing:.6px}
.pcard .pm{font-size:11.5px;color:#8b93a8;margin-top:5px}
.brow{display:flex;align-items:center;gap:10px;margin:9px 0}
.blab{width:132px;font-size:12.5px;color:#c7cdf0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;text-align:right;flex:none}
.btrack{flex:1;height:14px;border-radius:7px;background:rgba(255,255,255,.06);overflow:hidden}
.bfill{height:100%;border-radius:7px;background:linear-gradient(90deg,#6d5cff,#00c2ff);min-width:3px}
.bval{width:92px;font-size:11.5px;color:#8b93a8;flex:none;white-space:nowrap}
.tl{display:flex;align-items:flex-end;gap:3px;height:170px;padding-top:8px}
.tcol{flex:1;display:flex;flex-direction:column;justify-content:flex-end;height:100%;min-width:3px;border-radius:3px 3px 0 0;position:relative}
.tsess{background:linear-gradient(180deg,#00c2ff,#6d5cff);border-radius:3px 3px 0 0;min-height:2px}
.tcrash{background:#ff5470;border-radius:3px 3px 0 0;min-height:2px}
.tother{background:#4a5570;border-radius:3px 3px 0 0;min-height:2px}
.tzero{background:rgba(255,255,255,.05);height:2px;border-radius:1px}
.tlabs{display:flex;gap:3px;margin-top:6px}
.tlab{flex:1;min-width:3px;font-size:9.5px;color:#6f7890;text-align:center;white-space:nowrap;overflow:hidden}
.legend{display:flex;gap:16px;margin-top:10px;font-size:11.5px;color:#9aa3b8;flex-wrap:wrap}
.dot{display:inline-block;width:9px;height:9px;border-radius:3px;margin-right:5px;vertical-align:-1px}
.chips{display:flex;flex-wrap:wrap;gap:8px}
.chip{font-size:12px;padding:6px 11px;border-radius:999px;border:1px solid rgba(255,255,255,.12);background:rgba(255,255,255,.05);color:#c7cdf0}
.chip b{color:#fff}
.chip.warn{border-color:rgba(255,84,112,.4);background:rgba(255,84,112,.10);color:#ffb3c0}
.chip.ok{border-color:rgba(70,220,160,.4);background:rgba(70,220,160,.10);color:#8fe9c3}
.tag{display:inline-block;font-size:10.5px;padding:2px 8px;border-radius:6px;letter-spacing:.4px}
.tag-ses{background:rgba(0,194,255,.14);color:#7fdcff}
.tag-crash{background:rgba(255,84,112,.16);color:#ff8ba0}
.tag-ping{background:rgba(140,150,180,.16);color:#a9b2cc}
.tag-oth{background:rgba(143,123,255,.16);color:#b3a6ff}
.tag-proj{background:rgba(143,123,255,.14);color:#b3a6ff;font-size:10px;padding:1px 7px;border-radius:5px;margin-left:6px}
details summary{cursor:pointer;font-size:13px;color:#aeb6cc;user-select:none}
details summary:hover{color:#fff}
pre{background:rgba(0,0,0,.35);border:1px solid rgba(255,255,255,.08);border-radius:10px;padding:12px 14px;font-size:11px;line-height:1.55;overflow:auto;color:#c9d3f0;white-space:pre-wrap;word-break:break-all;margin-top:8px;font-family:ui-monospace,SFMono-Regular,Menlo,monospace}
code{font-family:ui-monospace,SFMono-Regular,Menlo,monospace;font-size:11.5px;color:#8fe9c3;background:rgba(70,220,160,.08);padding:1px 6px;border-radius:5px;word-break:break-all}
table{border-collapse:collapse;width:100%;margin-top:12px;font-size:11.5px}
th{background:rgba(255,255,255,.05);text-align:left;padding:7px 9px;font-size:10.5px;text-transform:uppercase;letter-spacing:.6px;color:#8b93a8;white-space:nowrap}
td{padding:6px 9px;border-top:1px solid rgba(255,255,255,.06);max-width:230px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:#c7cdf0}
tr.trow:hover td{background:rgba(255,255,255,.03)}
.empty{text-align:center;padding:46px 16px;color:#9aa3b8;font-size:14px}
.empty b{display:block;font-size:17px;color:#e8eaf2;margin-bottom:8px}
.banner{border:1px solid rgba(70,220,160,.4);background:rgba(70,220,160,.09);color:#8fe9c3;border-radius:12px;padding:10px 15px;font-size:12.5px;margin-bottom:12px;word-break:break-all}
.banner.err{border-color:rgba(255,84,112,.45);background:rgba(255,84,112,.09);color:#ffb3c0}
form.inline{display:flex;gap:8px;flex-wrap:wrap;align-items:center}
form.inline input,form.inline select{padding:7px 10px;border:1px solid rgba(255,255,255,.16);border-radius:9px;font-size:12.5px;background:rgba(0,0,0,.3);color:#e8eaf2;font-family:inherit}
form.inline label{font-size:11.5px;color:#8b93a8}
form.stack{display:flex;flex-direction:column;gap:9px;align-items:flex-start}
form.stack input,form.stack select,form.stack textarea{padding:8px 11px;border:1px solid rgba(255,255,255,.16);border-radius:9px;font-size:13px;background:rgba(0,0,0,.3);color:#e8eaf2;font-family:inherit;width:100%;max-width:420px}
.mut{color:#8b93a8;font-size:11.5px;line-height:1.7}
.mut2{color:#6f7890;font-size:11px;line-height:1.7}
.login-box{max-width:400px;margin:12vh auto 0}
.login-box .card{padding:30px 28px}
.login-box h1{font-size:19px;margin-bottom:6px}
.login-box input{width:100%;padding:11px 13px;border:1px solid rgba(255,255,255,.18);border-radius:11px;font-size:14px;background:rgba(0,0,0,.32);color:#e8eaf2;margin:12px 0;font-family:inherit}
.pager{display:flex;gap:10px;align-items:center;margin-top:12px;font-size:12.5px;color:#8b93a8}
.pager a{color:#7fdcff;text-decoration:none}
.ftr{margin-top:24px;text-align:center;font-size:11.5px;color:#6f7890}
.docsec{margin-top:8px}
.docsec h3{font-size:13.5px;color:#dfe4f5;margin:16px 0 8px}
.docsec p,.docsec li{font-size:12.5px;color:#aeb6cc;line-height:1.8}
.docsec ul{padding-left:20px}
.docsec table td{white-space:normal;max-width:none}
@media(max-width:640px){.blab{width:92px;font-size:11px}.bval{width:64px;font-size:10.5px}.tl{height:120px}}`;
}

function pageHead(active, auth, url) {
  const q = (p) => '/admin' + navQ(auth, p);
  const nav = TABS.map(([id, name]) =>
    `<a href="${q({ tab: id === 'overview' ? '' : id })}"${active === id ? ' class="on"' : ''}>${name}</a>`).join('');
  return `<div class="hdr"><div class="brand">Prisma 遥测分析台 · <b>IndieFeedback</b><span class="v3">v3 平台版</span></div>
<div class="acts" style="margin-bottom:0"><a href="/admin${navQ(auth, { format: 'csv' })}">导出 CSV</a><a href="/admin${navQ(auth, { format: 'json' })}">导出 JSON</a><a href="/admin/logout">退出登录</a></div></div>
<div class="sub">匿名数据 · 无账号 · 无路径 · 无个人数据 · 各项目独立接入，令牌即项目 · Cloudflare Worker + D1</div>
<div class="nav">${nav}</div>`;
}

function pageShell(active, auth, url, bodyHtml) {
  return `<!doctype html><html lang="zh"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Prisma 遥测分析台 · IndieFeedback v3</title><style>${pageCss()}</style></head>
<body><div class="bg"></div><div class="wrap">${pageHead(active, auth, url)}${bodyHtml}
<div class="ftr">Task505 · 模块化多项目遥测平台 · Cloudflare Worker + D1 · 数据完全匿名，仅用于定位问题与改进方向</div>
</div></body></html>`;
}

function loginPage(auth, url, errMsg) {
  return pageShell('', { via: '', key: '' }, url, `
<div class="login-box"><div class="card">
<h1>Prisma 遥测分析台 <span class="v3">v3</span></h1>
<p class="mut">多项目匿名遥测平台 · 仅限所有者访问</p>
${errMsg ? `<div class="banner err">${esc(errMsg)}</div>` : ''}
<form method="post" action="/admin/login">
<input type="password" name="password" placeholder="后台密码" autofocus autocomplete="current-password">
<button class="btn" style="width:100%;padding:11px">进入分析台</button>
</form>
<p class="mut2" style="margin-top:12px">也可以用 <code>/admin?key=…</code> 直链（书签可用）；登录态 7 天。</p>
</div></div>`);
}

function htmlPage(s) {
  return new Response(s, { headers: { 'content-type': 'text/html; charset=utf-8', ...CORS } });
}

function tabQ(auth, tab, extra) {
  return '/admin' + navQ(auth, { ...(tab && tab !== 'overview' ? { tab } : {}), ...extra });
}

// ══════════════════════════ M5 · pages · 视图 ══════════════════════════

function clampDays(v, dflt) {
  const n = parseInt(String(v ?? ''), 10);
  if (!n || n < 1) return dflt || 0;
  return Math.min(365, n);
}

function envOne(s, key) {
  try { const j = JSON.parse(s); return j && j[key] ? String(j[key]) : ''; } catch (e) { return ''; }
}

function langOne(s) {
  try {
    const j = JSON.parse(s);
    if (!j) return '';
    if (j.app && j.app !== 'system') return String(j.app) + '(覆盖)';
    return (j.system && j.system[0]) || '';
  } catch (e) { return ''; }
}

function parseJsonSafe(s) {
  try { return JSON.parse(s); } catch (e) { return null; }
}

function evJson(r) {
  const pr = (s) => { try { return JSON.parse(s); } catch (e) { return s ?? null; } };
  return JSON.stringify({
    id: r.id, received_at: r.received_at, ts: r.ts, type: r.type, project: r.project,
    app: r.app, app_version: r.app_version, app_build: r.app_build, build_tag: r.build_tag,
    anon_id: r.anon_id, environment: pr(r.environment), language: pr(r.language),
    settings: pr(r.settings), crash: pr(r.crash), extra: pr(r.extra),
  }, null, 2);
}

function typeTag(t) {
  const cls = t === 'session' ? 'tag-ses' : t === 'crash' ? 'tag-crash' : t === 'ping' ? 'tag-ping' : 'tag-oth';
  return '<span class="tag ' + cls + '">' + esc(t) + '</span>';
}

function barRow(label, valText, pct, title, color) {
  return '<div class="brow"><div class="blab" title="' + esc(title || label) + '">' + esc(label) +
    '</div><div class="btrack"><div class="bfill" style="width:' + Math.max(2, pct) + '%' +
    (color ? ';background:' + color : '') + '"></div>' +
    '<div class="bval">' + esc(valText) + '</div></div>';
}

// —— 总览 ——
async function tabOverview(env, auth, url) {
  const days = clampDays(url.searchParams.get('days'), 30);
  const kpis = await qKpis(env, {});
  const timeline = await qTimeline(env, days, {});
  const newdev = await qNewDevices(env, days, {});
  const projStats = await qProjectStats(env);
  const sessions = await qSettingsSessions(env, {}, 800);
  const recent = (await env.DB.prepare(
    `SELECT id, received_at, type, project, app_version, anon_id, environment FROM events ORDER BY id DESC LIMIT 15`).all()).results;

  const rate = (kpis.sessions + kpis.crashes) > 0
    ? Math.round((kpis.crashes / (kpis.sessions + kpis.crashes)) * 1000) / 10 : 0;

  const strip = projStats.length ? projStats.map((p) =>
    `<div class="pcard"><div class="pn">PROJECT</div><b>${esc(p.p)}</b>` +
    `<div class="pm">${p.n} 事件 · ${p.devs} 设备<br>最近 ${esc((p.last || '').slice(0, 19).replace('T', ' '))}</div></div>`
  ).join('') : '';

  const recentHtml = recent.map((r) =>
    `<tr class="trow"><td>${r.id}</td><td>${esc((r.received_at || '').slice(0, 19).replace('T', ' '))}</td>` +
    `<td>${typeTag(r.type)}</td><td>${esc(r.project || DEFAULT_PROJECT)}</td>` +
    `<td>${esc(r.app_version || '')}</td><td>${esc(envOne(r.environment, 'device') || (r.anon_id || '').slice(0, 10))}</td></tr>`
  ).join('');

  const payload = JSON.stringify({ days, kpis, timeline, newdev, projStats, sessions }).replace(/</g, '\\u003c');

  const body = `
<div class="kpis">
<div class="kpi"><b>${kpis.total}</b><span>上报总量</span></div>
<div class="kpi"><b>${kpis.devs}</b><span>独立匿名设备</span></div>
<div class="kpi"><b>${kpis.sessions}</b><span>Session 会话</span></div>
<div class="kpi kc"><b>${kpis.crashes}</b><span>崩溃上报</span></div>
<div class="kpi"><b>${kpis.last24}</b><span>近 24 小时</span></div>
<div class="kpi"><b>${kpis.last7}</b><span>近 7 天</span></div>
<div class="kpi ${rate > 10 ? 'kc' : ''}"><b>${rate}%</b><span>全期崩溃率（崩溃/会话+崩溃）</span></div>
</div>
${projStats.length > 1 || (projStats[0] && projStats[0].p !== DEFAULT_PROJECT) ? `<div class="pstrip">${strip}</div>` : ''}
<div class="card"><h2>上报时间线<i>近 ${days} 天 · 蓝 = 会话 · 红 = 崩溃 · 灰 = 其他（悬停看每日明细）</i>
<form method="get" action="/admin" class="inline" style="margin-left:12px">${auth.via === 'key' && auth.key ? '<input type="hidden" name="key" value="' + esc(auth.key) + '">' : ''}
<select name="days"><option value="7"${days === 7 ? ' selected' : ''}>近 7 天</option><option value="14"${days === 14 ? ' selected' : ''}>近 14 天</option><option value="30"${days === 30 ? ' selected' : ''}>近 30 天</option><option value="60"${days === 60 ? ' selected' : ''}>近 60 天</option><option value="90"${days === 90 ? ' selected' : ''}>近 90 天</option><option value="180"${days === 180 ? ' selected' : ''}>近 180 天</option><option value="365"${days === 365 ? ' selected' : ''}>近 365 天</option></select>
<button class="btn">切换窗口</button></form></h2>
<div class="tl" id="tl"></div><div class="tlabs" id="tlabs"></div>
<div class="legend"><span><i class="dot" style="background:linear-gradient(180deg,#00c2ff,#6d5cff)"></i>session</span>
<span><i class="dot" style="background:#ff5470"></i>crash</span><span><i class="dot" style="background:#4a5570"></i>其他</span></div></div>
<div class="grid2">
<div class="card"><h2>新设备 / 日<i>窗口内首见设备计数（拉新节奏）</i></h2><div class="tl" style="height:120px" id="nd"></div><div class="tlabs" id="ndlabs"></div></div>
<div class="card"><h2>项目榜<i>全部项目的上报与设备规模</i></h2><div id="pj"></div></div>
</div>
<div class="grid2">
<div class="card"><h2>设备机型 Top8</h2><div id="dev"></div></div>
<div class="card"><h2>系统版本 Top8</h2><div id="os"></div></div>
<div class="card"><h2>语言分布 Top8</h2><div id="lang"></div></div>
<div class="card"><h2>启动器版本分布</h2><div id="ver"></div></div>
</div>
<div class="card"><h2>设置画像<i>白名单档位的群体分布（布尔 = 开启率 · 数值 = 均值 · 字符串 = 最高频值）</i></h2><div id="sets"></div></div>
<div class="card"><h2>最近上报<i>全类型 15 条 · 更多见事件流视图</i></h2>
<table><tr><th>ID</th><th>时间</th><th>类型</th><th>项目</th><th>版本</th><th>设备</th></tr>${recentHtml || '<tr><td colspan="6">暂无记录</td></tr>'}</table></div>
<script type="application/json" id="ame-data">${payload}</${''}script>
<script>
var D = JSON.parse(document.getElementById('ame-data').textContent);
function jp(s){ try { return JSON.parse(s); } catch (e) { return null; } }
function topCount(rows, fn){
  var m = new Map();
  for (var i = 0; i < rows.length; i++){ var k = fn(rows[i]); if (k === null || k === undefined || k === '') continue; m.set(k, (m.get(k)||0)+1); }
  return Array.from(m, function(e){ return { k: e[0], n: e[1] }; }).sort(function(a,b){ return b.n - a.n; });
}
function bars(id, items, total, color){
  var el = document.getElementById(id);
  var max = 1;
  items.forEach(function(it){ if (it.n > max) max = it.n; });
  el.innerHTML = items.slice(0, 8).map(function(it){
    var p = Math.round(it.n / max * 100);
    var pct = total ? Math.round(it.n / total * 1000) / 10 : 0;
    return '<div class="brow"><div class="blab" title="' + String(it.k).replace(/"/g,'') + '">' + String(it.k) +
      '</div><div class="btrack"><div class="bfill" style="width:' + p + '%"></div></div>' +
      '<div class="bval">' + it.n + ' · ' + pct + '%</div></div>';
  }).join('') || '<div style="color:#6f7890;font-size:12px">暂无</div>';
}
// 时间线（三系列堆叠）
var tl = document.getElementById('tl'), tla = document.getElementById('tlabs');
var tmax = 1;
D.timeline.forEach(function(d){ if (d.s + d.c + d.o > tmax) tmax = d.s + d.c + d.o; });
var step = Math.max(1, Math.ceil(D.timeline.length / 8));
tl.innerHTML = D.timeline.map(function(d){
  var hs = Math.round(d.s / tmax * 100), hc = Math.round(d.c / tmax * 100), ho = Math.round(d.o / tmax * 100);
  var tip = d.d + '：' + (d.s + d.c + d.o) + ' 条（session ' + d.s + ' · crash ' + d.c + ' · 其他 ' + d.o + '）';
  if (d.s + d.c + d.o === 0) return '<div class="tcol" title="' + tip + '"><div class="tzero"></div></div>';
  return '<div class="tcol" title="' + tip + '">' +
    (d.o ? '<div class="tother" style="height:' + ho + '%"></div>' : '') +
    (d.c ? '<div class="tcrash" style="height:' + hc + '%"></div>' : '') +
    (d.s ? '<div class="tsess" style="height:' + hs + '%"></div>' : '') + '</div>';
}).join('');
tla.innerHTML = D.timeline.map(function(d, i){
  return '<div class="tlab">' + (i % step === 0 ? d.d.slice(5) : '') + '</div>';
}).join('');
// 新设备/日
var nd = document.getElementById('nd'), ndl = document.getElementById('ndlabs');
var nmax = 1;
D.newdev.forEach(function(d){ if (d.n > nmax) nmax = d.n; });
nd.innerHTML = D.newdev.map(function(d){
  var tip = d.d + '：新设备 ' + d.n + ' 台';
  if (!d.n) return '<div class="tcol" title="' + tip + '"><div class="tzero"></div></div>';
  return '<div class="tcol" title="' + tip + '"><div style="height:' + Math.max(2, Math.round(d.n / nmax * 100)) + '%;background:rgba(143,123,255,.75);border-radius:3px 3px 0 0"></div></div>';
}).join('');
ndl.innerHTML = D.newdev.map(function(d, i){
  return '<div class="tlab">' + (i % step === 0 ? d.d.slice(5) : '') + '</div>';
}).join('');
// 项目榜
var pj = document.getElementById('pj');
pj.innerHTML = D.projStats.length ? D.projStats.slice(0, 6).map(function(p){
  return '<div class="brow"><div class="blab" title="' + p.p + '">' + p.p +
    '</div><div class="btrack"><div class="bfill" style="width:' + Math.max(2, Math.round(p.n / (D.projStats[0].n || 1) * 100)) + '%"></div></div>' +
    '<div class="bval">' + p.n + ' 事件 · ' + p.devs + ' 设备</div></div>';
}).join('') : '<div style="color:#6f7890;font-size:12px">暂无</div>';
// 环境 / 语言 / 版本
var dev = topCount(D.sessions, function(r){ var e = jp(r.environment); return e && e.device; });
var osv = topCount(D.sessions, function(r){ var e = jp(r.environment); return e && e.os; });
var lng = topCount(D.sessions, function(r){ var l = jp(r.language); if (!l) return null;
  if (l.app && l.app !== 'system') return l.app + '（应用内覆盖）';
  return (l.system && l.system[0]) || null; });
var ver = topCount(D.sessions, function(r){ return r.app_version || '?'; });
bars('dev', dev, D.sessions.length); bars('os', osv, D.sessions.length);
bars('lang', lng, D.sessions.length); bars('ver', ver, D.sessions.length);
// 设置画像
var LBL = { 'general.versionIsolation':'版本隔离', 'general.check_sha':'SHA 校验',
  'general.download_threads':'下载线程', 'general.gesture_tap_action':'点按手势',
  'general.gesture_longpress_action':'长按手势', 'general.gesture_longpress_delay':'长按延时',
  'general.gyro_enable':'陀螺仪', 'general.gyro_invert_x':'陀螺仪反转X', 'general.gyro_invert_y':'陀螺仪反转Y',
  'general.gyro_sensitivity':'陀螺仪灵敏度', 'general.gyro_sample_rate':'陀螺仪采样率',
  'general.gyro_smoothing':'陀螺仪平滑量', 'general.gyro_smooth_enable':'平滑开关',
  'general.gyro_smooth_window':'平滑窗口', 'general.mod_update_keep_old':'更新留旧版',
  'general.legacy_compatibility':'兼容模式', 'general.debug_logging':'调试日志',
  'general.welcome_completed':'欢迎完成', 'video.silence_other_audio':'静音其他音频',
  'video.silence_with_switch':'静音开关联动', 'video.allow_microphone':'麦克风',
  'general.app_language':'应用语言', 'general.mod_mirror':'模组镜像' };
var agg = {};
D.sessions.forEach(function(r){
  var s = jp(r.settings); if (!s) return;
  Object.keys(s).forEach(function(k){ if (!agg[k]) agg[k] = []; agg[k].push(s[k]); });
});
var setsHtml = '';
Object.keys(agg).slice(0, 16).forEach(function(k){
  var vs = agg[k];
  var all01 = vs.every(function(v){ return v === 0 || v === 1 || v === '0' || v === '1' || v === false || v === true; });
  if (all01) {
    var on = vs.filter(function(v){ return v == 1 || v === true || v === '1'; }).length;
    var pct = Math.round(on / vs.length * 100);
    setsHtml += '<div class="brow"><div class="blab" title="' + k + '">' + (LBL[k] || k) +
      '</div><div class="btrack"><div class="bfill" style="width:' + pct + '%"></div></div>' +
      '<div class="bval">开 ' + pct + '%（' + vs.length + '台）</div></div>';
  } else {
    var nums = vs.filter(function(v){ return typeof v === 'number'; });
    if (nums.length) {
      var avg = Math.round(nums.reduce(function(a,b){ return a + b; }, 0) / nums.length * 10) / 10;
      setsHtml += '<div class="brow"><div class="blab" title="' + k + '">' + (LBL[k] || k) +
      '</div><div class="btrack"></div><div class="bval">均值 ' + avg + '</div></div>';
    } else {
      var cnts = {};
      vs.forEach(function(v){ var key = String(v).slice(0, 14); cnts[key] = (cnts[key]||0)+1; });
      var top = Object.keys(cnts).sort(function(a,b){ return cnts[b] - cnts[a]; })[0];
      setsHtml += '<div class="brow"><div class="blab" title="' + k + '">' + (LBL[k] || k) +
        '</div><div class="btrack"></div><div class="bval">' + top + ' ×' + cnts[top] + '</div></div>';
    }
  }
});
document.getElementById('sets').innerHTML = setsHtml || '<div style="color:#6f7890;font-size:12px">暂无</div>';
</${''}script>`;
  return htmlPage(pageShell('overview', auth, url, body));
}

// —— 事件流 ——
async function tabEvents(env, auth, url) {
  const o = {
    project: (url.searchParams.get('p') || '').slice(0, 32),
    type: (url.searchParams.get('t') || '').slice(0, 24),
    ver: (url.searchParams.get('v') || '').slice(0, 24),
    anon: (url.searchParams.get('a') || '').slice(0, 64),
    days: clampDays(url.searchParams.get('d'), 0),
  };
  const page = Math.max(1, parseInt(url.searchParams.get('page') || '1', 10) || 1);
  const per = 30;
  const { total, rows } = await qEventsPage(env, o, page, per);
  const projects = await qProjects(env);
  const pages = Math.max(1, Math.ceil(total / per));
  const hid = (n, v) => (v ? '<input type="hidden" name="' + n + '" value="' + esc(v) + '">' : '');
  const sel = (name, cur, opts) => '<select name="' + name + '">' + opts.map(([v, t]) =>
    '<option value="' + esc(v) + '"' + (String(cur) === String(v) ? ' selected' : '') + '>' + esc(t) + '</option>').join('') + '</select>';

  const form = `<form method="get" action="/admin" class="inline">${hid('tab', 'events')}${hid('key', auth.via === 'key' ? auth.key : '')}
${sel('p', o.project, [['', '全部项目']].concat(projects.map((p) => [p.slug, p.slug])))}
${sel('t', o.type, [['', '全部类型'], ['session', 'session'], ['crash', 'crash'], ['ping', 'ping']])}
<input name="v" placeholder="版本前缀" value="${esc(o.ver)}" style="width:110px">
<input name="a" placeholder="匿名 ID（精确）" value="${esc(o.anon)}" style="width:150px">
${sel('d', o.days, [['', '全部时间'], ['1', '24 小时'], ['7', '7 天'], ['30', '30 天'], ['90', '90 天'], ['365', '365 天']])}
<button class="btn">筛选</button> <span class="mut">共 ${total} 条</span></form>`;

  const list = rows.map((r) => {
    const sum = typeTag(r.type) + ' <b>#' + r.id + '</b> ' +
      esc((r.received_at || '').slice(5, 19).replace('T', ' ')) +
      ' · ' + esc(r.project || DEFAULT_PROJECT) +
      (r.app && r.app !== (r.project || '') ? ' / ' + esc(r.app) : '') +
      ' · v' + esc(r.app_version || '?') +
      ' · ' + esc(envOne(r.environment, 'device') || (r.anon_id || '').slice(0, 10));
    return `<details style="background:rgba(255,255,255,.04);border:1px solid rgba(255,255,255,.08);border-radius:12px;padding:10px 14px;margin-top:8px"><summary>${sum}</summary><pre>${esc(evJson(r))}</pre></details>`;
  }).join('');

  const pager = pages > 1 ? `<div class="pager">第 ${page} / ${pages} 页 · ` +
    (page > 1 ? `<a href="${tabQ(auth, 'events', { ...o, page: page - 1 })}">上一页</a>` : '上一页') +
    ' · ' + (page < pages ? `<a href="${tabQ(auth, 'events', { ...o, page: page + 1 })}">下一页</a>` : '下一页') + '</div>' : '';

  return htmlPage(pageShell('events', auth, url, `<div class="card">${form}<div style="margin-top:6px">${list || '<div class="empty"><b>没有匹配的记录</b>调整筛选条件试试</div>'}</div>${pager}</div>`));
}

// —— 崩溃 ——
async function tabCrashes(env, auth, url) {
  const o = { project: (url.searchParams.get('p') || '').slice(0, 32), days: clampDays(url.searchParams.get('d'), 0) };
  const list = await qCrashList(env, o, 150);
  const projects = await qProjects(env);

  const kinds = new Map(), sigs = new Map(), rends = new Map(), vers = new Map(), frames = new Map();
  let oom = 0, parsed = 0;
  for (const r of list) {
    const c = parseJsonSafe(r.crash);
    const v = r.app_version || '?';
    vers.set(v, (vers.get(v) || 0) + 1);
    if (!c) continue;
    parsed++;
    if (c.kind) kinds.set(String(c.kind), (kinds.get(String(c.kind)) || 0) + 1);
    if (c.signal) sigs.set(String(c.signal), (sigs.get(String(c.signal)) || 0) + 1);
    if (c.isOOM) oom++;
    if (c.blamedRenderer) rends.set(String(c.blamedRenderer), (rends.get(String(c.blamedRenderer)) || 0) + 1);
    if (c.problematicFrame) frames.set(String(c.problematicFrame).slice(0, 60), (frames.get(String(c.problematicFrame).slice(0, 60)) || 0) + 1);
  }
  const top = (m, n) => [...m.entries()].sort((a, b) => b[1] - a[1]).slice(0, n);
  const kv = (m) => (m.size ? [...m.entries()].sort((a, b) => b[1] - a[1]).slice(0, 3)
    .map(([k, n]) => esc(k) + ' ×' + n).join(' · ') : '—');

  let head = '';
  if (!list.length) head = '<div class="empty"><b>暂无崩溃上报 —— 好事</b></div>';
  else {
    head = '<div class="chips" style="margin-bottom:12px">' +
      top(kinds, 5).map(([k, n]) => '<span class="chip warn">' + esc(k) + ' <b>' + n + '</b></span>').join('') +
      (oom ? '<span class="chip warn">OOM <b>' + oom + '</b></span>' : '') +
      '<span class="chip ok">崩溃-free 会话占多数</span></div>';
    const sigMax = Math.max(1, ...top(sigs, 6).map(([, n]) => n));
    head += top(sigs, 6).map(([k, n]) => barRow(k, String(n), Math.round(n / sigMax * 100), k, '#ff5470')).join('');
    head += '<div class="mut" style="margin-top:10px">归因渲染器：' + kv(rends) + '<br>问题帧：' + kv(frames) +
      '</div><div class="mut" style="margin-top:4px">版本聚类：' + kv(vers) + '</div>';
  }

  const listHtml = list.map((r) => {
    const c = parseJsonSafe(r.crash) || {};
    // ★Task507：分析字段可视化（ame273_popup / plcrashview 双通道实时分析）
    const ame507a = (c.analysis && typeof c.analysis === 'object') ? c.analysis : null;
    const ame507cat = ame507a ? String(ame507a.category || ame507a.category_en || ame507a.crashType || '') : '';
    const ame507head = ame507a ? String(ame507a.headline || '') : '';
    const ame507fix = ame507a ? String(ame507a.fix || '') : '';
    const line = typeTag('crash') + ' <b>#' + r.id + '</b> ' +
      esc((r.received_at || '').slice(5, 19).replace('T', ' ')) +
      ' · ' + esc(r.project || DEFAULT_PROJECT) + ' · v' + esc(r.app_version || '?') +
      ' · ' + esc(String(c.kind || '?')) + (c.signal ? ' · ' + esc(String(c.signal)) : '') +
      (c.isOOM ? ' · OOM' : '') +
      (ame507cat ? ' · ' + esc(ame507cat.slice(0, 48)) : '');
    return `<details style="background:rgba(255,84,112,.05);border:1px solid rgba(255,84,112,.15);border-radius:12px;padding:10px 14px;margin-top:8px"><summary>${line}</summary>
${c.reason ? '<div class="mut" style="margin-top:8px;word-break:break-all">' + esc(String(c.reason).slice(0, 400)) + '</div>' : ''}
${c.header ? '<div class="mut2" style="margin-top:4px;word-break:break-all">' + esc(String(c.header).slice(0, 160)) + '</div>' : ''}
${ame507a ? '<div class="mut" style="margin-top:6px;word-break:break-all"><b>分析</b>' + (ame507a.source ? '（' + esc(String(ame507a.source)) + '）' : '') + '：' + esc(ame507head.slice(0, 240)) + (ame507fix ? '<br><b>建议</b>：' + esc(ame507fix.slice(0, 240)) : '') + (Array.isArray(ame507a.details) && ame507a.details.length ? '<br><b>细节</b>：' + esc(ame507a.details.slice(0, 6).map((x) => String(x).slice(0, 160)).join(' | ')) : '') + '</div>' : ''}
<pre>${esc(prettyJson(r.crash, r.crash || '{}'))}</pre></details>`;
  }).join('');

  const hidk = auth.via === 'key' && auth.key ? '<input type="hidden" name="key" value="' + esc(auth.key) + '">' : '';
  const filter = `<form method="get" action="/admin" class="inline">${hidk}<input type="hidden" name="tab" value="crashes">
<select name="p"><option value="">全部项目</option>${projects.map((p) => '<option value="' + esc(p.slug) + '"' + (o.project === p.slug ? ' selected' : '') + '>' + esc(p.slug) + '</option>').join('')}</select>
<select name="d"><option value="">全部时间</option><option value="1"${o.days === 1 ? ' selected' : ''}>24 小时</option><option value="7"${o.days === 7 ? ' selected' : ''}>7 天</option><option value="30"${o.days === 30 ? ' selected' : ''}>30 天</option></select>
<button class="btn">筛选</button> <span class="mut">最近 ${list.length} 条崩溃（上限 150）</span></form>`;

  return htmlPage(pageShell('crashes', auth, url, `<div class="card">${filter}${head}</div>
<div class="card"><h2>崩溃清单<i>点开看完整结构化载荷（kind/信号/OOM/归因/原文头尾）</i></h2>${listHtml || ''}</div>`));
}

// —— 设备 ——
async function tabDevices(env, auth, url) {
  const project = (url.searchParams.get('p') || '').slice(0, 32);
  const dev = (url.searchParams.get('dev') || '').slice(0, 64);
  const projects = await qProjects(env);

  if (dev) {
    const evs = await qDeviceEvents(env, dev, project, 80);
    const n = evs.length;
    const ses = evs.filter((r) => r.type === 'session').length;
    const crs = evs.filter((r) => r.type === 'crash').length;
    const lastSes = evs.find((r) => r.type === 'session');
    const first = n ? evs[evs.length - 1].received_at : '';
    const last = n ? evs[0].received_at : '';
    const snap = lastSes ? `<div class="grid2">
<div class="card"><h2>最近一次会话快照<i>环境 / 语言</i></h2><pre>${esc(prettyJson(JSON.stringify({ environment: parseJsonSafe(lastSes.environment), language: parseJsonSafe(lastSes.language), app_version: lastSes.app_version, build_tag: lastSes.build_tag, received_at: lastSes.received_at }), '{}'))}</pre></div>
<div class="card"><h2>最近一次会话设置<i>白名单档位</i></h2><pre>${esc(prettyJson(lastSes.settings, lastSes.settings || '{}'))}</pre></div></div>` : '';
    const evHtml = evs.map((r) => {
      const sum = typeTag(r.type) + ' <b>#' + r.id + '</b> ' + esc((r.received_at || '').slice(5, 19).replace('T', ' ')) +
        ' · v' + esc(r.app_version || '?') + (r.crash && r.type === 'crash' ? ' · ' + esc(String((parseJsonSafe(r.crash) || {}).kind || '?')) : '');
      return `<details style="background:rgba(255,255,255,.04);border:1px solid rgba(255,255,255,.08);border-radius:12px;padding:10px 14px;margin-top:8px"><summary>${sum}</summary><pre>${esc(evJson(r))}</pre></details>`;
    }).join('');
    return htmlPage(pageShell('devices', auth, url, `
<div class="card"><h2>设备 ${esc(dev.slice(0, 13))}…<i>近 ${n} 条（上限 80）</i></h2>
<div class="chips"><span class="chip">事件 <b>${n}</b></span><span class="chip">会话 <b>${ses}</b></span>
<span class="chip warn">崩溃 <b>${crs}</b></span><span class="chip">首见 <b>${esc((first || '').slice(0, 10))}</b></span>
<span class="chip">最近 <b>${esc((last || '').slice(0, 19).replace('T', ' '))}</b></span></div>
<div style="margin-top:10px"><a class="btn" href="${tabQ(auth, 'devices', { p: project })}">返回设备列表</a></div></div>
${snap}
<div class="card"><h2>该设备事件流</h2>${evHtml || '<div class="empty">该设备暂无事件</div>'}</div>`));
  }

  const devs = await qDevices(env, { project }, 200);
  const latest = await qLatestSessions(env, { project });
  const byAnon = new Map(latest.map((r) => [r.anon_id, r]));
  const rows = devs.map((d) => {
    const s = byAnon.get(d.anon_id) || {};
    return `<tr class="trow"><td><a style="color:#7fdcff;text-decoration:none" href="${tabQ(auth, 'devices', { p: project, dev: d.anon_id })}">${esc((d.anon_id || '').slice(0, 8))}…</a></td>
<td>${esc(envOne(s.environment, 'device') || '—')}</td><td>${esc(envOne(s.environment, 'os') || '—')}</td>
<td>${esc(langOne(s.language) || '—')}</td><td>${esc(s.app_version || '—')}</td>
<td>${d.n}</td><td>${d.ses || 0}</td><td>${d.crs ? '<span style="color:#ff8ba0">' + d.crs + '</span>' : '0'}</td>
<td>${esc((d.first || '').slice(0, 10))}</td><td>${esc((d.last || '').slice(0, 19).replace('T', ' '))}</td></tr>`;
  }).join('');
  const hidk = auth.via === 'key' && auth.key ? '<input type="hidden" name="key" value="' + esc(auth.key) + '">' : '';
  const filter = `<form method="get" action="/admin" class="inline">${hidk}<input type="hidden" name="tab" value="devices">
<select name="p"><option value="">全部项目</option>${projects.map((p) => '<option value="' + esc(p.slug) + '"' + (project === p.slug ? ' selected' : '') + '>' + esc(p.slug) + '</option>').join('')}</select>
<button class="btn">筛选</button> <span class="mut">${devs.length} 台设备（按最近活跃排序，上限 200）</span></form>`;
  return htmlPage(pageShell('devices', auth, url, `<div class="card">${filter}
<table><tr><th>匿名 ID</th><th>机型</th><th>系统</th><th>语言</th><th>版本</th><th>事件</th><th>会话</th><th>崩溃</th><th>首见</th><th>最近</th></tr>
${rows || '<tr><td colspan="10">暂无设备</td></tr>'}</table></div>`));
}

// —— 项目（多项目管理面）——
async function tabProjects(env, auth, url) {
  const projects = await qProjects(env);
  const stats = await qProjectStats(env);
  const tokens = await qAllTokens(env);
  const statBy = new Map(stats.map((s) => [s.p, s]));
  const tokBy = new Map();
  for (const t of tokens) { if (!tokBy.has(t.project)) tokBy.set(t.project, []); tokBy.get(t.project).push(t); }

  const msg = url.searchParams.get('msg') || '';
  const err = url.searchParams.get('err') || '';
  const newtok = url.searchParams.get('newtok') || '';
  const banner = (msg ? '<div class="banner">' + esc(msg) + '</div>' : '') +
    (err ? '<div class="banner err">' + esc(err) + '</div>' : '') +
    (newtok ? '<div class="banner">新令牌已签发（仅此一次完整显示，请立即复制保存）：<br><code>' + esc(newtok) + '</code></div>' : '');

  const hidk = () => (auth.via === 'key' && auth.key ? '<input type="hidden" name="key" value="' + esc(auth.key) + '">' : '');

  const cards = projects.map((p) => {
    const s = statBy.get(p.slug) || {};
    const toks = tokBy.get(p.slug) || [];
    const tokHtml = toks.map((t) =>
      `<tr class="trow"><td><code>${esc(maskToken(t.token))}</code></td><td>${esc(t.label || '—')}</td>` +
      `<td>${t.enabled ? '<span class="tag tag-ses">启用</span>' : '<span class="tag tag-crash">已吊销</span>'}</td>` +
      `<td>${esc((t.created_at || '').slice(0, 19).replace('T', ' '))}</td>` +
      `<td>${t.enabled ? `<form method="post" action="/admin/project/token/revoke" class="inline">${hidk()}<input type="hidden" name="token" value="${esc(t.token)}"><input type="hidden" name="confirm" value="${esc(p.slug)}"><button class="btn warn">吊销</button></form>` : '—'}</td></tr>`
    ).join('');
    return `<div class="pcard" style="flex:1 1 100%">
<div style="display:flex;gap:10px;align-items:baseline;flex-wrap:wrap"><b style="font-size:16px">${esc(p.name)}</b><span class="tag tag-proj">${esc(p.slug)}</span>${p.enabled ? '' : '<span class="tag tag-crash">停用</span>'}</div>
<div class="pm">${s.n || 0} 事件 · ${s.devs || 0} 设备 · 最近 ${esc((s.last || '—').slice(0, 19).replace('T', ' '))} · 创建 ${esc((p.created_at || '').slice(0, 10))}</div>
${p.note ? '<div class="mut">' + esc(p.note) + '</div>' : ''}
<table><tr><th>令牌</th><th>备注</th><th>状态</th><th>签发时间</th><th>操作</th></tr>${tokHtml || '<tr><td colspan="5">暂无令牌 —— 签发一枚开始接入</td></tr>'}</table>
<form method="post" action="/admin/project/token/new" class="inline" style="margin-top:10px">${hidk()}<input type="hidden" name="project" value="${esc(p.slug)}">
<input name="label" placeholder="令牌备注（如 android-v2）" style="width:200px"><button class="btn">签发新令牌</button></form>
</div>`;
  }).join('');

  const danger = `<div class="card"><h2>清理与删除<i>不可逆操作，均需确认字段</i></h2>
<div class="grid2">
<form method="post" action="/admin/purge" class="stack">${hidk()}<input type="hidden" name="scope" value="selftest"><input type="hidden" name="confirm" value="YES">
<label class="mut">清除自测数据（anon_id 以 selftest 开头的行）</label><button class="btn warn">清除 selftest</button></form>
<form method="post" action="/admin/purge" class="stack">${hidk()}<input type="hidden" name="scope" value="older">
<label class="mut">按保留期清理（删除 N 天前的全部事件，D1 容量治理）</label>
<input type="hidden" name="confirm" value="YES"><input name="days" placeholder="天数，如 180" style="max-width:200px"><button class="btn warn">按期清理</button></form>
<form method="post" action="/admin/purge" class="stack">${hidk()}<input type="hidden" name="scope" value="project">
<label class="mut">清空某项目全部事件（项目与令牌保留）</label>
<select name="project" style="max-width:240px">${projects.map((p) => '<option value="' + esc(p.slug) + '">' + esc(p.slug) + '</option>').join('')}</select><button class="btn warn">清空该项目事件</button></form>
<form method="post" action="/admin/project/delete" class="stack">${hidk()}
<label class="mut">删除整个项目（事件 + 令牌 + 注册行；确认框填项目 slug）</label>
<select name="slug" id="delsel" style="max-width:240px">${projects.map((p) => '<option value="' + esc(p.slug) + '">' + esc(p.slug) + '</option>').join('')}</select>
<input name="confirm" placeholder="输入项目 slug 确认" style="max-width:240px"><button class="btn warn">彻底删除项目</button></form>
</div></div>`;

  return htmlPage(pageShell('projects', auth, url, banner + `
<div style="display:flex;flex-direction:column;gap:0">${cards}</div>
<div class="card"><h2>创建新项目<i>slug 全小写字母/数字/连字符，创建后签发令牌即可接入（见接入文档）</i></h2>
<form method="post" action="/admin/project/create" class="stack">${hidk()}
<input name="slug" placeholder="slug（如 my-android-app）" style="max-width:280px">
<input name="name" placeholder="项目名称（如 我的安卓应用）" style="max-width:280px">
<input name="note" placeholder="备注（可选）" style="max-width:280px">
<button class="btn">创建项目</button></form></div>
${danger}`));
}

// —— 接入文档 ——
function tabDocs(auth, url) {
  const ENDPOINT = 'https://feedback.mysv.dpdns.org/ingest';
  const snip = {
    curl: [
      'curl -X POST ' + ENDPOINT + ' \\',
      '  -H "Authorization: Bearer <项目令牌>" \\',
      '  -H "Content-Type: application/json" \\',
      "  -d '{\"type\":\"session\",\"app\":\"myapp-android\",\"appVersion\":\"0.1.0\",",
      '    "appBuild":"3","buildTag":"ci-20260101","ts":"<ISO8601>",',
      '    "anonId":"<随机UUID·本地持久化>",',
      '    "environment":{"device":"Pixel 8","os":"Android 15","ramMB":8192},',
      '    "language":{"app":"zh","system":["zh-CN","en-US"]},',
      '    "settings":{"feature_x":1,"theme":"dark"}}\'',
    ].join('\n'),
    node: [
      "await fetch('" + ENDPOINT + "', {",
      "  method: 'POST',",
      "  headers: { 'content-type': 'application/json', authorization: 'Bearer <项目令牌>' },",
      "  body: JSON.stringify({ type: 'session', app: 'myapp', appVersion: '0.1.0',",
      "    anonId: uuid, environment: { device: '…', os: '…' }, settings: { feature_x: 1 } }),",
      '});',
    ].join('\n'),
    py: [
      'import requests, uuid',
      'requests.post("' + ENDPOINT + '",',
      '    headers={"Authorization": "Bearer <项目令牌>"},',
      '    json={"type": "session", "app": "myapp", "appVersion": "0.1.0",',
      '          "anonId": str(uuid.uuid4()),',
      '          "environment": {"device": "…", "os": "…"},',
      '          "settings": {"feature_x": 1}}, timeout=12)',
    ].join('\n'),
    swift: [
      'var req = URLRequest(url: URL(string: "' + ENDPOINT + '")!)',
      'req.httpMethod = "POST"',
      'req.setValue("application/json", forHTTPHeaderField: "Content-Type")',
      'req.setValue("Bearer <项目令牌>", forHTTPHeaderField: "Authorization")',
      'req.httpBody = try JSONSerialization.data(withJSONObject: [',
      '    "type": "session", "app": "myapp-ios", "appVersion": "0.1.0",',
      '    "anonId": UUID().uuidString, "environment": ["device": "…", "os": "…"]])',
    ].join('\n'),
    java: [
      'HttpURLConnection c = (HttpURLConnection) new URL("' + ENDPOINT + '").openConnection();',
      'c.setRequestMethod("POST");',
      'c.setRequestProperty("Content-Type", "application/json");',
      'c.setRequestProperty("Authorization", "Bearer <项目令牌>");',
      'c.setDoOutput(true);',
      'c.getOutputStream().write(jsonBytes);  // {"type":"session","app":"myapp",...}',
    ].join('\n'),
  };
  const pre = (s) => '<pre>' + esc(s) + '</pre>';

  const contract = `<table><tr><th>字段</th><th>类型</th><th>上限</th><th>说明</th></tr>
<tr><td><code>type</code></td><td>string</td><td>24</td><td><b>必填</b>。session / crash / ping 或自定义类型</td></tr>
<tr><td><code>app</code></td><td>string</td><td>32</td><td>项目内子应用标识（prisma2 传 "prisma2"；可选）</td></tr>
<tr><td><code>appVersion</code></td><td>string</td><td>24</td><td>应用版本号</td></tr>
<tr><td><code>appBuild</code></td><td>string</td><td>16</td><td>构建号</td></tr>
<tr><td><code>buildTag</code></td><td>string</td><td>64</td><td>构建谱系标签（如 CI 代际）</td></tr>
<tr><td><code>ts</code></td><td>string</td><td>40</td><td>事件时间 ISO8601（服务端另存接收时间）</td></tr>
<tr><td><code>anonId</code></td><td>string</td><td>64</td><td>匿名设备 ID：随机 UUID，本地持久化，<b>永不</b>含账号/硬件序列号</td></tr>
<tr><td><code>environment</code></td><td>object</td><td>1KB</td><td>环境快照：device / os / ramMB…</td></tr>
<tr><td><code>language</code></td><td>object</td><td>256B</td><td>语言：app（应用内覆盖）/ system[]（系统偏好）</td></tr>
<tr><td><code>settings</code></td><td>object</td><td>6KB</td><td>设置项白名单快照（仅布尔/数值/明确安全的短字符串）</td></tr>
<tr><td><code>crash</code></td><td>object</td><td>12KB</td><td>type=crash 时：kind / signal / isOOM / blamedRenderer / problematicFrame / file / header / reason / analysis（结构化崩溃分析：Task507 双通道 ame273_popup 二次启动弹窗 + plcrashview 崩溃页；source/exitCode/category/headline/fix/details…；顶层同名字段亦可，服务端合并）</td></tr>
<tr><td><code>extra</code></td><td>any</td><td>2KB</td><td>扩展槽（JSON 化存储）</td></tr></table>`;

  const apiRef = `<table><tr><th>端点</th><th>参数</th><th>返回</th></tr>
<tr><td><code>GET /api/v1/summary</code></td><td>days · project</td><td>KPI + 时间线 + 新设备/日 + 项目榜</td></tr>
<tr><td><code>GET /api/v1/events</code></td><td>project · type · ver · anon · days · page · per</td><td>分页事件（含结构化列）</td></tr>
<tr><td><code>GET /api/v1/devices</code></td><td>project · limit</td><td>设备榜（首见/最近/计数）</td></tr>
<tr><td><code>GET /api/v1/projects</code></td><td>—</td><td>项目与令牌列表（令牌打码）</td></tr></table>
<p class="mut" style="margin-top:8px">鉴权与后台一致：<code>Authorization: Bearer &lt;后台密码&gt;</code> 或 <code>?key=&lt;后台密码&gt;</code>。</p>`;

  return htmlPage(pageShell('docs', auth, url, `
<div class="card docsec"><h2>新项目接入 · 三步走</h2>
<ul><li><b>① 建项目</b>：「项目」页 → 创建项目（slug 即项目命名空间）</li>
<li><b>② 签令牌</b>：项目卡内「签发新令牌」→ 令牌<b>仅创建时完整显示一次</b></li>
<li><b>③ 埋上报</b>：按下方契约 POST <code>/ingest</code>，令牌即项目归属（客户端 payload 无法指定/伪造项目）</li></ul>
<p class="mut">上报后数据立即出现在总览/事件流/设备/崩溃各视图（可按项目筛选）；老令牌（启动器内置）自动归属 <code>prisma2</code>。</p></div>
<div class="card docsec"><h2>上报契约<i>POST /ingest · X-IndieFeedback-Token 或 Authorization: Bearer · application/json</i></h2>${contract}
<p class="mut2" style="margin-top:8px">匿名红线：无账号、无文件路径、无用户名、无 IP 存储、无个人数据；服务端逐字段截断；路径类字段出站前应由客户端自行打码（参考启动器 AmeTelemetry 的 POJAV_HOME → ~ 消毒）。</p></div>
<div class="card docsec"><h2>代码片段</h2><h3>curl</h3>${pre(snip.curl)}<h3>Node.js</h3>${pre(snip.node)}<h3>Python</h3>${pre(snip.py)}<h3>Swift (iOS)</h3>${pre(snip.swift)}<h3>Java (Android)</h3>${pre(snip.java)}</div>
<div class="card docsec"><h2>JSON API v1<i>给未来的看板 / 脚本 / 其他项目消费</i></h2>${apiRef}</div>
<div class="card docsec"><h2>运维备忘</h2>
<ul><li>后台三通道：<code>/admin</code> 登录（7 天会话）/ <code>?key=</code> 直链 / <code>Bearer</code> API</li>
<li>清理工具：项目页「清理与删除」——selftest 行清除 / 按保留期清理 / 清空项目事件 / 删除项目</li>
<li>部署绑定：<code>DB</code>(D1) + <code>INGEST_TOKEN</code>(legacy 令牌→prisma2) + <code>ADMIN_KEY</code>，密钥仅存 Cloudflare，源码零字面量</li>
<li>健康检查：<code><a style="color:#7fdcff" href="/health">/health</a></code> → schema:3 即 v3 生效</li></ul></div>`));
}

// ══════════════════════════ M7 · JSON API v1 ══════════════════════════

function apiFilter(url) {
  return {
    project: (url.searchParams.get('project') || '').slice(0, 32),
    type: (url.searchParams.get('type') || '').slice(0, 24),
    ver: (url.searchParams.get('ver') || '').slice(0, 24),
    anon: (url.searchParams.get('anon') || '').slice(0, 64),
    days: clampDays(url.searchParams.get('days'), 0),
  };
}

async function apiSummary(env, url) {
  const days = clampDays(url.searchParams.get('days'), 30);
  const o = { project: apiFilter(url).project };
  const kpis = await qKpis(env, o);
  const timeline = await qTimeline(env, days, o);
  const newdev = await qNewDevices(env, days, o);
  const projStats = await qProjectStats(env);
  return json({ generated_at: nowISO(), days, project: o.project || null, kpis, timeline, new_devices: newdev, project_stats: projStats });
}

async function apiEvents(env, url) {
  const o = apiFilter(url);
  const page = Math.max(1, parseInt(url.searchParams.get('page') || '1', 10) || 1);
  const per = Math.min(200, Math.max(1, parseInt(url.searchParams.get('per') || '50', 10) || 50));
  const { total, rows } = await qEventsPage(env, o, page, per);
  return json({ generated_at: nowISO(), total, page, per, rows });
}

async function apiDevices(env, url) {
  const o = { project: apiFilter(url).project };
  const limit = parseInt(url.searchParams.get('limit') || '200', 10) || 200;
  const devs = await qDevices(env, o, limit);
  const latest = await qLatestSessions(env, o);
  const byAnon = new Map(latest.map((r) => [r.anon_id, r]));
  return json({
    generated_at: nowISO(),
    rows: devs.map((d) => {
      const s = byAnon.get(d.anon_id) || {};
      return { ...d, device: envOne(s.environment, 'device') || null, os: envOne(s.environment, 'os') || null, language: langOne(s.language) || null, app_version: s.app_version || null };
    }),
  });
}

async function apiProjects(env) {
  const projects = await qProjects(env);
  const tokens = await qAllTokens(env);
  return json({
    generated_at: nowISO(),
    projects,
    tokens: tokens.map((t) => ({ project: t.project, token_masked: maskToken(t.token), label: t.label, enabled: !!t.enabled, created_at: t.created_at })),
  });
}

// ══════════════════════════ M8 · 管理面 POST ══════════════════════════

function seeOther(auth, params) {
  const sp = new URLSearchParams();
  for (const [k, v] of Object.entries(params)) if (v) sp.set(k, v);
  if (auth && auth.via === 'key' && auth.key) sp.set('key', auth.key);
  const q = sp.toString();
  return new Response(null, { status: 303, headers: { location: '/admin' + (q ? '?' + q : '') } });
}

function plain(status, text) {
  return new Response(text, { status, headers: { 'content-type': 'text/plain; charset=utf-8' } });
}

async function handleAdminPost(env, request, url) {
  const path = url.pathname.replace(/\/+$/, '') || '/';
  let form = null;
  try { form = await request.formData(); } catch (e) { /* 非 form POST */ }
  const fv = (k) => String((form && form.get(k)) || '').trim();

  if (path === '/admin/login') {
    const pw = String((form && form.get('password')) || '');
    if (pw && pw === env.ADMIN_KEY) {
      const h = await sha256hex('ame505|' + env.ADMIN_KEY);
      const next = fv('next');
      const target = next.startsWith('/') && !next.startsWith('//') ? next : '/admin';
      return new Response(null, { status: 303, headers: {
        location: target,
        'set-cookie': COOKIE_NAME + '=' + h + '; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=604800',
      } });
    }
    return new Response(loginPage(null, url, '密码不对，再试一次'), {
      status: 200, headers: { 'content-type': 'text/html; charset=utf-8', ...CORS } });
  }

  const auth = await authCtx(request, url, env, fv('key'));
  if (!auth.ok) return plain(401, '401 unauthorized');

  if (path === '/admin/project/create') {
    const slug = fv('slug').toLowerCase();
    if (!SLUG_RE.test(slug)) return seeOther(auth, { tab: 'projects', err: 'slug 不合法（2-32 位小写字母/数字/连字符/下划线）' });
    try {
      await env.DB.prepare(
        `INSERT INTO projects (slug, name, note, enabled, created_at) VALUES (?1, ?2, ?3, 1, ?4)`
      ).bind(slug, fv('name') || slug, fv('note').slice(0, 200), nowISO()).run();
      return seeOther(auth, { tab: 'projects', msg: '项目 ' + slug + ' 已创建 —— 签发一枚令牌开始接入' });
    } catch (e) {
      return seeOther(auth, { tab: 'projects', err: '创建失败（slug 已存在？）' });
    }
  }

  if (path === '/admin/project/token/new') {
    const project = fv('project');
    const ex = await env.DB.prepare(`SELECT slug FROM projects WHERE slug = ?1`).bind(project).first();
    if (!ex) return seeOther(auth, { tab: 'projects', err: '项目不存在' });
    const tok = newToken();
    await env.DB.prepare(
      `INSERT INTO ingest_tokens (token, project, label, enabled, created_at) VALUES (?1, ?2, ?3, 1, ?4)`
    ).bind(tok, project, fv('label').slice(0, 48), nowISO()).run();
    return seeOther(auth, { tab: 'projects', msg: '令牌已签发（' + project + '）', newtok: tok });
  }

  if (path === '/admin/project/token/revoke') {
    const tok = fv('token');
    const confirm = fv('confirm');
    const row = await env.DB.prepare(`SELECT project FROM ingest_tokens WHERE token = ?1`).bind(tok).first();
    if (!row || row.project !== confirm) return seeOther(auth, { tab: 'projects', err: '吊销失败（令牌与确认项目不匹配）' });
    await env.DB.prepare(`UPDATE ingest_tokens SET enabled = 0 WHERE token = ?1`).bind(tok).run();
    return seeOther(auth, { tab: 'projects', msg: '令牌已吊销（' + row.project + '）' });
  }

  if (path === '/admin/project/delete') {
    const slug = fv('slug');
    const confirm = fv('confirm');
    if (slug === DEFAULT_PROJECT) return seeOther(auth, { tab: 'projects', err: '默认项目 prisma2 不可删除' });
    if (!slug || slug !== confirm) return seeOther(auth, { tab: 'projects', err: '删除失败（确认 slug 不匹配）' });
    const d1 = await env.DB.prepare(`DELETE FROM events WHERE project = ?1`).bind(slug).run();
    await env.DB.prepare(`DELETE FROM ingest_tokens WHERE project = ?1`).bind(slug).run();
    await env.DB.prepare(`DELETE FROM projects WHERE slug = ?1`).bind(slug).run();
    return seeOther(auth, { tab: 'projects', msg: '项目 ' + slug + ' 已删除（含事件 ' + ((d1 && d1.meta && d1.meta.changes) || 0) + ' 条与全部令牌）' });
  }

  if (path === '/admin/purge') {
    const scope = fv('scope');
    let n = 0;
    if (scope === 'selftest') {
      const r = await env.DB.prepare(`DELETE FROM events WHERE anon_id LIKE 'selftest%'`).run();
      n = (r && r.meta && r.meta.changes) || 0;
      return seeOther(auth, { tab: 'projects', msg: 'selftest 清理完成（' + n + ' 行）' });
    }
    if (scope === 'older') {
      const days = clampDays(fv('days'), 0);
      if (!days) return seeOther(auth, { tab: 'projects', err: '保留期天数不合法' });
      const r = await env.DB.prepare(`DELETE FROM events WHERE received_at < ?1`).bind(cutoffISO(days)).run();
      n = (r && r.meta && r.meta.changes) || 0;
      return seeOther(auth, { tab: 'projects', msg: '已清理 ' + days + ' 天前事件（' + n + ' 行）' });
    }
    if (scope === 'project') {
      const project = fv('project');
      if (!project) return seeOther(auth, { tab: 'projects', err: '未选择项目' });
      const r = await env.DB.prepare(`DELETE FROM events WHERE project = ?1`).bind(project).run();
      n = (r && r.meta && r.meta.changes) || 0;
      return seeOther(auth, { tab: 'projects', msg: '项目 ' + project + ' 事件已清空（' + n + ' 行；令牌保留）' });
    }
    return seeOther(auth, { tab: 'projects', err: '未知清理范围' });
  }

  return json({ error: 'not found' }, 404);
}

// ══════════════════════════ M9 · 导出 ══════════════════════════

const CSV_HEAD = ['id', 'received_at', 'ts', 'type', 'project', 'app', 'app_version', 'app_build',
  'build_tag', 'anon_id', 'environment', 'language', 'settings', 'crash', 'extra'];

function q(v) { return '"' + String(v ?? '').replace(/"/g, '""') + '"'; }

async function csvResponse(env, url) {
  await ensureSchema(env);
  const f = filt({ project: (url.searchParams.get('project') || url.searchParams.get('p') || '').slice(0, 32),
    type: (url.searchParams.get('type') || url.searchParams.get('t') || '').slice(0, 24),
    days: clampDays(url.searchParams.get('days') || url.searchParams.get('d'), 0) });
  const rows = (await env.DB.prepare(
    `SELECT id, received_at, ts, type, project, app, app_version, app_build, build_tag, anon_id, environment, language, settings, crash, extra
     FROM events` + f.where + ` ORDER BY id DESC LIMIT 5000`
  ).bind(...f.args).all()).results;
  const body = '\ufeff' + CSV_HEAD.join(',') + '\n' +
    rows.map((r) => CSV_HEAD.map((h) => q(r[h])).join(',')).join('\n');
  return new Response(body, {
    headers: { 'content-type': 'text/csv; charset=utf-8',
      'content-disposition': 'attachment; filename="indie-feedback-export.csv"', ...CORS },
  });
}

async function jsonResponse(env, url) {
  await ensureSchema(env);
  const f = filt({ project: (url.searchParams.get('project') || url.searchParams.get('p') || '').slice(0, 32),
    type: (url.searchParams.get('type') || url.searchParams.get('t') || '').slice(0, 24),
    days: clampDays(url.searchParams.get('days') || url.searchParams.get('d'), 0) });
  const rows = (await env.DB.prepare(
    `SELECT id, received_at, ts, type, project, app, app_version, app_build, build_tag, anon_id, environment, language, settings, crash, extra
     FROM events` + f.where + ` ORDER BY id DESC LIMIT 2000`
  ).bind(...f.args).all()).results;
  return json({ generated_at: nowISO(), count: rows.length, rows });
}

// ══════════════════════════ M10 · router ══════════════════════════

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, '') || '/';

    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: {
        ...CORS,
        'access-control-allow-methods': 'GET,POST,OPTIONS',
        'access-control-allow-headers': 'content-type,authorization,x-indiefeedback-token',
      } });
    }

    if (request.method === 'GET' && path === '/health') {
      let db = 'down';
      let nproj = 0;
      try {
        await ensureSchema(env);
        await env.DB.prepare('SELECT 1').first();
        db = 'up';
        nproj = (await env.DB.prepare(`SELECT COUNT(*) AS n FROM projects`).first()).n;
      } catch (e) {}
      return json({ ok: true, service: 'indie-feedback', schema: 3, version: 'v3.0.0', db, projects: nproj });
    }

    if (request.method === 'POST' && path === '/ingest') return handleIngest(env, request);

    if (path === '/admin' || path.startsWith('/admin/')) {
      if (request.method === 'POST') return handleAdminPost(env, request, url);
      if (request.method !== 'GET') return json({ error: 'method not allowed' }, 405);
      if (path === '/admin/logout') {
        return new Response(loginPage(null, url, ''), { status: 200, headers: {
          'content-type': 'text/html; charset=utf-8', ...CORS,
          'set-cookie': COOKIE_NAME + '=; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=0' } });
      }
      const auth = await authCtx(request, url, env, '');
      const fmt = (url.searchParams.get('format') || '').toLowerCase();
      if (!auth.ok) {
        if (fmt) return plain(401, '401 unauthorized');
        return new Response(loginPage(null, url, url.searchParams.get('key') ? '密码不对（key 通道校验失败）' : ''), {
          status: 200, headers: { 'content-type': 'text/html; charset=utf-8', ...CORS } });
      }
      await ensureSchema(env);
      if (fmt === 'csv') return csvResponse(env, url);
      if (fmt === 'json') return jsonResponse(env, url);
      const tab = url.searchParams.get('tab') || 'overview';
      if (tab === 'events') return tabEvents(env, auth, url);
      if (tab === 'crashes') return tabCrashes(env, auth, url);
      if (tab === 'devices') return tabDevices(env, auth, url);
      if (tab === 'projects') return tabProjects(env, auth, url);
      if (tab === 'docs') return tabDocs(auth, url);
      return tabOverview(env, auth, url);
    }

    if (path.startsWith('/api/v1/')) {
      if (request.method !== 'GET') return json({ error: 'method not allowed' }, 405);
      const auth = await authCtx(request, url, env, '');
      if (!auth.ok) return json({ error: 'unauthorized' }, 401);
      await ensureSchema(env);
      const sub = path.slice('/api/v1/'.length).replace(/\/+$/, '');
      if (sub === 'summary') return apiSummary(env, url);
      if (sub === 'events') return apiEvents(env, url);
      if (sub === 'devices') return apiDevices(env, url);
      if (sub === 'projects') return apiProjects(env);
      return json({ error: 'not found', available: ['summary', 'events', 'devices', 'projects'] }, 404);
    }

    return json({ error: 'not found' }, 404);
  },
};
