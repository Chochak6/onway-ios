// wf/lib/github.mjs —— GitHub 数据层
//
// 契约由主 Agent 固定，实现由子 Agent 填。签名不许改。
//
// 设计约束：
//   · 读为主。除 postComment / postReview / mergePR 三个显式写函数外，不发任何写请求。
//   · 每次调用现场查，不缓存 PR 状态（状态变化快，缓存会读到旧数据）。
//     —— 唯一例外是仓库全名 owner/repo：它在一个项目里不会变，
//        而每个 PR 都要用它拼 API 路径，重复解析只是白花子进程。
//   · 一个 PR 一次走完所需的所有请求，不要逐条散着发。
//
// ⚠ 所有 gh 调用一律走 execFileSync + 参数数组，绝不用 shell 拼字符串。
//   原因：PR 正文里有中文、反引号、换行、`$(...)`，一旦经过 shell
//   轻则被吃掉，重则被当成命令执行。execFileSync 不经过 shell，无此风险。

import { execFileSync } from 'node:child_process';

// ─────────────────────────────────────────────────────────────
// 底层：gh 调用
// ─────────────────────────────────────────────────────────────

/**
 * 跑一次 gh，返回 stdout（已 trim）。
 * 失败时抛出带 stderr 原文的错误——诊断 gh 的问题全靠那段原文。
 */
function gh(cfg, args, { input, allowFail = false } = {}) {
  try {
    return execFileSync('gh', args, {
      cwd: cfg.projectRoot,
      encoding: 'utf8',
      input,
      stdio: ['pipe', 'pipe', 'pipe'],
      maxBuffer: 64 * 1024 * 1024,
    }).trim();
  } catch (e) {
    if (allowFail) return null;
    const stderr = (e.stderr ?? '').toString().trim();
    const stdout = (e.stdout ?? '').toString().trim();
    throw new Error(
      `✗ gh 调用失败：gh ${args.join(' ')}\n` +
      `  工作目录：${cfg.projectRoot}\n` +
      (stderr ? `  stderr：${stderr}\n` : '') +
      (stdout ? `  stdout：${stdout}\n` : '') +
      `  退出码：${e.status ?? '未知'}`
    );
  }
}

/** 跑一次 gh 并解析 JSON 输出。 */
function ghJson(cfg, args, opts) {
  const out = gh(cfg, args, opts);
  if (out === null) return null;
  if (!out) return null;
  try {
    return JSON.parse(out);
  } catch (e) {
    throw new Error(
      `✗ gh 返回的不是合法 JSON：gh ${args.join(' ')}\n  前 300 字符：${out.slice(0, 300)}`
    );
  }
}

// 仓库全名在一个项目生命周期内不变，可安全记忆化（缓存的不是 PR 状态）。
const repoNameCache = new Map();

/**
 * 解析 owner/repo。
 * 配置里 repo.auto 为 true（或没写 name）时问 gh；否则直接用配置值。
 */
export function resolveRepoName(cfg) {
  const cached = repoNameCache.get(cfg.projectRoot);
  if (cached) return cached;

  let name = null;
  if (cfg.repo?.auto === false && cfg.repo?.name) {
    name = cfg.repo.name;
  } else {
    // 注意：不能加 -q 模板。带了 -q 输出的是纯文本 owner/repo，
    // 再走 JSON.parse 会直接炸（"前 300 字符：Chochak6/onway-ios"）。
    const doc = ghJson(cfg, ['repo', 'view', '--json', 'nameWithOwner'], { allowFail: true });
    name = doc?.nameWithOwner ?? null;
  }

  if (!name || !/^[^/\s]+\/[^/\s]+$/.test(name)) {
    throw new Error(
      `✗ 解析不出 GitHub 仓库全名（期望 owner/repo，实际：${JSON.stringify(name)}）\n` +
      `  怎么办：跑 gh doctor 看「GitHub 仓库」那一项，或\n` +
      `          在 wf.config.json 里写死 "repo": { "auto": false, "name": "owner/repo" }`
    );
  }

  repoNameCache.set(cfg.projectRoot, name);
  return name;
}

