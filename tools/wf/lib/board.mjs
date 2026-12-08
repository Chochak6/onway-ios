// wf/lib/board.mjs —— PR 状态看板（主 Agent 每轮第一个跑的命令）
//
// 它只回答一个问题：**每个 PR 卡在哪一步、下一步该派给谁。**
// 不回答"这个 PR 好不好"——那是评审人的事。
//
// 设计约束：
//   · 纯展示层。不写 GitHub、不改本地状态，跑一百次副作用都是零。
//   · 状态由**最后一次带标记的评审**决定，不是"是否存在过 approve"。
//     批准后又被打回，就不能还算批准——顺序判错会把该回炉的 PR 报成可合并。
//   · 判不了就说判不了（身份未知、角色表查不到），不许猜一个看起来合理的结论。
//
// ⚠ 本文件里的 judge() 是**临时判定**，等 T61 的 evaluate() 落地后必须替换。
//   替换点只有两处，见文件末尾 TODO(T61)。

import { peersOf, findRole } from './project.mjs';
import { listOpenPRs, listMergedPRs, humanAge, gateStatus } from './github.mjs';

// ─────────────────────────────────────────────────────────────
// 显示宽度：中文占两列
// ─────────────────────────────────────────────────────────────
//
// 不处理宽字符的话，只要有一个中文角色名，整张表的列就会歪，
// 而这张表的存在意义就是"一眼看出卡在哪"。歪了就没意义了。

function displayWidth(s) {
  let w = 0;
  for (const ch of String(s)) {
    const cp = ch.codePointAt(0);
    // 全角/CJK/假名/韩文/全角标点 等按 2 计；其余按 1 计。
    // 这是终端近似，不追求 Unicode 全表精确——够用即可。
    if (
      (cp >= 0x1100 && cp <= 0x115f) ||
      (cp >= 0x2e80 && cp <= 0xa4cf) ||
      (cp >= 0xac00 && cp <= 0xd7a3) ||
      (cp >= 0xf900 && cp <= 0xfaff) ||
      (cp >= 0xfe30 && cp <= 0xfe6f) ||
      (cp >= 0xff00 && cp <= 0xff60) ||
      (cp >= 0xffe0 && cp <= 0xffe6) ||
      (cp >= 0x1f300 && cp <= 0x1f64f)
    ) {
      w += 2;
    } else {
      w += 1;
    }
  }
  return w;
}

/** 按显示宽度左对齐补空格 */
function pad(s, width) {
  const str = String(s ?? '');
  const gap = width - displayWidth(str);
  return gap > 0 ? str + ' '.repeat(gap) : str;
}

// ─────────────────────────────────────────────────────────────
// 角色解析
// ─────────────────────────────────────────────────────────────

/**
 * PR 作者 → 角色。
 * 返回 { name } 或 { error }——查不到就明说，不退回"未知"继续判。
 */
function authorRole(roles, pr) {
  if (!pr.authorBotId) {
    return { error: 'PR 正文没有「职业 ID」行' };
  }
  const found = roles.byBotId[pr.authorBotId];
  if (!found) {
    return { error: `bot_id ${pr.authorBotId} 不在角色表里` };
  }
  return { name: found.name, role: found };
}

/**
 * 从同组里挑评审人。
 *
 * 规则（按优先级）：
 *   ① 不能是作者本人            —— 硬约束，自审无效
 *   ② 优先没在这个 PR 上留过评审意见的人  —— 避免同一人反复审、也避免"自己给自己续命"
 *   ③ 同组里优先 Senior/Lead    —— 弱启发，让更有经验的人先上
 *
 * 找不到就返回 null 并说明原因（同组只有作者一个人的情况是真实存在的）。
 */
function pickReviewer(roles, authorName, pr) {
  let peers;
  try {
    peers = peersOf(roles, authorName);
  } catch {
    return { name: null, reason: `角色表里没有「${authorName}」` };
  }
  if (peers.length === 0) {
    return { name: null, reason: `「${authorName}」所在组没有其他人可审` };
  }

  const alreadyReviewed = new Set(
    (pr.comments ?? [])
      .filter((c) => c.verdict !== null || c.isLeadApproval)
      .map((c) => c.approverBotId)
      .filter(Boolean)
  );

  const fresh = peers.filter((p) => !alreadyReviewed.has(p.bot_id));
  const pool = fresh.length ? fresh : peers;

  const rank = (n) => {
    if (/^Lead/.test(n)) return 0;
    if (/^Senior/.test(n)) return 1;
    if (/^Junior/.test(n)) return 3;
    return 2;
  };
  const sorted = [...pool].sort((a, b) => rank(a.name) - rank(b.name) || a.name.localeCompare(b.name, 'zh'));

  return { name: sorted[0].name, reason: null };
}

