// Task504 · IndieFeedback 遥测接收端 v2（Cloudflare Worker，单文件模块 Worker）。
// 部署绑定（密钥只在 Cloudflare 侧，绝不入仓库）：
//   DB           -> D1 数据库 indie-feedback-db
//   INGEST_TOKEN -> 客户端上报令牌（随 IPA 分发；前缀字面量不入本文件）
//   ADMIN_KEY    -> 后台访问密钥（仅持有者可见；/admin?key=... 或 Bearer）
// 路由：
//   POST /ingest                 上报（X-IndieFeedback-Token 或 Bearer 校验）
//   GET  /health                 健康检查（含 schema 自举）
//   GET  /admin?key=...          可视化分析台 v2（KPI/时间线/设备/系统/语言/
//                                版本/崩溃分型/设置画像/原始记录，零 CDN 依赖）
//   GET  /admin?key=...&format=csv    全量 CSV 导出（≤5000 行，Excel 友好 BOM）
//   GET  /admin?key=...&format=json   全量 JSON 导出（≤2000 行）
// 客户端契约（Natives/AmeTelemetry.m）：session = type/appVersion/appBuild/
//   anonId/ts/environment/language/settings；crash = type/kind/signal/isOOM/
//   blamedRenderer/problematicFrame(/file/header/reason) —— v2 起 crash 事件
//   的结构化分型字段收敛进 crash 列 JSON（v1 白名单丢字段的实锤修复）。
//   服务端逐字段截断入库；schema 自举（CREATE TABLE IF NOT EXISTS + 索引，
//   每 isolate 一次），空库开箱即用。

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

const MAX = { type: 24, appVersion: 24, appBuild: 16, anonId: 64, ts: 40,
  environment: 512, language: 256, settings: 4096, crash: 8192, extra: 1024 };

const SCHEMA = [
  `CREATE TABLE IF NOT EXISTS events (id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT, app_version TEXT, app_build TEXT, anon_id TEXT, ts TEXT, environment TEXT, language TEXT, settings TEXT, crash TEXT, extra TEXT, received_at TEXT)`,
  `CREATE INDEX IF NOT EXISTS idx_events_received ON events(received_at)`,
  `CREATE INDEX IF NOT EXISTS idx_events_type ON events(type)`,
];

let _schemaReady = false;
async function ensureSchema(env) {
  if (_schemaReady) return;
  await env.DB.batch(SCHEMA.map((s) => env.DB.prepare(s)));
  _schemaReady = true;
}