// ─────────────────────────────────────────────────────────────
// 解析：PR 正文里的身份块
// ─────────────────────────────────────────────────────────────
//
// 正文里身份信息有两种实际写法，两种都要认：
//
//   表格形式（PR 正文，submit 生成）：
//     | **职业 ID** | 测试工程师 4 @ `bot_mxdgomho0qnuf` |
//     | **任务卡**  | `T50` |
//
//   冒号形式（PR 评论，Bot 手写）：
//     **职业 ID**：Lead 测试 @ `bot_mxdg6rgkt5lon`
//     **任务卡**：T50
//
// 只认「任务卡」行，不认标题里的 T50——标题可以随手改，正文表格是提交时生成的。

/**
 * 从任意一段 markdown（PR 正文或评论）解析身份字段。
 * @returns {{roleName: string|null, botId: string|null, taskId: string|null, leadSession: string|null, hasIdentityHeader: boolean}}
 */
export function parseIdentityFields(text) {
  const empty = { roleName: null, botId: null, taskId: null, leadSession: null, hasIdentityHeader: false };
  if (!text || typeof text !== 'string') return empty;

  const lines = text.split(/\r?\n/);

  // 取第一处匹配：后出现的同名行不覆盖（同 gate.mjs 的先到先得原则）。
  // 行首带 markdown 引用符 `>` 的不算——那是别人在引述，不是自报身份。
  const findField = (label) => {
    for (const raw of lines) {
      const line = raw.trimStart();
      if (line.startsWith('>')) continue;
      if (!line.includes(label)) continue;
      return line;
    }
    return null;
  };

  // 从 "名字 @ `bot_xxx`" 里取 bot_id / session / 名字
  const atMatch = (line) => {
    // 反引号可选；@ 后可跟反引号
    const m = line.match(/@\s*`?([A-Za-z0-9_-]+)`?/);
    return m ? m[1] : null;
  };

  // 去掉表格竖线、加粗、标签本身，剩下"角色名 @ id"这一段
  const stripLabel = (line, label) => {
    let s = line;
    const i = s.indexOf(label);
    if (i >= 0) s = s.slice(i + label.length);
    s = s.replace(/^\s*`?\*{0,2}`?\s*/, ''); // 标签后的 ** 与反引号
    s = s.replace(/^[|:：\s]+/, '');          // 表格分隔与冒号
    s = s.replace(/\s*\|\s*$/, '');           // 行尾竖线
    return s.trim();
  };

  const idLine = findField('职业 ID');
  const botId = idLine ? atMatch(idLine) : null;
  let roleName = null;
  if (idLine) {
    const tail = stripLabel(idLine, '职业 ID');
    const at = tail.indexOf('@');
    roleName = (at >= 0 ? tail.slice(0, at) : tail).replace(/[`*|\s]+$/g, '').trim() || null;
  }

  const leadLine = findField('主 Agent ID');
  const leadSession = leadLine ? atMatch(leadLine) : null;

  const taskLine = findField('任务卡');
  let taskId = null;
  if (taskLine) {
    const m = taskLine.match(/\b(T\d+)\b/);
    if (m) taskId = m[1];
  }

  return {
    roleName,
    botId,
    taskId,
    leadSession,
    // 身份头 = 至少报了职业 ID。光有任务卡不算。
    hasIdentityHeader: !!botId,
  };
}

// ─────────────────────────────────────────────────────────────
// 解析：批准块（桥接 gate.mjs）
// ─────────────────────────────────────────────────────────────
//
// gate.mjs 的 parseApprovalBlock 是**唯一**的批准块解析真相，本文件不复制它的规则。
//
// 但它是动态 import，不是静态 import，原因是踩过的坑：
//   T61 正在改 gate.mjs 时，文件一度处于语法错误中间态（顶层多了一个
//   return）。静态 import 会让整个 github.mjs **导入期就崩**，board、
//   merged、乃至 doctor 全部不可用——一个人改文件，全队的工具全挂。
//   动态 import 把失败收敛到"解析一条评论"这一件事上，并降级。
//
// 降级只做一件事：认出标记和字段，够 board 判断"打回还是没打回"。
// 它**故意不实现**同组校验、身份头校验、主 Agent session 校验——
// 那是 gate 的职责，在这里抄一份必然会漂移。
// 判定精度不足时，board 的结论是"等 T61"，不是"我猜一个"。

let gateModule = null;   // 成功加载后的模块
let gateLoadError = null; // 加载失败的原因（只用于提示，不吞掉）
let gateProbed = false;

/**
 * 尝试加载 gate.mjs。只在第一次调用时真的去 import。
 * @returns {Promise<object|null>} 模块或 null
 */
async function loadGate() {
  if (gateProbed) return gateModule;
  gateProbed = true;
  try {
    gateModule = await import('./gate.mjs');
    if (typeof gateModule.parseApprovalBlock !== 'function') {
      gateLoadError = 'gate.mjs 里没有 parseApprovalBlock';
      gateModule = null;
    }
  } catch (e) {
    gateLoadError = e.message;
    gateModule = null;
  }
  return gateModule;
}

/** 供 doctor / 调用方查询 gate 是否可用（不抛错）。 */
export async function gateStatus() {
  const m = await loadGate();
  return m ? { available: true, error: null } : { available: false, error: gateLoadError };
}

/** 临时兜底：只在 gate.mjs 加载不到 / 调用抛错时生效。 */
function fallbackParse(text) {
  const out = {
    hasMarker: false,
    approver: null,
    reviewedCommit: null,
    verdict: null,
    isLeadApproval: false,
    hasIdentityHeader: false,
    roleName: null,
    botId: null,
    leadSession: null,
  };
  if (!text || typeof text !== 'string') return out;

  const id = parseIdentityFields(text);
  out.hasIdentityHeader = id.hasIdentityHeader;
  out.roleName = id.roleName;
  out.botId = id.botId;
  out.leadSession = id.leadSession;

  const isLead = text.includes('<!-- ONWAY-LEAD-APPROVE -->');
  const isNormal = text.includes('<!-- ONWAY-APPROVE -->');
  out.hasMarker = isLead || isNormal;
  out.isLeadApproval = isLead;
  if (!out.hasMarker) return out;

  // 字段先到先得；引用行（> 开头）不算。
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trimStart();
    if (line.startsWith('>')) continue;
    const m = line.match(/^\s*(APPROVER|REVIEWED-COMMIT|VERDICT|LEAD|DECISION)\s*:\s*(.*)$/);
    if (!m) continue;
    const key = m[1];
    const val = m[2].trim();
    if (key === 'APPROVER' && out.approver === null) {
      const at = val.match(/@\s*`?([A-Za-z0-9_-]+)`?/);
      out.approver = at ? at[1] : val;
    } else if (key === 'REVIEWED-COMMIT' && out.reviewedCommit === null) {
      out.reviewedCommit = val.replace(/`/g, '').trim();
    } else if (key === 'VERDICT' && out.verdict === null) {
      out.verdict = val;      // 不 trim 成 approve：'approve extra' 必须原样留着
    } else if (key === 'LEAD' && out.leadSession === null) {
      const at = val.match(/@\s*`?([A-Za-z0-9_-]+)`?/);
      if (at) out.leadSession = at[1];
    }
  }

  return out;
}