// ─────────────────────────────────────────────────────────────
// 临时判定（等 T61）
// ─────────────────────────────────────────────────────────────

/**
 * 临时判定。返回结构与 gate.mjs 的 evaluate() **完全一致**，
 * 这样 T61 完成后把调用点换掉就行，其余代码一行不用动。
 *
 * 与 evaluate() 的差距（写清楚，免得有人以为它等价）：
 *   · 只要标记存在就认，不校验评论是否带完整身份头（规则 7）
 *   · 不校验主 Agent session 是否等于角色表里的 _主Agent.session（规则 9）
 *   · 不区分「标记在引述里」与「自报」（gate 用先到先得处理）
 *
 * 它够用的地方：board 只用来决定"派给谁"，最终能否合并由 wf merge 再判一次，
 * 两层判定重叠不会造成误合并；真正的阻塞点在 merge 那一层。
 *
 * @returns {{canMerge:boolean, gateA:object, gateB:object, failures:Array}}
 */
function judge(pr, roles) {
  const failures = [];
  const head = pr.headRefOid;

  // ── 门 A：同组评审人批准 ──
  // 取最后一次带 verdict 的评审，而不是"曾经有过 approve"。
  const verdicts = (pr.comments ?? []).filter((c) => c.verdict !== null);
  const lastReview = verdicts.length ? verdicts[verdicts.length - 1] : null;

  let gateA = { passed: false, reviewer: null, reason: null };

  if (!lastReview) {
    gateA.reason = '还没有评审意见';
  } else if (lastReview.verdict !== 'approve') {
    // 'request-changes' 以及任何非 'approve' 的怪值（'approve extra' / 'approve.'）
    // 一律当作未通过。规则 6 的精神：只有精确的 approve 才算批准。
    gateA.reason = lastReview.verdict === 'request-changes'
      ? '最新评审是打回'
      : `最新评审结论是「${lastReview.verdict}」，不是 approve`;
  } else if (!lastReview.reviewedCommit) {
    gateA.reason = '批准没写 REVIEWED-COMMIT，无法确认审的是哪一版';
  } else if (lastReview.reviewedCommit !== head) {
    // 规则 5 在这里的体现：批准后作者又推了 commit，旧批准作废。
    gateA.reason = `批准针对 ${String(lastReview.reviewedCommit).slice(0, 7)}，当前 head 是 ${String(head).slice(0, 7)}（批准已失效）`;
  } else {
    // 同组校验：评审人必须在角色表里、与作者同组、且不是作者本人。
    const reviewerRole = pr.authorBotId ? roles.byBotId[lastReview.approverBotId] : null;
    const author = authorRole(roles, pr);
    if (!reviewerRole) {
      gateA.reason = `评审人 ${lastReview.approverBotId ?? '(空)'} 不在角色表里`;
    } else if (author.error) {
      gateA.reason = `作者身份判不了：${author.error}`;
    } else if (reviewerRole.name === author.name) {
      gateA.reason = '自己审自己，不算';
    } else if (reviewerRole.group !== author.role.group) {
      gateA.reason = `跨组评审（${reviewerRole.group} → ${author.role.group}），不算`;
    } else {
      gateA = { passed: true, reviewer: reviewerRole.name, reason: null };
    }
  }

  if (!gateA.passed) {
    failures.push({ rule: 1, message: gateA.reason, hint: '派同组评审人重审' });
  }

  // ── 门 B：主 Agent 批准 ──
  const leadApprovals = (pr.comments ?? []).filter((c) => c.isLeadApproval === true);
  const lastLead = leadApprovals.length ? leadApprovals[leadApprovals.length - 1] : null;

  let gateB = { passed: false, approver: null, reason: null };
  if (!lastLead) {
    gateB.reason = '还没有主 Agent 批准';
  } else if (!lastLead.reviewedCommit) {
    gateB.reason = '主 Agent 批准缺 REVIEWED-COMMIT';
  } else if (lastLead.reviewedCommit !== head) {
    gateB.reason = `主 Agent 批准针对 ${String(lastLead.reviewedCommit).slice(0, 7)}，head 已变`;
  } else {
    gateB = { passed: true, approver: roles.lead?.name ?? 'lead', reason: null };
  }

  if (!gateB.passed) {
    failures.push({ rule: 8, message: gateB.reason, hint: '交主 Agent 批准' });
  }

  return {
    canMerge: gateA.passed && gateB.passed && pr.ci?.state === 'success' && pr.mergeable === 'MERGEABLE',
    gateA,
    gateB,
    failures,
  };
}

