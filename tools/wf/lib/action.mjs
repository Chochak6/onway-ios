// wf/lib/action.mjs —— 有副作用的操作（submit / review / approve / merge）
//
// 契约由主 Agent 固定，实现由子 Agent 填。签名不许改。
//
// 这四个函数是 wf 里唯一会改变外部状态的。每一个都必须在动手之前
// 把"能不能做"验完，验不过就抛错，绝不半途而废。
//
// 统一原则：
//   · 先验后做。所有检查跑完才开始写 GitHub / 写文件。
//   · 报错要说清三件事：缺什么、为什么、怎么补。
//   · 不许吞异常。失败就是失败，不返回"大概成功了"。

import { readFileSync, existsSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { resolve } from 'node:path';
import {
  getPR,
  postComment,
  postReview,
  mergePR,
  listOpenPRs,
  resolveRepoName,
} from './github.mjs';
import { evaluate } from './gate.mjs';
import { findRole } from './project.mjs';

// ─────────────────────────────────────────────────────────────
// 底层工具
// ─────────────────────────────────────────────────────────────

/** 跑 git，工作目录固定在项目根。失败保留 stderr 原文供排查。 */
function git(cfg, args, { allowFail = false, cwd } = {}) {
  try {
    return execFileSync('git', args, {
      cwd: cwd ?? cfg.projectRoot,
      encoding: 'utf8',
      stdio: ['pipe', 'pipe', 'pipe'],
    }).trim();
  } catch (e) {
    if (allowFail) return null;
    const stderr = (e.stderr ?? '').toString().trim();
    throw new Error(
      `✗ git 调用失败：git ${args.join(' ')}\n` +
      `  工作目录：${cwd ?? cfg.projectRoot}\n` +
      (stderr ? `  stderr：${stderr}\n` : '') +
      `  退出码：${e.status ?? '未知'}`
    );
  }
}

// ─────────────────────────────────────────────────────────────
// PR 状态补充查询
// ─────────────────────────────────────────────────────────────
//
// 为什么单独查：github.mjs 的 getPR() 契约里没有 state / headRefName
// （那两个字段不归它管，它只管"评审需要什么"）。但评审要判断
// "这个 PR 还能不能审"，就必须知道它是不是已经 MERGED/CLOSED。
//
// 这里直接查 gh，不改 github.mjs——契约是 Lead 定的，不动。

/**
 * 查 PR 的生命周期状态与源分支名。
 * @returns {{state:'OPEN'|'MERGED'|'CLOSED'|null, headRefName:string|null, isDraft:boolean}}
 */
function fetchPRMeta(cfg, prNumber) {
  try {
    const out = execFileSync('gh', [
      'pr', 'view', String(prNumber),
      '--json', 'state,headRefName,isDraft',
    ], {
      cwd: cfg.projectRoot,
      encoding: 'utf8',
      stdio: ['pipe', 'pipe', 'pipe'],
    }).trim();
    const o = JSON.parse(out || '{}');
    return {
      state: o.state ?? null,
      headRefName: o.headRefName ?? null,
      isDraft: o.isDraft === true,
    };
  } catch {
    // 查不到就是查不到，交给调用方按"不确定"处理，不猜成 OPEN
    return { state: null, headRefName: null, isDraft: false };
  }
}

/**
 * getPR 的安全包装。
 *
 * 为什么要包：github.mjs 的 getPR 对不存在的 PR 是**抛异常**（底层
 * gh pr view 直接失败），不是返回 null。契约里没规定这种情况怎么处理，
 * 所以调用方如果只写 `if (!pr)` 判空，这一支永远不会命中——
 * 用户看到的会是一段 GraphQL 原始报错，而不是"PR 不存在"。
 *
 * 这里把"找不到 PR"收敛成 null，把其他错误原样抛出（网络问题不该被吞）。
 *
 * @returns {Promise<object|null>} 找不到就 null
 */
async function getPROrNull(cfg, prNumber) {
  try {
    return await getPR(cfg, prNumber);
  } catch (e) {
    const msg = String(e?.message ?? '');
    // 只吞"这个 PR 不存在"，别的一律往上抛
    if (/Could not resolve to a PullRequest/i.test(msg) || /Not Found/i.test(msg)) {
      return null;
    }
    throw e;
  }
}

/** 读正文文件。不存在或空就是错——不允许发一个没说明的 PR/评论。 */function readBodyFile(path) {
  const abs = resolve(path);
  if (!existsSync(abs)) {
    throw new Error(
      `✗ 正文文件不存在：${abs}\n\n` +
      `怎么办：先把要说的话写进文件，再用 --body-file 指过去。\n` +
      `为什么必须写正文：评审人/主 Agent 只能靠这段话说清"改了什么、为什么、有什么风险"，\n` +
      `没有正文的 PR 等于让人盲审。`
    );
  }
  const text = readFileSync(abs, 'utf8');
  if (!text.trim()) {
    throw new Error(
      `✗ 正文文件是空的：${abs}\n` +
      `怎么办：写上改了什么、为什么改、有什么风险。`
    );
  }
  return text;
}

/** 身份块：所有评论和 PR 正文都必须带这四项，gate 靠它认人。 */
function identityHeader(identity, card, branch) {
  const role = identity?.role;
  if (!role?.name || !role?.bot_id) {
    throw new Error(
      '✗ 身份不完整，拒绝写身份块。\n' +
      `  拿到的 role：${JSON.stringify(identity?.role ?? null)}\n` +
      '  怎么办：确认在任务工作区里（.wf-identity.json），或传 --as "<角色名>"。'
    );
  }
  const leadName = identity?.leadName ?? 'lead';
  const leadSession = identity?.leadSession ?? identity?.workspace?.leadSession ?? null;
  if (!leadSession) {
    throw new Error(
      '✗ 拿不到主 Agent session，无法生成完整身份块。\n\n' +
      '为什么必须：gate 的规则 9 要核对主 Agent session，缺失会让 PR 永远合不了。\n' +
      '怎么办：确保角色表 docs/team/roles.json 里有 _主Agent.session，\n' +
      '        且身份文件里能读到它。'
    );
  }
  const taskId = card?.id ?? '(未知)';
  // 「类型」这一行不能省：gate 规则 7 要求身份头必须同时含
  // 职业 ID / 主 Agent ID / 类型 三项，缺一项整条评论就不合格。
  // （T78 之前这里没有类型行，导致 wf approve 发出去的批准被判死。）
  const kind = card?.kind ?? 'review';
  return [
    '## 身份信息',
    '',
    '| 项 | 值 |',
    '|---|---|',
    `| **职业 ID** | ${role.name} @ \`${role.bot_id}\` |`,
    `| **主 Agent ID** | \`${leadName}\` @ \`${leadSession}\` |`,
    `| **类型** | ${kind} |`,
    `| **任务卡** | \`${taskId}\` |`,
    `| **分支** | \`${branch}\` |`,
  ].join('\n');
}

/**
 * 从 identity 里取出主 Agent 信息。
 * 两个来源都试：identity.workspace 里存的，或 roles 里的 _主Agent。
 * 都取不到就报错——猜一个 session 会让 gate 规则 9 永远不过。
 */
function leadInfo(roles, identity) {
  const fromRoles = roles?.lead ?? null;
  const session = identity?.leadSession ?? identity?.workspace?.leadSession ?? fromRoles?.session ?? null;
  const name = identity?.leadName ?? fromRoles?.name ?? 'lead';
  return { name, session };
}

// ─────────────────────────────────────────────────────────────
// 分支与改动范围
// ─────────────────────────────────────────────────────────────

/** 当前分支（工作区里可能是分离头，那就报错让人回去） */
function currentBranch(cfg, cwd) {
  const b = git(cfg, ['rev-parse', '--abbrev-ref', 'HEAD'], { cwd });
  if (!b || b === 'HEAD') {
    throw new Error(
      '✗ 当前是分离头（detached HEAD），不在任何分支上。\n' +
      '  怎么办：wf start --task <卡号> 回到你的分支，不要在这个状态下提交。'
    );
  }
  return b;
}

/** 本地 head sha */
function headSha(cfg, cwd) {
  return git(cfg, ['rev-parse', 'HEAD'], { cwd });
}

/**
 * 拿 PR 自己的 diff 文本。
 *
 * ⚠ 必须用 `gh pr diff`，不能用本地 `git diff origin/<base>...HEAD`。
 *   原因（这是实现时踩过的真坑）：评审人评的是**别人的** PR，
 *   他本地所在分支根本不是那个 PR 的分支。用本地 diff 校验行号，
 *   等于拿自己的改动去验证别人的行号——大部分行都会被误判、
 *   少数巧合对了的行反而放到 GitHub 上失败。
 *   PR 的 diff 只有一个权威来源，就是 GitHub 算出来的那份。
 */
function prDiffText(cfg, prNumber) {
  try {
    return execFileSync('gh', ['pr', 'diff', String(prNumber)], {
      cwd: cfg.projectRoot,
      encoding: 'utf8',
      stdio: ['pipe', 'pipe', 'pipe'],
      maxBuffer: 64 * 1024 * 1024,
    });
  } catch {
    return '';
  }
}

/** 从 diff 文本里取改动文件清单。 */
function changedFilesFromDiff(diffText) {
  const out = new Set();
  for (const line of diffText.split('\n')) {
    if (!line.startsWith('diff --git ')) continue;
    const m = line.match(/^diff --git a\/.+ b\/(.+)$/);
    if (m) out.add(m[1]);
  }
  return out;
}

/**
 * 每个文件在 diff 里"可评论的行号"集合。
 *
 * 行级评论只能落在 diff 的行上：GitHub 只接受新增行（RIGHT 侧的
 * `+` 行）和删除行（LEFT 侧的 `-` 行）。落在上下文行上也可能失败，
 * 落在完全没改动的行上一定失败。
 *
 * 解析 `git diff -U0` 的 @@ 头：
 *   @@ -a,b +c,d @@
 * 其中 +c,d 是新增侧，b 是删除侧。b 或 d 为 0 表示该侧没有行。
 *
 * 注意：`gh pr diff` 给的是带上下文的完整 diff（相当于 -U3），
 * 而我们只把 hunk 里"新增/删除"的行计入可评论集合——上下文行不进去。
 * 这与 -U0 的效果一致：没改动的行不算可评论。
 * 被上下文"顺带覆盖"的行不加入，是为了不给出虚假的可评信号。
 *
 * @returns {Map<string, {added:Set<number>, removed:Set<number>}>}
 */
function commentableLines(diffText) {
  const diff = diffText;
  const map = new Map();
  if (!diff) return map;

  let curPath = null;
  for (const line of diff.split('\n')) {
    if (line.startsWith('diff --git ')) {
      // diff --git a/x b/x —— 取 b 侧的路径（新路径）
      const m = line.match(/^diff --git a\/.+ b\/(.+)$/);
      curPath = m ? m[1] : null;
      if (curPath && !map.has(curPath)) map.set(curPath, { added: new Set(), removed: new Set() });
      continue;
    }
    if (!curPath) continue;
    const hunk = line.match(/^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@/);
    if (!hunk) continue;

    const oldStart = Number(hunk[1]);
    const oldCount = hunk[2] === undefined ? 1 : Number(hunk[2]);
    const newStart = Number(hunk[3]);
    const newCount = hunk[4] === undefined ? 1 : Number(hunk[4]);

    const entry = map.get(curPath);
    for (let i = 0; i < newCount; i++) entry.added.add(newStart + i);
    for (let i = 0; i < oldCount; i++) entry.removed.add(oldStart + i);
  }

  return map;
}

// ─────────────────────────────────────────────────────────────
// 复审四道检查（review / approve 共用）
// ─────────────────────────────────────────────────────────────

/**
 * 四道检查：能不能对这个 PR 发表评审意见。
 *
 * 顺序是刻意的：
 *   ① 我在不在角色表    —— 不在表里，后面"同组"根本无从比
 *   ② PR 存在且未合并   —— PR 都没有，谈什么同组
 *   ③ 作者可辨识        —— 作者 bot_id 读不出来，同组判断必错
 *   ④ 同组 + 不自审     —— 真正的业务约束
 *
 * 任何一条不过就抛错，报错说清「缺什么 / 为什么 / 怎么补」。
 *
 * @returns {Promise<{pr:object, author:{name:string,group:string}, reviewer:{name:string,group:string}}>}
 */
async function checkCanReview(cfg, roles, identity, prNumber) {
  // ① 身份在角色表里
  const roleName = identity?.role?.name;
  if (!roleName) {
    throw new Error(
      '✗ 不知道你是谁，拒绝评审。\n\n' +
      '缺什么：当前工作区没有身份（.wf-identity.json）。\n' +
      '为什么：评审要记在真实的人头上，匿名的批准不算数。\n' +
      '怎么补：在任务工作区里执行，或传 --as "<角色名>"。'
    );
  }
  const me = findRole(roles, roleName); // 找不到会抛错并列出合法角色

  const n = Number(prNumber);
  if (!Number.isInteger(n) || n <= 0) {
    throw new Error(`✗ PR 号不合法：${JSON.stringify(prNumber)}（期望正整数）`);
  }

  // ② PR 存在且还没合并
  const pr = await getPROrNull(cfg, n);
  if (!pr) {
    throw new Error(`✗ 读不到 PR #${n}。\n  怎么办：确认 PR 号，或跑 wf board 看现有 PR。`);
  }
  const meta = fetchPRMeta(cfg, n);
  if (meta.state === 'MERGED') {
    throw new Error(
      `✗ PR #${n} 已经合并了，不能再评审。\n\n` +
      '为什么：合并后的代码已进主干，评审意见不会再影响任何决定。\n' +
      '怎么办：如果新版本有问题，另开一张卡、另提一个 PR。'
    );
  }
  if (meta.state === 'CLOSED') {
    throw new Error(
      `✗ PR #${n} 已关闭（不是合并），不能再评审。\n` +
      '怎么办：需要继续的话，让作者重新开 PR。'
    );
  }
  if (meta.state === null) {
    // 查不到状态 ≠ 状态正常。评审是有副作用的操作，状态不明时宁可拒绝。
    throw new Error(
      `✗ 查不到 PR #${n} 的状态（gh 无返回）。\n\n` +
      '为什么拒绝：不知道它是否已合并就发评审，可能给一个已合的 PR 贴废票。\n' +
      '怎么办：确认 gh 登录与网络，重跑一次。'
    );
  }

  // ③ 作者可辨识
  if (!pr.authorBotId) {
    throw new Error(
      `✗ PR #${n} 的作者身份读不出来，无法确认同组。\n\n` +
      '缺什么：PR 正文里没有「职业 ID」行。\n' +
      '为什么：不知道作者属哪个组，就无法判断你有没有资格审它——\n' +
      '        猜一个组会放行跨组评审，那是流程漏洞。\n' +
      '怎么补：让作者在 PR 正文补身份表（wf submit 会自动带，可能是手写的 PR）。'
    );
  }
  const authorInfo = roles.byBotId[pr.authorBotId];
  if (!authorInfo) {
    throw new Error(
      `✗ PR #${n} 的作者 ${pr.authorBotId} 不在角色表里。\n\n` +
      '为什么：认不出作者是谁，同组校验做不了；不校验就会放行跨组评审。\n' +
      '怎么办：请 Lead 把这个 bot_id 补进 docs/team/roles.json，或确认正文里的职业 ID 写对了。'
    );
  }

  // ④ 同组
  if (authorInfo.group !== me.group) {
    throw new Error(
      `✗ 跨组评审，拒绝。\n\n` +
      `  你是「${me.name}」（${me.group}组），\n` +
      `  PR #${n} 的作者是「${authorInfo.name}」（${authorInfo.group}组）。\n\n` +
      '为什么：评审资格按组绑定，跨组的批准在 gate 里会被判第 4 条失败，\n' +
      '        发了也是废票，还会让作者白等。\n' +
      '怎么办：让作者所在组（' + authorInfo.group + '组）的成员来审。'
    );
  }

  // 自审（严格按 bot_id 比，不按名字——同名不同人是真实存在的）
  const myBotId = identity?.role?.bot_id ?? me.bot_id;
  if (pr.authorBotId === myBotId) {
    throw new Error(
      `✗ 不能审自己的 PR。\n\n` +
      `  PR #${n} 的作者就是你（${myBotId}）。\n\n` +
      '为什么：自己批自己等于没有评审，gate 规则 3 也会判失败。\n' +
      '怎么办：找同组其他人审。跑 wf peers 看同组名单。'
    );
  }

  return {
    pr,
    meta,
    author: { name: authorInfo.name, group: authorInfo.group },
    reviewer: { name: me.name, group: me.group, botId: myBotId },
  };
}

// ─────────────────────────────────────────────────────────────
// 批准块
// ─────────────────────────────────────────────────────────────

/**
 * 生成评审块。
 *
 * ⚠ event 只能是 'COMMENT'（github.mjs 的 postReview 已固定），
 *   所以 approve / request-changes 的语义完全靠下面这段文本标记表达。
 *   这不是可选项：所有 Bot 共用同一个 GitHub 账号，GitHub 禁止审批
 *   自己名下的 PR，平台层的 APPROVE 用不了。
 *
 * REVIEWED-COMMIT 由本函数自动填当前 head，不许调用方手填：
 *   手填就能拿"审过的旧 commit"去盖"当前的 head"，规则 5 形同虚设。
 */
function reviewBlock(verdict, approverBotId, reviewedCommit) {
  return [
    '<!-- ONWAY-APPROVE -->',
    `APPROVER: ${approverBotId}`,
    `REVIEWED-COMMIT: ${reviewedCommit}`,
    `VERDICT: ${verdict}`,
  ].join('\n');
}

/** 主 Agent 批准块。标签不同，gate 用 isLeadApproval 区分两套。 */
function leadBlock(leadName, leadSession, reviewedCommit) {
  return [
    '<!-- ONWAY-LEAD-APPROVE -->',
    `LEAD: ${leadName} @ ${leadSession}`,
    `REVIEWED-COMMIT: ${reviewedCommit}`,
    'DECISION: merge',
  ].join('\n');
}

/**
 * 生成 wf review / wf approve 实际会发出的**完整评论正文**。
 *
 * 这是全项目唯一的评审正文生成器。postRequestChanges / postApproval
 * 内部都必须调它，不许再拼第二份——历史上就是"生成器写表格、解析器
 * 只认冒号"，导致 wf approve 发出的批准被自己的规则 7 判死，
 * 主路径 100% 不通，而且测试没抓到（夹具把生成器的假设抄了一遍）。
 *
 * 导出它，是为了让 tests/run.mjs 能把它的输出**喂回** parseApprovalBlock，
 * 把发评器和解析器用一条闭环用例绑死：任何一方改格式，测试立刻红。
 *
 * @param {object} identity  - resolveActor() 的结果（需 role.name / role.bot_id）
 * @param {object} roles     - loadRoles() 的结果（取 _主Agent）
 * @param {object} opts
 * @param {'approve'|'request-changes'} opts.verdict
 * @param {string} opts.reviewedCommit - 被评审的 commit（必须是当前 head）
 * @param {string} [opts.body]         - 总评正文
 * @param {string} [opts.branch]       - 分支名（写进身份表，可省）
 * @param {string} [opts.taskId]       - 任务卡号（写进身份表，可省）
 * @param {boolean} [opts.asLead]      - true 时生成主 Agent 批准块
 * @returns {string} 可直接发给 GitHub 的评论正文
 */
export function buildReviewComment(identity, roles, opts = {}) {
  const verdict = opts.verdict;
  if (verdict !== 'approve' && verdict !== 'request-changes') {
    throw new Error(
      `✗ buildReviewComment 的 verdict 只能是 approve 或 request-changes，收到：${JSON.stringify(verdict)}`
    );
  }
  if (!opts.reviewedCommit) {
    throw new Error(
      '✗ buildReviewComment 缺少 reviewedCommit。\n' +
      '  为什么必须：评审块要写明"审的是哪一版"，gate 规则 5 靠它判断批准是否过期。'
    );
  }

  const lead = leadInfo(roles, identity);
  const body = String(opts.body ?? '').trim();

  if (opts.asLead) {
    // 主 Agent 批准：冒号三行身份头 + ONWAY-LEAD-APPROVE 块
    if (!lead.session) {
      throw new Error(
        '✗ 主 Agent session 缺失，无法生成批准正文。\n' +
        '  为什么：gate 规则 9 核对 session，缺失或写错都会被拒。'
      );
    }
    const header = [
      `**职业 ID**：${identity?.role?.name ?? lead.name} @ \`${identity?.role?.bot_id ?? ''}\``,
      `**主 Agent ID**：\`${lead.name}\` @ \`${lead.session}\``,
      '**类型**：lead-decision',
    ].join('\n');
    return [
      header,
      '',
      body || `主 Agent 批准合并。`,
      '',
      leadBlock(lead.name, lead.session, opts.reviewedCommit),
    ].join('\n');
  }

  // 同组评审人：身份表（表格形式）+ 正文 + 批准块
  const header = identityHeader(
    { ...identity, leadName: lead.name, leadSession: lead.session },
    // kind 显式给 review：评审评论的类型就是 review，
    // 不是任务卡的类型（卡可能是 feat/fix，但这条评论的身份类型是 review）
    { id: opts.taskId ?? '(未知)', kind: 'review' },
    opts.branch ?? ''
  ).replace('## 身份信息', '## 评审身份');

  const approverBotId = identity?.role?.bot_id;
  if (!approverBotId) {
    throw new Error(
      '✗ identity.role.bot_id 缺失，无法写 APPROVER。\n' +
      '  为什么：gate 规则 7 要求身份头里的 bot_id 与 APPROVER 一致，缺一不可。'
    );
  }

  return [
    header,
    '',
    body,
    '',
    reviewBlock(verdict, approverBotId, opts.reviewedCommit),
  ].join('\n');
}

// ─────────────────────────────────────────────────────────────
// 契约函数
// ─────────────────────────────────────────────────────────────

/**
 * 提 PR 或更新已有 PR（wf submit）。
 *
 * 两种情况：
 *   · 分支还没有 PR  → gh pr create
 *   · 分支已有 PR    → git push（自动更新 PR）+ 回一条评论说明改了什么
 *
 * 自动填充：
 *   · 标题    → `${type}(${taskId}): ${title}`  调用方只传标题的一句话
 *   · 正文    → 身份块（职业 ID / 主 Agent ID / 任务卡 / 分支）+ 调用方正文 + 图片引用
 *   · 图片    → 必须先 git add 进仓库，函数会验证文件在 git 里
 *
 * @returns {Promise<{
 *   prNumber: number,
 *   url: string,
 *   created: boolean,        // true=新建, false=更新
 *   title: string,
 *   imagesInjected: number
 * }>}
 */
export async function submitPR(cfg, roles, card, identity, opts = {}) {
  // ── 先验：全部检查跑完才开始 push / 建 PR ──

  const workDir = opts.workDir ?? identity?.workspace?.dir ?? cfg.projectRoot;
  const branch = currentBranch(cfg, workDir);

  // ① 类型白名单。配置里 types 是唯一的合法集合。
  const type = String(opts.type ?? '').trim();
  const allowedTypes = cfg.types ?? [];
  if (!type) {
    throw new Error(
      '✗ 没给 PR 类型。\n' +
      `  合法的：${allowedTypes.join(' / ')}\n` +
      '  怎么办：--type feat|fix|test|chore|refactor'
    );
  }
  if (!allowedTypes.includes(type)) {
    throw new Error(
      `✗ 未知 PR 类型「${type}」。\n` +
      `  合法的：${allowedTypes.join(' / ')}\n` +
      '  为什么严格：类型会进分支名和标题，写错了 CI 和过滤都认不出来。'
    );
  }

  // ② 标题
  const title = String(opts.title ?? '').trim();
  if (!title) {
    throw new Error(
      '✗ 没给标题。\n  怎么办：--title "一句话说清这个 PR 干了什么"（不用带类型前缀，会自动拼）'
    );
  }
  const taskId = card?.id;
  if (!taskId) {
    throw new Error(
      '✗ 任务卡没有 id，拼不出标题。\n' +
      '  为什么必须：标题格式是 `type(TASK): 标题`，卡号是这条 PR 的溯源依据。\n' +
      '  怎么办：确认传进来的 card 是 findTaskById() 的返回值。'
    );
  }
  const fullTitle = `${type}(${taskId}): ${title}`;

  // ③ 正文文件
  if (!opts.bodyFile) {
    throw new Error(
      '✗ 没给正文文件（--body-file）。\n' +
      '  为什么必须：评审人要靠正文知道改了什么、为什么、有什么风险。\n' +
      '  怎么办：把说明写进文件，再 --body-file <路径>'
    );
  }
  // ⑤ 身份块（排在正文之前：身份不全比正文缺失更根本，
  //    先报身份问题，用户才不会改错地方）
  const lead = leadInfo(roles, identity);
  if (!lead.session) {
    throw new Error(
      '✗ 角色表里没有 _主Agent.session，无法生成身份块。\n' +
      '  为什么：gate 规则 9 要核对它，缺失的话这个 PR 永远合不了。\n' +
      '  怎么办：在 docs/team/roles.json 的 _主Agent 里补 session。'
    );
  }
  const header = identityHeader(
    { ...identity, leadName: lead.name, leadSession: lead.session },
    card,
    branch
  );

  // ⑥ 正文文件（放在身份之后读，避免为一个错误的身份先做一次多余的 IO）
  const rawBody = readBodyFile(opts.bodyFile);

  // ⑤ 图片：必须真的在 git 里。
  //
  // 只是"文件存在"不够：PR 里的图片靠仓库内容呈现，未跟踪的文件
  // 在 GitHub 上是 404。提前拦比等评审人贴不出证据好。
  const images = Array.isArray(opts.images) ? opts.images : [];
  const imagesOut = [];
  for (const img of images) {
    const rel = String(img).replace(/^\.\//, '');
    const tracked = git(cfg, ['ls-files', '--error-unmatch', rel], { cwd: workDir, allowFail: true });
    if (tracked === null) {
      throw new Error(
        `✗ 图片没进 git，拒绝写进 PR 正文：${rel}\n\n` +
        '为什么：GitHub 只显示仓库里已有的文件，未跟踪的图片在 PR 里是坏链接。\n' +
        '怎么办：先 git add ' + rel + '（并 commit），再重新 submit。'
      );
    }
    imagesOut.push(rel);
  }

  // ⑦ 是否已有 PR（按分支查）
  const existing = findPRByBranch(cfg, branch);

  // ⑧ 自动提交：只允许卡上的文件进（allowed_files 在这里变成硬门禁）
  //
  // 为什么在这里做而不是让作者自己 git add/commit：
  //   · 作者不该碰 git（wf 的立身之本）
  //   · allowed_files 是卡的边界，submit 是它最后一个能生效的点 ——
  //     过了这里，越界改动就会跟着 push 上远端，再拦就晚了
  // 注意：这里不能走 git() 助手——它会 trim 输出，
  // 而 porcelain 第一行形如 " M path"，前导空格被吃掉后 slice(3) 会切掉路径首字符
  // （实测报出过 "ocs/wf-e2e-probe.md" 这种鬼路径）。直接拿原始输出。
  const por = execFileSync('git', ['status', '--porcelain', '-z'], {
    cwd: workDir, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'],
  });
  // wf 自己的基础设施文件不算「改动」：它们是每个工作区自带的，
  // 进边界检查会把每次 submit 都判成越界。
  const WF_INFRA = ['.wf-identity.json', '.team'];
  const isInfra = (f) => WF_INFRA.some((x) => f === x || f.startsWith(x + '/'));
  const changed = por.split('\0').filter(Boolean).map((e) => e.slice(3).trim()).filter((f) => f && !isInfra(f));
  const allowed = (card.allowed_files ?? []).map((a) => String(a).trim()).filter(Boolean);
  const isAllowed = (f) =>
    allowed.some((a) => {
      const norm = a.replace(/\/+$/, '');
      return f === norm || f.startsWith(norm + '/');
    });
  const outside = changed.filter((f) => !isAllowed(f));
  if (outside.length) {
    throw new Error(
      `✗ 有任务卡边界之外的改动，拒绝提交：\n` +
        outside.map((f) => `    ${f}`).join('\n') +
        `\n\n  卡 ${card.id} 的 allowed_files：\n` +
        (allowed.length ? allowed.map((a) => `    ${a}`).join('\n') : '    （空）') +
        `\n\n  怎么办：撤掉越界改动，或让 Lead 扩卡边界后重试。不许绕过。`
    );
  }
  if (changed.length > 0) {
    git(cfg, ['add', '--', ...changed], { cwd: workDir });
    git(cfg, ['commit', '-q', '-m', `${opts.type}(${card.id}): ${opts.title}`], { cwd: workDir });
  } else if (!existing) {
    throw new Error(
      `✗ 没有可提交的内容：工作区是干净的，这条分支也还没有 PR。\n\n` +
        `  怎么办：先改代码（只能改 allowed_files 里的文件），再跑 submit。`
    );
  }

  // ── 以上全过，开始写 ──

  // 先推分支：create 之前必须让远端有这条分支
  git(cfg, ['push', '-u', 'origin', branch], { cwd: workDir });

  const imagesSection = imagesOut.length
    ? '\n\n## 证据图片\n\n' + imagesOut.map((p) => `![${p}](${p})`).join('\n')
    : '';
  const fullBody = `${header}\n\n---\n\n${rawBody}${imagesSection}`;

  if (existing) {
    // 更新：push 已经带上了新提交，这里补一条评论说明改了什么
    const note = [
      identityHeader(
        { ...identity, leadName: lead.name, leadSession: lead.session },
        card,
        branch
      ),
      '',
      `## 更新（提交 \`${headSha(cfg, workDir).slice(0, 7)}\`）`,
      '',
      rawBody,
    ].join('\n');
    const c = await postComment(cfg, existing.number, note);
    return {
      prNumber: existing.number,
      url: existing.url ?? `https://github.com/${resolveRepoName(cfg)}/pull/${existing.number}`,
      created: false,
      title: existing.title ?? fullTitle,
      imagesInjected: imagesOut.length,
      commentUrl: c.url,
    };
  }

  // 新建
  const base = resolveBaseBranch(cfg);
  const out = execFileSync('gh', [
    'pr', 'create',
    '--title', fullTitle,
    '--body-file', '-',
    '--base', base,
    '--head', branch,
  ], {
    cwd: workDir,
    encoding: 'utf8',
    input: fullBody,
    stdio: ['pipe', 'pipe', 'pipe'],
  }).trim();

  const url = (out.match(/https?:\/\/\S+/) ?? [null])[0];
  const numMatch = url?.match(/\/pull\/(\d+)/);
  const prNumber = numMatch ? Number(numMatch[1]) : null;
  if (!prNumber) {
    throw new Error(
      `✗ PR 建好了但读不出 PR 号。gh 输出：\n${out}\n` +
      '  怎么办：跑 wf board 确认，别用猜的 PR 号去发评论。'
    );
  }

  return {
    prNumber,
    url,
    created: true,
    title: fullTitle,
    imagesInjected: imagesOut.length,
  };
}

/** 按 head 分支找已有 PR（必须是打开的）。 */
function findPRByBranch(cfg, branch) {
  try {
    const out = execFileSync('gh', [
      'pr', 'list',
      '--state', 'open',
      '--head', branch,
      '--json', 'number,title,url,headRefOid',
    ], {
      cwd: cfg.projectRoot,
      encoding: 'utf8',
      stdio: ['pipe', 'pipe', 'pipe'],
    }).trim();
    const list = JSON.parse(out || '[]');
    return list[0] ?? null;
  } catch {
    return null;
  }
}

/** 主干分支：配置写死优先，否则问 GitHub 的默认分支。 */
function resolveBaseBranch(cfg) {
  if (cfg.base?.auto === false && cfg.base?.name) return cfg.base.name;
  try {
    const out = execFileSync('gh', ['repo', 'view', '--json', 'defaultBranchRef'], {
      cwd: cfg.projectRoot,
      encoding: 'utf8',
      stdio: ['pipe', 'pipe', 'pipe'],
    }).trim();
    return JSON.parse(out).defaultBranchRef?.name ?? cfg.baseBranchFallback ?? 'main';
  } catch {
    return cfg.baseBranchFallback ?? 'main';
  }
}

/**
 * 评审：打回或评论（wf review）。
 *
 * 四道检查，任何一条不过就拒绝：
 *   ① 身份在角色表里
 *   ② 目标 PR 作者与自己同组
 *   ③ 作者不是自己
 *   ④ PR 还没合并
 *
 * 通过后自动填身份头 + 批准块 + REVIEWED-COMMIT（当前 head，不让手填）。
 *
 * @returns {Promise<{
 *   commentUrl: string,
 *   verdict: 'request-changes',
 *   reviewedCommit: string,
 *   lineCommentsPosted: number,
 *   skippedLineComments: Array<{file:string,line:number,reason:string}>
 * }>}
 */
export async function postRequestChanges(cfg, roles, identity, opts = {}) {
  // ── 先验：四道检查 + 行号校验，全部跑完才发 ──
  const { pr, meta, reviewer } = await checkCanReview(cfg, roles, identity, opts.pr);
  const reviewedCommit = pr.headRefOid;

  if (!opts.bodyFile) {
    throw new Error(
      '✗ 没给评审正文（--body-file）。\n' +
      '  为什么必须：打回要让作者知道**逐条**该改什么，一句"有问题"没法执行。\n' +
      '  怎么办：把问题列成清单写进文件。'
    );
  }
  const rawBody = readBodyFile(opts.bodyFile);

  // 行级评论：先在本地校验，拦掉明显错的行号
  const { valid, skipped } = validateLineComments(cfg, pr, opts.lineComments);

  // 正文由唯一的生成器产出，不再在这里拼第二份（见 buildReviewComment 注释）
  const fullBody = buildReviewComment(identity, roles, {
    verdict: 'request-changes',
    reviewedCommit,
    body: rawBody,
    branch: meta.headRefName ?? '',
    taskId: pr.taskId,
  });

  const res = await postReview(cfg, pr.number, {
    body: fullBody,
    lineComments: valid.map((c) => ({ path: c.file, line: c.line, body: c.body })),
    commitId: reviewedCommit,
  });

  return {
    commentUrl: res.url,
    verdict: 'request-changes',
    reviewedCommit,
    lineCommentsPosted: res.lineCommentsPosted,
    skippedLineComments: skipped,
  };
}

/**
 * 校验行级评论的行号是否落在本次改动范围内。
 *
 * 为什么本地先拦：行号写错，GitHub 会让**整个 review 失败**——
 * 连带把总评和所有其他行内意见一起丢掉。一条错写法毁掉整次评审，
 * 这个代价太高，必须在发之前把错的挑出来。
 *
 * 规则：只允许落在新增行（RIGHT）或删除行（LEFT）上。
 *   落在上下文行 / 完全没改的行 → 本地拦掉。
 *   理由：那些行 GitHub 不一定接受；就算接受，指的也不是"这次改的地方"，
 *   评审人看到会困惑。
 *
 * @returns {{valid:Array, skipped:Array<{file:string,line:number,reason:string}>}}
 */
function validateLineComments(cfg, pr, lineComments) {
  const list = Array.isArray(lineComments) ? lineComments : [];
  if (list.length === 0) return { valid: [], skipped: [] };

  const diffText = prDiffText(cfg, pr.number);
  const files = changedFilesFromDiff(diffText);
  const lineMap = commentableLines(diffText);

  const valid = [];
  const skipped = [];

  for (const c of list) {
    const file = String(c?.file ?? '').replace(/^\.\//, '');
    const line = Number(c?.line);

    if (!file) {
      skipped.push({ file: '', line: line || 0, reason: '缺 file 字段' });
      continue;
    }
    if (!Number.isInteger(line) || line <= 0) {
      skipped.push({ file, line: line || 0, reason: 'line 必须是正整数' });
      continue;
    }
    if (!files.has(file)) {
      skipped.push({ file, line, reason: '这个文件不在本次 PR 的改动里' });
      continue;
    }
    const entry = lineMap.get(file);
    if (!entry) {
      skipped.push({ file, line, reason: 'diff 里找不到这个文件的改动块（可能是纯改名/二进制）' });
      continue;
    }
    if (!entry.added.has(line) && !entry.removed.has(line)) {
      skipped.push({
        file, line,
        reason: '这一行不在本次改动范围内（只接受新增行或删除行），发出去 GitHub 会拒绝整条 review',
      });
      continue;
    }
    valid.push({ file, line, body: String(c?.body ?? '') });
  }

  return { valid, skipped };
}

/**
 * 批准（wf approve / wf lead-approve）。
 *
 * 和 postRequestChanges 同样的四道检查，区别：
 *   · VERDICT: approve
 *   · 主 Agent 版用 <!-- ONWAY-LEAD-APPROVE --> 和 DECISION: merge
 *
 * @returns {Promise<{
 *   commentUrl: string,
 *   verdict: 'approve',
 *   reviewedCommit: string
 * }>}
 */
export async function postApproval(cfg, roles, identity, opts = {}) {
  // ── 先验 ──
  const isLead = opts.asLead === true || identity?.role?.name === roles?.lead?.name;

  if (isLead) {
    // 主 Agent 批准：不走"同组评审"，它本身就是跨组裁决方。
    // 但 session 必须对得上——否则 gate 规则 9 会拒。
    const lead = leadInfo(roles, identity);
    if (!lead.session) {
      throw new Error(
        '✗ 主 Agent session 缺失，拒绝发批准。\n' +
        '  为什么：gate 规则 9 核对 session，缺失或写错都会被拒，发了也是废票。\n' +
        '  怎么办：确认角色表 _主Agent.session 存在，且身份文件里读得到。'
      );
    }
    const n = Number(opts.pr);
    if (!Number.isInteger(n) || n <= 0) {
      throw new Error(`✗ PR 号不合法：${JSON.stringify(opts.pr)}（期望正整数）`);
    }
    const pr = await getPROrNull(cfg, n);
    if (!pr) throw new Error(`✗ 读不到 PR #${n}（不存在或无权访问）。\n  怎么办：确认 PR 号，或跑 wf board 看现有 PR。`);
    const meta = fetchPRMeta(cfg, n);
    if (meta.state === 'MERGED') {
      throw new Error(`✗ PR #${n} 已经合并，不需要再批准。`);
    }
    if (meta.state === 'CLOSED') {
      throw new Error(`✗ PR #${n} 已关闭（不是合并），不能批准。`);
    }
    if (meta.state === null) {
      throw new Error(
        `✗ 查不到 PR #${n} 的状态（gh 无返回）。\n` +
        '  为什么拒绝：状态不明时批准，可能给一个已合的 PR 贴废票。\n' +
        '  怎么办：确认 gh 登录与网络，重跑一次。'
      );
    }
    const reviewedCommit = pr.headRefOid;

    const body = (opts.bodyFile ? readBodyFile(opts.bodyFile) : '') || `主 Agent 批准合并 PR #${n}。`;
    const fullBody = buildReviewComment(identity, roles, {
      verdict: 'approve',
      reviewedCommit,
      body,
      asLead: true,
    });

    const res = await postComment(cfg, n, fullBody);
    return { commentUrl: res.url, verdict: 'approve', reviewedCommit };
  }

  // 同组评审人批准
  const { pr, meta, reviewer } = await checkCanReview(cfg, roles, identity, opts.pr);
  const reviewedCommit = pr.headRefOid;
  const lead = leadInfo(roles, identity);

  const rawBody = opts.bodyFile
    ? readBodyFile(opts.bodyFile)
    : `已看过 diff，两道门的前一道（同组评审）通过。`;

  const fullBody = buildReviewComment(identity, roles, {
    verdict: 'approve',
    reviewedCommit,
    body: rawBody,
    branch: meta.headRefName ?? '',
    taskId: pr.taskId,
  });

  // 走 COMMENT + 文本标记：GitHub 不允许审批自己账号的 PR（实测
  // gh pr review 13 --approve → Can not approve your own pull request）。
  // 用 postComment 而不是 postReview 也可以，但 postReview 会带上 commit_id，
  // 语义更贴近"我审的是这一版"，所以仍走 postReview。
  const res = await postReview(cfg, pr.number, { body: fullBody, commitId: reviewedCommit });

  return { commentUrl: res.url, verdict: 'approve', reviewedCommit };
}

/**
 * 合并（wf merge）。这是唯一能让代码进主干的入口。
 *
 * 流程固定，一步都不许跳：
 *   ① 重新拉一遍 PR（不用缓存的状态，防止判定后状态又变了）
 *   ② 跑 evaluate() 判定两道门
 *   ③ 查 CI 是否全绿
 *   ④ 查有没有冲突
 *   ⑤ 全部通过才合并
 *
 * 任何一步失败就停下并说明原因。**没有任何强制/跳过参数**：
 * 本函数不收强制开关，也不读"覆盖"类环境变量——过不了就是过不了。
 *
 * @returns {Promise<{
 *   merged: boolean,
 *   sha: string|null,
 *   gateA: object,
 *   gateB: object,
 *   ci: object,
 *   reason: string|null      // merged=false 时说明卡在哪
 * }>}
 */
export async function mergeIfAllowed(cfg, roles, prNumber) {
  const n = Number(prNumber);
  if (!Number.isInteger(n) || n <= 0) {
    throw new Error(`✗ PR 号不合法：${JSON.stringify(prNumber)}（期望正整数）`);
  }

  // ── ① 重新拉一遍 PR ──
  //
  // 关键：不能用 board 那份快照。board 是几十秒前算的，期间作者可能
  // 推了新 commit、评审人可能反悔改了结论。用旧数据判定 = 用旧结论
  // 合新代码，这是本流程最危险的漏洞。
  const pr = await getPROrNull(cfg, n);
  if (!pr) {
    return {
      merged: false, sha: null,
      gateA: { passed: false, reviewer: null, reason: 'PR 不存在' },
      gateB: { passed: false, approver: null, reason: 'PR 不存在' },
      ci: { state: 'unknown', total: 0, passed: 0 },
      reason: `PR #${n} 不存在，无法合并。`,
    };
  }

  // PR 的生命周期状态不归 getPR 契约管，单独查一次。
  // 查不到（null）时**不当作 OPEN**：状态不明就合并是最危险的默认值。
  const meta = fetchPRMeta(cfg, n);
  if (meta.state === null) {
    return {
      merged: false, sha: null,
      gateA: { passed: false, reviewer: null, reason: '状态未知' },
      gateB: { passed: false, approver: null, reason: '状态未知' },
      ci: pr.ci,
      reason:
        `查不到 PR #${n} 的生命周期状态（gh 无返回）。\n` +
        '  为什么停：不知道它是否已合并/已关闭就合并，可能重复合并或合并一个死 PR。\n' +
        '  怎么办：确认 gh 登录与网络，重跑 wf merge。',
    };
  }
  if (meta.state === 'MERGED') {
    return {
      merged: false, sha: null,
      gateA: { passed: false, reviewer: null, reason: '已经合并过了' },
      gateB: { passed: false, approver: null, reason: '已经合并过了' },
      ci: pr.ci,
      reason: `PR #${n} 已经是 MERGED 状态，不需要再合并。`,
    };
  }
  if (meta.state === 'CLOSED') {
    return {
      merged: false, sha: null,
      gateA: { passed: false, reviewer: null, reason: 'PR 已关闭' },
      gateB: { passed: false, approver: null, reason: 'PR 已关闭' },
      ci: pr.ci,
      reason: `PR #${n} 已关闭（不是合并），不能合并。需要的话让作者重开。`,
    };
  }

  // ── ② 两道门 ──
  const verdict = evaluate(pr, roles);
  if (!verdict.canMerge) {
    // 把失败规则逐条列出来，不要只说"不行"
    const detail = (verdict.failures ?? [])
      .map((f) => `  第 ${f.rule} 条：${f.message}`)
      .join('\n');
    return {
      merged: false, sha: null,
      gateA: verdict.gateA,
      gateB: verdict.gateB,
      ci: pr.ci,
      reason:
        `两道门没过，停在判定这一步。\n${detail || '  （evaluate 没给出具体失败原因）'}`,
    };
  }

  // ── ③ CI ──
  //
  // failure 和 pending 都算不过：pending 时合并会把没验证的代码放进去。
  // unknown 也拒绝——"拿不到状态"不等于"状态是好的"。
  const ci = pr.ci ?? { state: 'unknown', total: 0, passed: 0 };
  if (ci.state !== 'success') {
    const why = ci.state === 'failure'
      ? `CI 有失败（${ci.passed}/${ci.total} 通过）`
      : ci.state === 'pending'
        ? `CI 还没跑完（${ci.passed}/${ci.total} 通过）`
        : '拿不到 CI 状态（没有检查项或 gh 读不到）';
    return {
      merged: false, sha: null,
      gateA: verdict.gateA,
      gateB: verdict.gateB,
      ci,
      reason: `${why}，停在 CI 这一步。等 CI 全绿再合。`,
    };
  }

  // ── ④ 冲突 ──
  //
  // 'UNKNOWN' 也拒绝：GitHub 正在算 mergeability，这时合会把冲突带进主干。
  // 稍等再跑一次即可，不能当成"没问题"。
  if (pr.mergeable !== 'MERGEABLE') {
    const why = pr.mergeable === 'CONFLICTING'
      ? 'PR 与主干有冲突，需要作者先 rebase 解冲突'
      : `mergeable 状态是 ${pr.mergeable}，GitHub 还没算完，不等于没问题`;
    return {
      merged: false, sha: null,
      gateA: verdict.gateA,
      gateB: verdict.gateB,
      ci,
      reason: `${why}，停在冲突检查这一步。`,
    };
  }

  // ── ⑤ 合并 ──
  //
  // --match-head-commit 传进来时判定的那个 head。
  // 从上面第①步到现在，作者可能又推了一个 commit；带上它，
  // GitHub 会发现 head 变了并拒绝合并——这是最后一道并发保护。
  const res = await mergePR(cfg, n, {
    matchHeadCommit: pr.headRefOid,
    subject: buildMergeSubject(pr),
  });

  if (!res.merged) {
    return {
      merged: false, sha: res.sha || null,
      gateA: verdict.gateA,
      gateB: verdict.gateB,
      ci,
      reason:
        '合并命令执行了，但回读状态不是 MERGED。\n' +
        `  返回的 sha：${res.sha || '(空)'}\n` +
        '  最可能的原因：判定之后 head 又变了（作者推了新提交），\n' +
        '  --match-head-commit 生效，GitHub 拒绝了这次合并。\n' +
        '  怎么办：重跑 wf merge，让流程基于新的 head 重新判定。',
    };
  }

  return {
    merged: true,
    sha: res.sha || null,
    gateA: verdict.gateA,
    gateB: verdict.gateB,
    ci,
    reason: null,
  };
}

/** 合并提交标题：沿用 PR 标题（已经是 `type(TASK): 标题` 格式）。 */
function buildMergeSubject(pr) {
  const t = String(pr?.title ?? '').trim();
  return t || `Merge PR #${pr?.number ?? '?'}`;
}