/** 统一入口：优先用 gate.mjs，加载不到时用兜底。 */
async function safeParseApproval(text) {
  const m = await loadGate();
  if (m) {
    try {
      return m.parseApprovalBlock(text);
    } catch {
      // gate 自己抛错（比如某段输入它没考虑到）：降级，不让一条评论毁掉整次 board
      return fallbackParse(text);
    }
  }
  return fallbackParse(text);
}

// ─────────────────────────────────────────────────────────────
// 派生数据
// ─────────────────────────────────────────────────────────────

/** ISO 时间 → 人类可读时长，如 "2h"、"35m"、"3d"。 */
export function humanAge(iso, now = Date.now()) {
  if (!iso) return '—';
  const t = Date.parse(iso);
  if (Number.isNaN(t)) return '—';
  const ms = Math.max(0, now - t);
  const m = Math.floor(ms / 60000);
  if (m < 60) return `${m}m`;
  const h = Math.floor(m / 60);
  if (h < 24) return `${h}h`;
  const d = Math.floor(h / 24);
  if (d < 30) return `${d}d`;
  return `${Math.floor(d / 30)}mo`;
}

/**
 * statusCheckRollup → 契约里的 ci 结构。
 *
 * 判定顺序（顺序错了会把红的报成绿的）：
 *   ① 有任何一条明确失败 → failure（哪怕别的还没跑完）
 *   ② 有任何一条没跑完   → pending
 *   ③ 全部成功           → success
 *   ④ 一条都没有         → unknown
 *
 * 注意 "同组 approve" 这类 Job 也算 check：它红就是红，
 * 不能因为它是我们自己的闸门就特殊对待。
 */