// ─────────────────────────────────────────────────────────────
// 状态分类
// ─────────────────────────────────────────────────────────────

/**
 * 给一个 PR 归类，并给出下一步动作。
 *
 * 判定顺序是刻意排的，改之前先想清楚为什么：
 *   ① 身份        —— 判不了身份，后面的同组/自审全部无从谈起
 *   ② 冲突        —— 有冲突时评审毫无意义，先让作者解
 *   ③ 评审状态    —— 打回 > 批准失效 > 批准中
 *   ④ CI          —— 只在两道门都过了之后才看
 *
 * @returns {{key:string, label:string, action:string, reviewer:string|null}}
 */
function classify(pr, roles) {
  const author = authorRole(roles, pr);

  // ① 身份
  if (author.error) {
    return {
      key: 'no-identity',
      label: '身份未知',
      action: '派回作者补 PR 正文身份表',
      reviewer: null,
    };
  }

  // ② 冲突
  if (pr.mergeable === 'CONFLICTING') {
    return {
      key: 'conflict',
      label: '有冲突',
      action: `派回作者解冲突（${author.name}）`,
      reviewer: null,
    };
  }

  // ③ 评审
  const verdicts = (pr.comments ?? []).filter((c) => c.verdict !== null);
  const lastReview = verdicts.length ? verdicts[verdicts.length - 1] : null;
  const lastLead = (pr.comments ?? []).filter((c) => c.isLeadApproval).pop() ?? null;
  const age = lastReview ? humanAge(lastReview.createdAt) : null;

  if (!lastReview) {
    const pick = pickReviewer(roles, author.name, pr);
    return {
      key: 'no-review',
      label: '无评审',
      action: pick.name
        ? `应派评审（${pick.name}）`
        : `找不到评审人：${pick.reason}`,
      reviewer: pick.name ?? null,
    };
  }

  if (lastReview.verdict !== 'approve') {
    // 打回之后作者有没有再推提交，是两种完全不同的状态，
    // 决定了"球在谁那边"：
    //
    //   reviewedCommit === head  → 作者还没动，球在作者
    //   reviewedCommit !== head  → 作者已经改并推了，球在评审人
    //
    // 判据只能用 reviewedCommit 与当前 head 比：评论的 createdAt 不能作数——
    // 时钟不同步、批量补评论、评论被编辑都会让它说谎；而 head 是内容事实，
    // 评审块里记的 commit 也是内容事实，两者不等就是"代码真的变了"。
    //
    // 之前这里不分情况一律"应派回作者"，导致作者改完后没人催评审人，
    // PR 一直挂着（T72：PR #13、#16 都卡在这）。
    const reviewedAgainst = lastReview.reviewedCommit;
    const authorResponded = Boolean(reviewedAgainst) && reviewedAgainst !== pr.headRefOid;

    if (authorResponded) {
      const pick = pickReviewer(roles, author.name, pr);
      return {
        key: 'awaiting-re-review',
        label: `打回已修（审的是 ${String(reviewedAgainst).slice(0, 7)}），等复审`,
        action: pick.name
          ? `应派复审（${pick.name}）`
          : `应派复审，但找不到评审人：${pick.reason}`,
        reviewer: pick.name ?? null,
      };
    }

    // 打回且作者没动（reviewedCommit 为空也归这里：
    // 无从判断作者是否响应，保守地当"还没响应"处理，不替作者假设已改完）
    return {
      key: 'changes-requested',
      label: `最新评审=打回（${age} 前）`,
      action: `应派回作者（${author.name}）`,
      reviewer: null,
    };
  }

  // approve 但针对旧 commit
  if (lastReview.reviewedCommit && lastReview.reviewedCommit !== pr.headRefOid) {
    const pick = pickReviewer(roles, author.name, pr);
    return {
      key: 'approval-stale',
      label: `批准已失效（head 变了）`,
      action: pick.name
        ? `应派评审人重看（${pick.name}）`
        : `批准已失效，但找不到重审的人：${pick.reason}`,
      reviewer: pick.name ?? null,
    };
  }

  // 同组已批准，看主 Agent
  //
  // 注意这里必须用 verdict.gateA，不能只凭"最新一条 verdict 是 approve"
  // 就认定第一道门过了：judge() 还会校验评审人是否在角色表里、是否同组、
  // 是否自审、身份头是否齐（对应 gate 规则 2/3/4/7）。
  //
  // 之前这里直接返回"同组已批准"，等于绕过了那几道校验，导致
  // 跨组的 approve 在 board 上显示成"已过第一道门，等主 Agent"，
  // 而 gate 实际判的是失败——同一个 PR 两套结论。
  const verdict = judge(pr, roles);

  if (!verdict.gateA.passed) {
    // 第一道门其实没过。区分"有人批准了但不合格"与"还没人审"：
    //   前者要派回作者/换人重审，后者要派评审人。
    const pick = pickReviewer(roles, author.name, pr);
    return {
      key: 'gate-a-failed',
      label: `第一道门未过（${verdict.gateA.reason ?? '批准不合格'}）`,
      action: pick.name
        ? `应派合格评审人（${pick.name}）`
        : `第一道门未过且找不到评审人：${pick.reason}`,
      reviewer: pick.name ?? null,
    };
  }

  if (!lastLead || (lastLead.reviewedCommit && lastLead.reviewedCommit !== pr.headRefOid)) {
    return {
      key: 'wait-lead',
      label: `同组已批准（${age} 前）`,
      action: lastLead ? '主 Agent 批准已失效 → 请重新批准' : '等主 Agent 批准',
      reviewer: null,
    };
  }

  // ④ CI / 可合并
  if (verdict.canMerge) {
    return {
      key: 'mergeable',
      label: '两道门齐 + CI 绿',
      action: '跑 wf merge',
      reviewer: null,
    };
  }

  const ci = pr.ci?.state ?? 'unknown';
  if (ci === 'failure') {
    return {
      key: 'ci-failed',
      label: `两道门齐，但 CI 红（${pr.ci.passed}/${pr.ci.total}）`,
      action: `派回作者查 CI（${author.name}）`,
      reviewer: null,
    };
  }
  if (ci === 'pending') {
    return {
      key: 'ci-pending',
      label: `两道门齐，CI 还没跑完（${pr.ci.passed}/${pr.ci.total}）`,
      action: '等 CI',
      reviewer: null,
    };
  }
  return {
    key: 'ci-unknown',
    label: '两道门齐，但拿不到 CI 状态',
    action: '人工确认 CI 后再合并',
    reviewer: null,
  };
}