function q(v) {
  return '"' + String(v ?? '').replace(/"/g, '""') + '"';
}

const CSV_HEAD = ['id', 'received_at', 'ts', 'type', 'app_version', 'app_build',
  'anon_id', 'environment', 'language', 'settings', 'crash', 'extra'];

async function csvResponse(env) {
  await ensureSchema(env);
  const rows = (await env.DB.prepare(
    `SELECT id, received_at, ts, type, app_version, app_build, anon_id, environment, language, settings, crash, extra
     FROM events ORDER BY id DESC LIMIT 5000`).all()).results;
  const body = '\ufeff' + CSV_HEAD.join(',') + '\n' +
    rows.map((r) => CSV_HEAD.map((h) => q(r[h])).join(',')).join('\n');
  return new Response(body, {
    headers: {
      'content-type': 'text/csv; charset=utf-8',
      'content-disposition': 'attachment; filename="indie-feedback-export.csv"',
      ...CORS,
    },
  });
}

async function jsonResponse(env) {
  await ensureSchema(env);
  const rows = (await env.DB.prepare(
    `SELECT id, received_at, ts, type, app_version, app_build, anon_id, environment, language, settings, crash, extra
     FROM events ORDER BY id DESC LIMIT 2000`).all()).results;
  return json({ generated_at: new Date().toISOString(), count: rows.length, rows });
}

// ── 分析台 v2（服务端聚合 SQL + 客户端分布聚合，手写内联图表零外部依赖）──
async function adminHtml(env, url) {
  await ensureSchema(env);
  const days = Math.min(365, Math.max(1, parseInt(url.searchParams.get('days') || '30', 10) || 30));
  const cutoff = new Date(Date.now() - days * 864e5).toISOString();

  const stats = (await env.DB.prepare(
    `SELECT type, COUNT(*) AS n, COUNT(DISTINCT anon_id) AS devs FROM events GROUP BY type`).all()).results;
  const total = (await env.DB.prepare(`SELECT COUNT(*) AS n FROM events`).first()).n;
  const devs = (await env.DB.prepare(`SELECT COUNT(DISTINCT anon_id) AS n FROM events`).first()).n;
  const last24 = (await env.DB.prepare(
    `SELECT COUNT(*) AS n FROM events WHERE received_at >= ?1`)
    .bind(new Date(Date.now() - 864e5).toISOString()).first()).n;
  const sessions = (stats.find((r) => r.type === 'session') || {}).n || 0;
  const crashes = (stats.find((r) => r.type === 'crash') || {}).n || 0;
  const timeline = (await env.DB.prepare(
    `SELECT substr(received_at, 1, 10) AS d,
            SUM(CASE WHEN type = 'crash' THEN 1 ELSE 0 END) AS c,
            SUM(CASE WHEN type != 'crash' THEN 1 ELSE 0 END) AS s
     FROM events WHERE received_at >= ?1 GROUP BY d ORDER BY d`).bind(cutoff).all()).results;
  const rows = (await env.DB.prepare(
    `SELECT id, received_at, type, app_version, app_build, anon_id, environment, language, settings, crash
     FROM events ORDER BY id DESC LIMIT 1000`).all()).results;

  const byDay = new Map(timeline.map((r) => [r.d, r]));
  const daysArr = [];
  for (let i = days - 1; i >= 0; i--) {
    const d = new Date(Date.now() - i * 864e5).toISOString().slice(0, 10);
    const r = byDay.get(d) || {};
    daysArr.push({ d, s: Number(r.s || 0), c: Number(r.c || 0) });
  }

  const payload = JSON.stringify({ days, total, devs, last24, sessions, crashes, timeline: daysArr, rows })
    .replace(/</g, '\\u003c');

  const recent = rows.slice(0, 50).map((r) => {
    let envS = '';
    try { envS = JSON.stringify(JSON.parse(r.environment || 'null')); } catch (e) { envS = r.environment || ''; }
    const set = r.settings ? esc(String(r.settings).slice(0, 160)) + (String(r.settings).length > 160 ? '…' : '') : '';
    const cr = r.crash ? esc(String(r.crash).slice(0, 200)) + (String(r.crash).length > 200 ? '…' : '') : '';
    return `<tr><td>${r.id}</td><td>${esc((r.received_at || '').slice(0, 19).replace('T', ' '))}</td>` +
      `<td><span class="tag ${r.type === 'crash' ? 'tag-crash' : 'tag-ses'}">${esc(r.type)}</span></td>` +
      `<td>${esc(r.app_version || '')}</td><td>${esc((r.anon_id || '').slice(0, 8))}…</td>` +
      `<td>${esc(envS || '')}</td><td>${set}</td><td>${cr}</td></tr>`;
  }).join('');

  const empty = total === 0;
  const html = `<!doctype html><html lang="zh"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Prisma 遥测分析台 · IndieFeedback</title><style>
*{box-sizing:border-box;margin:0;padding:0}
body{font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text","Segoe UI","PingFang SC","Noto Sans SC",sans-serif;
background:#0a0e17;color:#e8eaf2;min-height:100vh}
.bg{position:fixed;inset:0;z-index:-1;background:
radial-gradient(720px 420px at 12% -6%,rgba(109,92,255,.22),transparent 60%),
radial-gradient(680px 400px at 92% 4%,rgba(0,194,255,.14),transparent 60%),
radial-gradient(560px 420px at 50% 110%,rgba(255,84,112,.10),transparent 60%),#0a0e17}
.wrap{max-width:1120px;margin:0 auto;padding:28px 20px 48px}
.hdr{display:flex;flex-wrap:wrap;gap:12px;align-items:baseline;justify-content:space-between;margin-bottom:6px}
.brand{font-size:22px;font-weight:700;letter-spacing:.2px}
.brand b{background:linear-gradient(90deg,#8f7bff,#00c2ff);-webkit-background-clip:text;background-clip:text;color:transparent}
.sub{font-size:12.5px;color:#9aa3b8;margin-bottom:16px}
.actions{display:flex;gap:8px;flex-wrap:wrap}
.actions a{font-size:12.5px;color:#c7cdf0;text-decoration:none;padding:7px 13px;border-radius:10px;
border:1px solid rgba(255,255,255,.12);background:rgba(255,255,255,.05);transition:.15s}
.actions a:hover{background:rgba(255,255,255,.11);border-color:rgba(255,255,255,.24)}
.card{background:rgba(255,255,255,.045);border:1px solid rgba(255,255,255,.08);border-radius:16px;
padding:18px 20px;backdrop-filter:blur(12px);-webkit-backdrop-filter:blur(12px)}
.card h2{font-size:13.5px;font-weight:600;color:#aeb6cc;letter-spacing:.4px;margin-bottom:14px}
.card h2 i{font-style:normal;color:#6f7890;font-weight:400;font-size:11.5px;margin-left:6px}
.kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:12px;margin-bottom:14px}
.kpi{background:rgba(255,255,255,.045);border:1px solid rgba(255,255,255,.08);border-radius:16px;padding:16px 18px;position:relative;overflow:hidden}
.kpi:before{content:"";position:absolute;inset:0 0 auto 0;height:2px;background:linear-gradient(90deg,#8f7bff,#00c2ff);opacity:.85}
.kpi.kc:before{background:linear-gradient(90deg,#ff5470,#ff9a5a)}
.kpi b{display:block;font-size:26px;font-weight:700;letter-spacing:.3px}
.kpi span{font-size:11.5px;color:#9aa3b8;letter-spacing:.5px}
.grid2{display:grid;grid-template-columns:repeat(auto-fit,minmax(320px,1fr));gap:14px;margin-top:14px}
.wide{margin-top:14px}
.brow{display:flex;align-items:center;gap:10px;margin:9px 0}
.blab{width:132px;font-size:12.5px;color:#c7cdf0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;text-align:right;flex:none}
.btrack{flex:1;height:14px;border-radius:7px;background:rgba(255,255,255,.06);overflow:hidden}
.bfill{height:100%;border-radius:7px;background:linear-gradient(90deg,#6d5cff,#00c2ff);min-width:3px}
.bval{width:86px;font-size:11.5px;color:#8b93a8;flex:none;white-space:nowrap}
.tl{display:flex;align-items:flex-end;gap:3px;height:170px;padding-top:8px}
.tcol{flex:1;display:flex;flex-direction:column;justify-content:flex-end;height:100%;min-width:4px;border-radius:3px 3px 0 0;position:relative}
.tsess{background:linear-gradient(180deg,#00c2ff,#6d5cff);border-radius:3px 3px 0 0;min-height:2px}
.tcrash{background:#ff5470;border-radius:3px 3px 0 0}
.tzero{background:rgba(255,255,255,.05);height:2px;border-radius:1px}
.tlabs{display:flex;gap:3px;margin-top:6px}
.tlab{flex:1;min-width:4px;font-size:9.5px;color:#6f7890;text-align:center;white-space:nowrap;overflow:hidden}
.legend{display:flex;gap:16px;margin-top:10px;font-size:11.5px;color:#9aa3b8}
.dot{display:inline-block;width:9px;height:9px;border-radius:3px;margin-right:5px;vertical-align:-1px}
.chips{display:flex;flex-wrap:wrap;gap:8px}
.chip{font-size:12px;padding:6px 11px;border-radius:999px;border:1px solid rgba(255,255,255,.12);background:rgba(255,255,255,.05);color:#c7cdf0}
.chip b{color:#fff}
.chip.warn{border-color:rgba(255,84,112,.4);background:rgba(255,84,112,.10);color:#ffb3c0}
.tag{display:inline-block;font-size:10.5px;padding:2px 8px;border-radius:6px;letter-spacing:.4px}
.tag-ses{background:rgba(0,194,255,.14);color:#7fdcff}
.tag-crash{background:rgba(255,84,112,.16);color:#ff8ba0}
details summary{cursor:pointer;font-size:13px;color:#aeb6cc;user-select:none}
details summary:hover{color:#fff}
table{border-collapse:collapse;width:100%;margin-top:12px;font-size:11.5px}
th{background:rgba(255,255,255,.05);text-align:left;padding:7px 9px;font-size:10.5px;text-transform:uppercase;letter-spacing:.6px;color:#8b93a8}
td{padding:6px 9px;border-top:1px solid rgba(255,255,255,.06);max-width:230px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:#c7cdf0}
.empty{text-align:center;padding:46px 16px;color:#9aa3b8;font-size:14px}
.empty b{display:block;font-size:17px;color:#e8eaf2;margin-bottom:8px}
.ftr{margin-top:22px;text-align:center;font-size:11.5px;color:#6f7890}
@media(max-width:640px){.blab{width:92px;font-size:11px}.bval{width:64px;font-size:10.5px}.tl{height:120px}}
</style></head><body><div class="bg"></div><div class="wrap">
<div class="hdr"><div class="brand">Prisma 遥测分析台 · <b>IndieFeedback</b></div>
<div class="actions"><a href="?key=${esc(url.searchParams.get('key') || '')}&days=${days}">刷新</a>
<a href="?key=${esc(url.searchParams.get('key') || '')}&format=csv">导出 CSV</a>
<a href="?key=${esc(url.searchParams.get('key') || '')}&format=json">导出 JSON</a></div></div>
<div class="sub">匿名数据 · 无账号 · 无文件路径 · 无个人数据 · 启动器内默认开启，欢迎完成页与「设置 → 通用 → 隐私与诊断」均可一键关闭 · 统计窗口近 ${days} 天（UTC）</div>
${empty ? `<div class="card"><div class="empty"><b>暂无数据</b>首台设备上报后，这里的图表会自动点亮。健康检查：<a style="color:#7fdcff" href="/health">/health</a></div></div>` : `
<div class="kpis">
<div class="kpi"><b>${total}</b><span>上报总量</span></div>
<div class="kpi"><b>${devs}</b><span>独立匿名设备</span></div>
<div class="kpi"><b>${sessions}</b><span>Session 会话</span></div>
<div class="kpi kc"><b>${crashes}</b><span>崩溃上报</span></div>
<div class="kpi"><b>${last24}</b><span>近 24 小时</span></div>
</div>
<div class="card"><h2>上报时间线<i>近 ${days} 天 · 蓝紫 = 会话 · 红 = 崩溃（悬停看每日明细）</i></h2>
<div class="tl" id="tl"></div><div class="tlabs" id="tlabs"></div>
<div class="legend"><span><i class="dot" style="background:linear-gradient(180deg,#00c2ff,#6d5cff)"></i>session</span>
<span><i class="dot" style="background:#ff5470"></i>crash</span></div></div>
<div class="grid2">
<div class="card"><h2>设备机型 Top8</h2><div id="dev"></div></div>
<div class="card"><h2>系统版本 Top8</h2><div id="os"></div></div>
<div class="card"><h2>语言分布 Top8</h2><div id="lang"></div></div>
<div class="card"><h2>启动器版本分布</h2><div id="ver"></div></div>
<div class="card"><h2>崩溃分型<i>kind / 信号 / OOM / 渲染器归因</i></h2><div id="crash"></div></div>
<div class="card"><h2>设置画像<i>白名单档位的群体分布</i></h2><div id="sets"></div></div>
</div>
<div class="card wide"><details><summary>原始记录（最近 50 条 · 全量请用上方 CSV / JSON 导出）</summary>
<table><tr><th>ID</th><th>接收时间</th><th>类型</th><th>版本</th><th>匿名 ID</th><th>环境</th><th>设置</th><th>崩溃</th></tr>
${recent || '<tr><td colspan="8">暂无记录</td></tr>'}</table></details></div>
<script type="application/json" id="ame-data">${payload}</${''}script>
<script>
var D = JSON.parse(document.getElementById('ame-data').textContent);
function jp(s){ try { return JSON.parse(s); } catch (e) { return null; } }
function topCount(rows, fn){
  var m = new Map();
  for (var i = 0; i < rows.length; i++){ var k = fn(rows[i]); if (k === null || k === undefined || k === '') continue; m.set(k, (m.get(k)||0)+1); }
  return Array.from(m, function(e){ return { k: e[0], n: e[1] }; }).sort(function(a,b){ return b.n - a.n; });
}
function bars(id, items, total){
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
// 时间线
var tl = document.getElementById('tl'), tla = document.getElementById('tlabs');
var tmax = 1;
D.timeline.forEach(function(d){ if (d.s + d.c > tmax) tmax = d.s + d.c; });
var step = Math.max(1, Math.ceil(D.timeline.length / 8));
tl.innerHTML = D.timeline.map(function(d){
  var hs = Math.round(d.s / tmax * 100), hc = Math.round(d.c / tmax * 100);
  var tip = d.d + '：' + (d.s + d.c) + ' 条（session ' + d.s + ' · crash ' + d.c + '）';
  if (d.s + d.c === 0) return '<div class="tcol" title="' + tip + '"><div class="tzero"></div></div>';
  return '<div class="tcol" title="' + tip + '">' +
    (d.c ? '<div class="tcrash" style="height:' + hc + '%"></div>' : '') +
    (d.s ? '<div class="tsess" style="height:' + hs + '%"></div>' : '') + '</div>';
}).join('');
tla.innerHTML = D.timeline.map(function(d, i){
  return '<div class="tlab">' + (i % step === 0 ? d.d.slice(5) : '') + '</div>';
}).join('');
// 环境 / 语言 / 版本
var dev = topCount(D.rows, function(r){ var e = jp(r.environment); return e && e.device; });
var osv = topCount(D.rows, function(r){ var e = jp(r.environment); return e && e.os; });
var lng = topCount(D.rows, function(r){ var l = jp(r.language); if (!l) return null;
  if (l.app && l.app !== 'system') return l.app + '（应用内覆盖）';
  return (l.system && l.system[0]) || null; });
var ver = topCount(D.rows, function(r){ return r.app_version || '?'; });
bars('dev', dev, D.rows.length); bars('os', osv, D.rows.length);
bars('lang', lng, D.rows.length); bars('ver', ver, D.rows.length);
// 崩溃分型
var cs = D.rows.filter(function(r){ return r.type === 'crash'; });
var ck = topCount(cs, function(r){ var c = jp(r.crash); return c && c.kind; });
var sg = topCount(cs, function(r){ var c = jp(r.crash); return c && c.signal; });
var om = cs.filter(function(r){ var c = jp(r.crash); return c && c.isOOM; }).length;
var bl = topCount(cs, function(r){ var c = jp(r.crash); return c && c.blamedRenderer; });
var elc = document.getElementById('crash');
var h = '';
if (!cs.length) h = '<div style="color:#6f7890;font-size:12px">暂无崩溃上报 —— 好事</div>';
else {
  h += '<div class="chips" style="margin-bottom:10px">' +
    ck.slice(0,4).map(function(x){ return '<span class="chip warn">' + x.k + ' <b>' + x.n + '</b></span>'; }).join('') +
    (om ? '<span class="chip warn">OOM <b>' + om + '</b></span>' : '') + '</div>';
  h += bars2html(sg.slice(0,4), cs.length, '#ff5470');
  if (bl.length) h += '<div style="margin-top:8px;font-size:11.5px;color:#8b93a8">归因渲染器：' +
    bl.slice(0,3).map(function(x){ return x.k + ' ×' + x.n; }).join(' · ') + '</div>';
}
elc.innerHTML = h;
function bars2html(items, total, color){
  var max = 1; items.forEach(function(it){ if (it.n > max) max = it.n; });
  return items.map(function(it){
    return '<div class="brow"><div class="blab">' + it.k + '</div><div class="btrack">' +
      '<div class="bfill" style="width:' + Math.round(it.n/max*100) + '%;background:' + color + '"></div></div>' +
      '<div class="bval">' + it.n + '</div></div>';
  }).join('');
}
// 设置画像
var LBL = { 'general.versionIsolation':'版本隔离', 'general.check_sha':'SHA 校验',
  'general.debug_logging':'调试日志', 'general.welcome_completed':'欢迎完成',
  'general.gyro_enable':'陀螺仪', 'general.mod_update_keep_old':'更新留旧版',
  'general.legacy_compatibility':'兼容模式', 'video.silence_other_audio':'静音其他音频',
  'video.silence_with_switch':'静音开关联动', 'video.allow_microphone':'麦克风',
  'general.gyro_smooth_enable':'陀螺仪平滑' };
var ses = D.rows.filter(function(r){ return r.type === 'session'; });
var agg = {};
ses.forEach(function(r){
  var s = jp(r.settings); if (!s) return;
  Object.keys(s).forEach(function(k){
    if (!agg[k]) agg[k] = [];
    agg[k].push(s[k]);
  });
});
var setsHtml = '';
Object.keys(agg).slice(0, 12).forEach(function(k){
  var vs = agg[k];
  var all01 = vs.every(function(v){ return v === 0 || v === 1 || v === '0' || v === '1' || v === false || v === true; });
  if (all01) {
    var on = vs.filter(function(v){ return v == 1 || v === true || v === '1'; }).length;
    var pct = Math.round(on / vs.length * 100);
    setsHtml += '<div class="brow"><div class="blab" title="' + k + '">' + (LBL[k] || k) +
      '</div><div class="btrack"><div class="bfill" style="width:' + pct + '%"></div></div>' +
      '<div class="bval">开 ' + pct + '%</div></div>';
  } else {
    var nums = vs.filter(function(v){ return typeof v === 'number'; });
    if (nums.length) {
      var avg = Math.round(nums.reduce(function(a,b){ return a + b; }, 0) / nums.length * 10) / 10;
      setsHtml += '<div class="brow"><div class="blab" title="' + k + '">' + (LBL[k] || k) +
      '</div><div class="btrack"></div><div class="bval">均值 ' + avg + '</div></div>';
    } else {
      var top = topCount(ses, function(r){ var s2 = jp(r.settings); return s2 && s2[k]; })[0];
      if (top) setsHtml += '<div class="brow"><div class="blab" title="' + k + '">' + (LBL[k] || k) +
        '</div><div class="btrack"></div><div class="bval">' + String(top.k).slice(0,10) + ' ×' + top.n + '</div></div>';
    }
  }
});
document.getElementById('sets').innerHTML = setsHtml || '<div style="color:#6f7890;font-size:12px">暂无</div>';
</${''}script>`}
<div class="ftr">Task504 · Cloudflare Worker + D1 · 数据完全匿名，仅用于定位问题与改进方向</div>
</div></body></html>`;
  return new Response(html, { headers: { 'content-type': 'text/html; charset=utf-8', ...CORS } });
}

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
      try { await ensureSchema(env); await env.DB.prepare('SELECT 1').first(); db = 'up'; } catch (e) {}
      return json({ ok: true, service: 'indie-feedback', schema: 2, db });
    }

    if (request.method === 'POST' && path === '/ingest') {
      const t = request.headers.get('X-IndieFeedback-Token')
        || (request.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '');
      if (!t || t !== env.INGEST_TOKEN) return json({ error: 'unauthorized' }, 401);
      let body;
      try { body = await request.json(); } catch (e) { return json({ error: 'bad json' }, 400); }
      if (!body || typeof body !== 'object' || !body.type) return json({ error: 'type required' }, 400);

      const rec = {};
      for (const k of Object.keys(MAX)) rec[k] = str(body[k], MAX[k]);
      if (!['session', 'crash', 'ping'].includes(rec.type)) rec.type = str(body.type, MAX.type);
      // ★Task504 v2：崩溃事件结构化字段保全（v1 白名单丢 kind/signal/isOOM/… 实锤修复）
      if (rec.type === 'crash' && !rec.crash) {
        rec.crash = str(JSON.stringify({
          kind: body.kind ?? null,
          signal: body.signal ?? null,
          isOOM: !!body.isOOM,
          blamedRenderer: body.blamedRenderer ?? null,
          problematicFrame: body.problematicFrame ?? null,
          file: body.file ?? null,
          header: body.header ?? null,
          reason: body.reason ?? null,
        }), MAX.crash);
      }
      if (!rec.extra && body.extra !== undefined && body.extra !== null) {
        rec.extra = str(body.extra, MAX.extra);
      }

      await ensureSchema(env);
      await env.DB.prepare(
        `INSERT INTO events (type, app_version, app_build, anon_id, ts, environment, language, settings, crash, extra, received_at)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11)`
      ).bind(rec.type, rec.appVersion, rec.appBuild, rec.anonId, rec.ts,
        rec.environment, rec.language, rec.settings, rec.crash, rec.extra,
        new Date().toISOString()).run();
      return json({ ok: true });
    }

    if (request.method === 'GET' && path === '/admin') {
      const key = url.searchParams.get('key') || '';
      const bearer = (request.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '');
      const supplied = key || bearer;
      if (!supplied || supplied !== env.ADMIN_KEY) {
        return new Response('401 unauthorized', { status: 401, headers: { 'content-type': 'text/plain; charset=utf-8' } });
      }
      const fmt = (url.searchParams.get('format') || '').toLowerCase();
      if (fmt === 'csv') return csvResponse(env);
      if (fmt === 'json') return jsonResponse(env);
      return adminHtml(env, url);
    }

    return json({ error: 'not found' }, 404);
  },
};