export function ciFromRollup(rollup) {
  const list = Array.isArray(rollup) ? rollup : [];
  const total = list.length;
  if (total === 0) return { state: 'unknown', total: 0, passed: 0 };

  const FAIL = new Set(['FAILURE', 'CANCELLED', 'TIMED_OUT', 'ACTION_REQUIRED', 'STARTUP_FAILURE']);
  const OK = new Set(['SUCCESS', 'NEUTRAL', 'SKIPPED']);

  let passed = 0;
  let failed = 0;
  let unfinished = 0;

  for (const c of list) {
    // CheckRun：有 status/conclusion；StatusContext：只有 state
    const concl = c.conclusion ?? c.state ?? null;
    const status = c.status ?? null;

    if (status && status !== 'COMPLETED') {
      unfinished++;
      continue;
    }
    if (concl && FAIL.has(String(concl).toUpperCase())) {
      failed++;
      continue;
    }
    if (concl && OK.has(String(concl).toUpperCase())) {
      passed++;
      continue;
    }
    // 既不是明确成功也不是失败（结论为空等）→ 当成没跑完，保守
    unfinished++;
  }

  let state = 'unknown';
  if (failed > 0) state = 'failure';
  else if (unfinished > 0) state = 'pending';
  else if (passed > 0) state = 'success';

  return { state, total, passed };
}

/**
 * GitHub 的 issue comment 列表 → 契约里的 comments 结构。
 * 评论按时间正序输入（GitHub 就是这个顺序），这里保持原序。
 *
 * 是 async：每条评论要过 gate.mjs 的 parseApprovalBlock，而 gate 走动态导入。
 * @returns {Promise<Array<object>>}
 */
export async function normalizeComments(rawComments) {
  const list = Array.isArray(rawComments) ? rawComments : [];
  const out = [];
  for (const c of list) {
    const body = c.body ?? '';
    if (body.trim() === '') continue; // 空评论不参与判定
    const parsed = await safeParseApproval(body);
    out.push({
      createdAt: c.created_at ?? c.createdAt ?? null,
      body,
      verdict: parsed.verdict ?? null,
      reviewedCommit: parsed.reviewedCommit ?? null,
      // APPROVER 字段是 bot_id；没有标记的普通评论退回到身份头里的 bot_id
      approverBotId: parsed.approver ?? parsed.botId ?? null,
      isLeadApproval: !!parsed.isLeadApproval,
      hasIdentityHeader: !!parsed.hasIdentityHeader,
    });
  }
  return out;
}

/**
 * 一个 PR 的评论：分页拿全，并解析成契约结构。
 * --paginate --slurp 返回 [page1, page2, ...]，要摊平。
 * 不分页会在 PR 评论超过 30 条时静默丢评论——丢的可能正是那条打回。
 */
  async function fetchComments(cfg, repo, prNumber) {
    const pages = ghJson(
      cfg,
      ['api', `repos/${repo}/issues/${prNumber}/comments`, '--paginate', '--slurp'],
      { allowFail: true }
    );
    const flat = Array.isArray(pages)
      ? pages.flatMap((p) => (Array.isArray(p) ? p : [p]))
      : [];

    // 评审（review）的正文不在 issue comments 里，而在 pulls/N/reviews。
    // 漏了它，board 和 gate 就永远看不到打回与批准——实测过：
    // wf review 发出去之后 board 仍显示「无评审」。
    const reviewPages = ghJson(
      cfg,
      ['api', `repos/${repo}/pulls/${prNumber}/reviews`, '--paginate', '--slurp'],
      { allowFail: true }
    );
    const reviews = Array.isArray(reviewPages)
      ? reviewPages.flatMap((p) => (Array.isArray(p) ? p : [p]))
      : [];
    const reviewAsComment = reviews
      .filter((r) => (r.body ?? '').trim() !== '')
      .map((r) => ({ body: r.body, created_at: r.submitted_at ?? r.created_at, user: r.user }));

    const merged = [...flat, ...reviewAsComment].sort((a, b) =>
      String(a.created_at ?? '').localeCompare(String(b.created_at ?? ''))
    );
    return normalizeComments(merged);
  }