// ─────────────────────────────────────────────────────────────
// 出口
// ─────────────────────────────────────────────────────────────

/** 取展示用的一段文字：状态 + 动作，给非 JSON 输出排版用。 */
function formatRow(pr, classes) {
  return {
    number: pr.number,
    title: pr.title,
    group: classes.group ?? '',
    author: classes.author ?? '',
    status: classes.label,
    action: classes.action,
  };
}

/**
 * 打印看板。
 * @param {object} cfg
 * @param {object} roles
 * @param {object} [opts]
 * @param {boolean} [opts.json] - 输出结构化数据，给程序用
 */
export async function printBoard(cfg, roles, opts = {}) {
  const now = Date.now();
  const gate = await gateStatus();
  const prs = await listOpenPRs(cfg);

  const rows = prs.map((pr) => {
    const author = authorRole(roles, pr);
    const c = classify(pr, roles);
    return {
      pr,
      authorName: author.error ? null : author.name,
      groupName: author.error ? null : author.role.group,
      ...c,
    };
  });

  const mergeable = rows.filter((r) => r.key === 'mergeable');
  const pending = rows.filter((r) => r.key !== 'mergeable');

  if (opts.json) {
    const merged = await listMergedPRs(cfg, 5);
    console.log(JSON.stringify({
      generatedAt: new Date(now).toISOString(),
      // 判定来源：'gate' 表示批准块由 gate.mjs 解析，'fallback' 表示降级
      judgeBy: gate.available ? 'gate' : 'fallback',
      judgeWarning: gate.available ? null : String(gate.error).split('\n')[0],
      open: pending.map((r) => ({
        number: r.pr.number,
        title: r.pr.title,
        taskId: r.pr.taskId,
        group: r.groupName,
        author: r.authorName,
        state: r.key,
        statusLabel: r.label,
        action: r.action,
        ci: r.pr.ci,
        mergeable: r.pr.mergeable,
        head: r.pr.headRefOid,
      })),
      mergeable: mergeable.map((r) => ({
        number: r.pr.number,
        title: r.pr.title,
        taskId: r.pr.taskId,
        group: r.groupName,
        author: r.authorName,
        ci: r.pr.ci,
      })),
      merged: merged.map((m) => ({ number: m.number, title: m.title, mergedAt: m.mergedAt })),
    }, null, 2));
    return;
  }

  const out = [''];

  // 判定来源要写在输出里，不能藏在代码注释里：
  // 看板说"可合并"时，主 Agent 必须知道这是谁算的。降级判定给的结论
  // 和 gate 给的结论，可信度差一个档次，输出必须能区分。
  if (!gate.available) {
    out.push(`⚠ 批准块判定用的是降级规则（gate.mjs 不可用：${String(gate.error).split('\n')[0]}）`);
    out.push(`  「可合并」的结论仅供参考，合并前必须由 wf merge 用 gate 再判一次。`);
    out.push('');
  }

  // ── 未合并 ──
  out.push(`未合并 PR（${pending.length}）`);
  out.push('');
  if (pending.length === 0) {
    out.push('  没有卡住的 PR。');
    out.push('');
  } else {
    // 列宽按实际内容算，避免角色名长短不一导致错位
    const wNum = Math.max(4, ...pending.map((r) => `#${r.pr.number}`.length));
    const wGroup = Math.max(4, ...pending.map((r) => displayWidth(r.groupName ?? '—')));
    const wAuthor = Math.max(6, ...pending.map((r) => displayWidth(r.authorName ?? '—')));
    const wStatus = Math.max(8, ...pending.map((r) => displayWidth(r.label)));

    for (const r of pending) {
      out.push(
        '  ' +
        pad(`#${r.pr.number}`, wNum) + '  ' +
        pad(r.groupName ?? '—', wGroup) + '  ' +
        pad(r.authorName ?? '—', wAuthor) + '  ' +
        pad(r.label, wStatus) + '  ' +
        '→ ' + r.action
      );
    }
    out.push('');
  }

  // ── 可合并 ──
  out.push(`可合并（${mergeable.length}）`);
  out.push('');
  if (mergeable.length === 0) {
    out.push('  暂无。');
    out.push('');
  } else {
    for (const r of mergeable) {
      out.push(`  #${r.pr.number}  ${r.groupName ?? '—'}  ${r.authorName ?? '—'}   两道门齐 + CI 绿    → 跑 wf merge --pr ${r.pr.number}`);
    }
    out.push('');
  }

  // ── 已合并 ──
  const merged = await listMergedPRs(cfg, 5);
  out.push(`已合并（最近 ${merged.length}）`);
  out.push('');
  out.push(merged.length ? '  ' + merged.map((m) => `#${m.number}`).join(' / ') : '  还没有已合并的 PR。');
  out.push('');

  console.log(out.join('\n'));
}