/** gh pr list / view 的 --json 字段放一处，避免两处漏字段。 */
const PR_FIELDS = [
  'number',
  'title',
  'headRefOid',
  'baseRefName',
  'author',
  'createdAt',
  'body',
  'mergeable',
  'statusCheckRollup',
  'url',
  'isDraft',
];

/** gh 的 PR 对象 → 契约结构（不含 comments，comments 由调用方补）。 */
function shapePR(cfg, raw) {
  const id = parseIdentityFields(raw.body);
  return {
    number: raw.number,
    title: raw.title ?? '',
    headRefOid: raw.headRefOid ?? '',
    baseRefName: raw.baseRefName ?? '',
    authorLogin: raw.author?.login ?? 'unknown',
    createdLabel: humanAge(raw.createdAt),
    createdAt: raw.createdAt ?? null,
    body: raw.body ?? '',
    authorBotId: id.botId,
    taskId: id.taskId,
    ci: ciFromRollup(raw.statusCheckRollup),
    mergeable: raw.mergeable ?? 'UNKNOWN',
  };
}

// ─────────────────────────────────────────────────────────────
// 契约函数
// ─────────────────────────────────────────────────────────────

/**
 * 列出所有未合并 PR 的完整快照。
 *
 * @param {object} cfg - loadConfig() 的返回值
 * @returns {Promise<Array<{
 *   number: number,
 *   title: string,
 *   headRefOid: string,
 *   baseRefName: string,
 *   authorLogin: string,
 *   createdLabel: string,
 *   createdAt: string,
 *   body: string,
 *   authorBotId: string|null,
 *   taskId: string|null,
 *   comments: Array<{
 *     createdAt: string, body: string, verdict: string|null,
 *     reviewedCommit: string|null, approverBotId: string|null,
 *     isLeadApproval: boolean, hasIdentityHeader: boolean
 *   }>,
 *   ci: { state: 'success'|'failure'|'pending'|'unknown', total: number, passed: number },
 *   mergeable: string
 * }>>}
 */
export async function listOpenPRs(cfg) {
  const repo = resolveRepoName(cfg);

  // ① 一次拿全部 PR 的元数据。limit 给足，免得 PR 多了之后
  //    列表悄悄截断、board 少报几条——少报比多报危险。
  const raw = ghJson(cfg, [
    'pr', 'list',
    '--state', 'open',
    '--limit', '200',
    '--json', PR_FIELDS.join(','),
  ]);
  if (!raw || raw.length === 0) return [];

  // ② 再逐个 PR 拿评论。gh pr list 不带评论，只能二次请求。
  //    串行而不是并发：gh 有速率限制，并发打过去反而容易踩限速。
  const out = [];
  for (const r of raw) {
    const pr = shapePR(cfg, r);
    pr.comments = await fetchComments(cfg, repo, r.number);
    out.push(pr);
  }
  return out;
}

/**
 * 读单个 PR（供 wf show 用，含文件改动清单）。
 *
 * @returns {Promise<{
 *   number: number, title: string, headRefOid: string,
 *   body: string, authorBotId: string|null, taskId: string|null,
 *   files: Array<{ path: string, additions: number, deletions: number }>,
 *   comments: Array<object>,
 *   ci: object
 * }>}
 */
export async function getPR(cfg, prNumber) {
  const repo = resolveRepoName(cfg);
  const n = Number(prNumber);
  if (!Number.isInteger(n) || n <= 0) {
    throw new Error(`✗ PR 号不合法：${JSON.stringify(prNumber)}（期望正整数）`);
  }

  const raw = ghJson(cfg, [
    'pr', 'view', String(n),
    '--json', [...PR_FIELDS, 'files'].join(','),
  ]);

  const pr = shapePR(cfg, raw);
  pr.files = (raw.files ?? []).map((f) => ({
    path: f.path,
    additions: f.additions ?? 0,
    deletions: f.deletions ?? 0,
  }));
  pr.comments = await fetchComments(cfg, repo, n);

  return {
    number: pr.number,
    title: pr.title,
    headRefOid: pr.headRefOid,
    baseRefName: pr.baseRefName,
    body: pr.body,
    authorBotId: pr.authorBotId,
    taskId: pr.taskId,
    files: pr.files,
    comments: pr.comments,
    ci: pr.ci,
    mergeable: pr.mergeable,
    url: raw.url ?? null,
  };
}

/**
 * 已合并 PR 清单（最近 N 条）。
 * @returns {Promise<Array<{number:number, title:string, mergedAt:string}>>}
 */
export async function listMergedPRs(cfg, limit = 10) {
  const n = Math.max(1, Math.floor(Number(limit) || 10));
  const raw = ghJson(cfg, [
    'pr', 'list',
    '--state', 'merged',
    '--limit', String(n),
    '--json', 'number,title,mergedAt',
  ]);
  if (!raw) return [];
  return raw.map((r) => ({
    number: r.number,
    title: r.title ?? '',
    mergedAt: r.mergedAt ?? null,
  }));
}

/**
 * 发一条 PR 评论。
 *
 * 正文走 stdin（--body-file -），不拼进参数：
 * 长正文一旦进了 argv 会被系统单参数长度上限截断，且中文/反引号有转义风险。
 *
 * @returns {Promise<{id:number, url:string}>}
 */
export async function postComment(cfg, prNumber, body) {
  const n = Number(prNumber);
  if (!Number.isInteger(n) || n <= 0) {
    throw new Error(`✗ PR 号不合法：${JSON.stringify(prNumber)}（期望正整数）`);
  }
  if (!body || !String(body).trim()) {
    throw new Error('✗ 评论正文是空的，拒绝发一条空白评论。');
  }

  const out = gh(cfg, ['pr', 'comment', String(n), '--body-file', '-'], { input: String(body) });

  // gh pr comment 成功后打印的是评论 URL，没有 JSON。用它回填 url；
  // 评论 id 需要再查一次最后一条（取不到就返回 null，不编造）。
  const url = (out.match(/https?:\/\/\S+/) ?? [null])[0];
  let id = null;
  try {
    const repo = resolveRepoName(cfg);
    const comments = ghJson(cfg, ['api', `repos/${repo}/issues/${n}/comments`], { allowFail: true });
    if (Array.isArray(comments) && comments.length) {
      id = comments[comments.length - 1].id ?? null;
    }
  } catch {
    id = null;
  }

  return { id, url: url ?? null };
}

/**
 * 提交一次 review，含可选的逐行意见。
 *
 * ⚠ event 只能是 'COMMENT'，这是硬约束，不是选择：
 *   所有 Bot 共用同一个 GitHub 账号（Chochak6），PR 也都是这个账号提的。
 *   GitHub 禁止审批自己的 PR，实测：
 *
 *     $ gh pr review 13 --approve
 *     ✗ Can not approve your own pull request
 *
 *   同理 'REQUEST_CHANGES' 也一样被拒。所以 approve / request-changes
 *   这两种语义只能靠评论正文里的文本标记（<!-- ONWAY-APPROVE --> / VERDICT:）
 *   表达，由 gate.mjs 在本地判定——不能在平台层判定。
 *   改用 event: 'APPROVE' 会直接失败，改之前先看这条注释。
 *
 * @param {object} cfg
 * @param {number} prNumber
 * @param {object} opts
 * @param {string} opts.body - 总评正文
 * @param {Array<{path:string,line:number,body:string}>} [opts.lineComments] - 行内意见
 * @param {string} [opts.commitId] - 针对哪个 commit（默认当前 head）
 * @returns {Promise<{id:number, url:string, lineCommentsPosted:number}>}
 */