/**
 * 打印已合并清单。
 * @param {object} cfg
 * @param {object} [opts]
 * @param {boolean} [opts.json]
 * @param {number} [opts.limit]
 */
export async function printMerged(cfg, opts = {}) {
  const limit = Math.max(1, Math.floor(Number(opts.limit) || 10));
  const list = await listMergedPRs(cfg, limit);

  if (opts.json) {
    console.log(JSON.stringify(list, null, 2));
    return;
  }

  const out = [''];
  out.push(`已合并（最近 ${list.length} 条）`);
  out.push('');
  if (list.length === 0) {
    out.push('  还没有已合并的 PR。');
    out.push('');
  } else {
    const w = Math.max(4, ...list.map((m) => `#${m.number}`.length));
    for (const m of list) {
      out.push(`  ${pad(`#${m.number}`, w)}  ${pad(humanAge(m.mergedAt), 5)}前  ${m.title}`);
    }
    out.push('');
  }
  console.log(out.join('\n'));
}

// TODO(T61): gate.mjs 的 evaluate() 落地后，做这两处替换：
//   ① 顶部加：import { evaluate } from './gate.mjs';
//   ② judge() 的函数体整体删掉，改成：function judge(pr, roles) { return evaluate(pr, roles); }
//   其余代码不动——classify() 只用 judge() 的返回值判断 canMerge。
// 在那之前不要在这里补规则：两份真相一定会漂移，漂移的那天没人知道该信哪份。