export async function postReview(cfg, prNumber, opts = {}) {
  const repo = resolveRepoName(cfg);
  const n = Number(prNumber);
  if (!Number.isInteger(n) || n <= 0) {
    throw new Error(`✗ PR 号不合法：${JSON.stringify(prNumber)}（期望正整数）`);
  }

  const body = opts.body ?? '';
  const lineComments = Array.isArray(opts.lineComments) ? opts.lineComments : [];
  if (!String(body).trim() && lineComments.length === 0) {
    throw new Error('✗ review 既没有总评也没有行内意见，拒绝提交空 review。');
  }

  // commit_id 必须显式给：不给的话 GitHub 会拿"当前 head"，
  // 而读 diff 到发 review 之间 head 可能已经变了（作者刚好推了新 commit），
  // 那样这条意见就悄悄挂到了错误的代码上。
  let commitId = opts.commitId ?? null;
  if (!commitId) {
    const raw = ghJson(cfg, ['pr', 'view', String(n), '--json', 'headRefOid']);
    commitId = raw?.headRefOid ?? null;
  }
  if (!commitId) {
    throw new Error(`✗ 拿不到 PR #${n} 的 head commit，无法定位 review 对象。`);
  }

  const payload = {
    commit_id: commitId,
    body: String(body),
    event: 'COMMENT', // 见上方注释：不能是 APPROVE / REQUEST_CHANGES
    comments: lineComments
      .filter((c) => c && c.path && Number.isFinite(Number(c.line)))
      .map((c) => ({
        path: c.path,
        line: Number(c.line),
        side: c.side ?? 'RIGHT',
        body: String(c.body ?? ''),
      })),
  };

  // body 走 stdin，避免把含中文和引号的 JSON 塞进 argv。
  const res = ghJson(cfg, [
    'api',
    '--method', 'POST',
    `repos/${repo}/pulls/${n}/reviews`,
    '--input', '-',
  ], { input: JSON.stringify(payload) });

  if (!res) {
    throw new Error(`✗ 提交 review 没拿到返回，PR #${n}（gh 无输出）`);
  }

  return {
    id: res.id ?? null,
    url: res.html_url ?? null,
    // GitHub 对无法定位到 diff 的行内意见会静默丢弃，
    // 所以回填实际落下的条数，让调用方能核对。
    lineCommentsPosted: Array.isArray(payload.comments) ? payload.comments.length : 0,
  };
}

/**
 * 合并一个 PR。
 *
 * 用 --match-head-commit 把"判定时的 head"和"合并时的 head"绑在一起：
 * 从 board 判绿到真正合并之间，作者可能推了新 commit 或改了批准，
 * 不带这个参数就会把没审过的代码合进主干。这是本函数唯一的并发保护，
 * 调用方有 headRefOid 时务必传进来。
 *
 * @param {object} cfg
 * @param {number} prNumber
 * @param {object} [opts]
 * @param {string} [opts.body] - 合并提交正文
 * @param {string} [opts.subject] - 合并提交标题
 * @param {string} [opts.matchHeadCommit] - 期望的 head sha，不匹配则拒绝合并
 * @param {boolean} [opts.deleteBranch] - 合并后删分支
 * @returns {Promise<{sha:string, merged:boolean}>}
 */
export async function mergePR(cfg, prNumber, opts = {}) {
  const n = Number(prNumber);
  if (!Number.isInteger(n) || n <= 0) {
    throw new Error(`✗ PR 号不合法：${JSON.stringify(prNumber)}（期望正整数）`);
  }

  const args = ['pr', 'merge', String(n), '--squash'];

  if (opts.subject) args.push('--subject', String(opts.subject));
  if (opts.matchHeadCommit) args.push('--match-head-commit', String(opts.matchHeadCommit));
  if (opts.deleteBranch) args.push('--delete-branch');

  // 正文走 stdin。没有正文时不传 --body-file，免得 gh 从空 stdin 读出一个空正文。
  if (opts.body && String(opts.body).trim()) {
    args.push('--body-file', '-');
  }

  gh(cfg, args, opts.body ? { input: String(opts.body) } : {});

  // 合并后回读真实状态：gh pr merge 成功只说明命令没报错，
  // 是否真的 MERGED、merge sha 是多少，要问一次。
  const after = ghJson(cfg, ['pr', 'view', String(n), '--json', 'state,mergeCommit']);

  return {
    sha: after?.mergeCommit?.oid ?? '',
    merged: after?.state === 'MERGED',
  };
}
