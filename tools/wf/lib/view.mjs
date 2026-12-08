// wf/lib/view.mjs —— 两个只读视图：pending（我该审的）与 show（看一个 PR）
//
// 为什么单独一个文件：board.mjs 已经很长，且它面向「主 Agent 的全局视角」；
// 这两个面向「某个具体的人」。混在一起会让 board 的判定逻辑被视图需求牵走。
//
// 只读。不发评论、不改状态。

import { getPR } from './github.mjs';

/** 把 ISO 时间变成「2h」「13m」这种人话 */
function humanAge(iso) {
  const t = Date.parse(iso);
  if (!Number.isFinite(t)) return '?';
  const mins = Math.max(0, Math.round((Date.now() - t) / 60000));
  if (mins < 60) return `${mins}m`;
  const h = Math.round(mins / 60);
  if (h < 48) return `${h}h`;
  return `${Math.round(h / 24)}d`;
}

/**
 * 这个 PR 是否「等我审」。
 *
 * 三条硬条件（缺一不可）：
 *   ① 作者与我同组
 *   ② 作者不是我
 *   ③ 我还没有对**当前 head** 发过 approve
 *
 * 第 ③ 条用 head 比对而不是「发过就算」：批准之后作者又推了新提交，
 * 那条批准就失效了（gate 规则 5），我应该重新审 —— 所以它必须重新出现在待审列表里。
 */
function isPendingFor(pr, roles, me) {
  const author = pr.authorBotId ? roles.byBotId[pr.authorBotId] : null;
  if (!author) return { show: false, reason: '作者身份未知' };
  if (author.bot_id === me.bot_id) return { show: false, reason: '自己提的' };
  if (author.group !== me.group) return { show: false, reason: `别的组（${author.group}）` };

  const myFreshApprove = (pr.comments ?? []).some(
    (c) =>
      c.approverBotId === me.bot_id &&
      c.verdict === 'approve' &&
      c.reviewedCommit === pr.headRefOid,
  );
  if (myFreshApprove) return { show: false, reason: '已批准当前版本' };

  return { show: true, author };
}

/**
 * 打印「等我审的 PR」。
 * @param {object} cfg
 * @param {object} roles
 * @param {Array} prs - listOpenPRs() 的结果
 * @param {object} me - resolveActor().role
 */
export function printPending(cfg, roles, prs, me) {
  const mine = [];
  const hidden = { otherGroup: 0, self: 0, approved: 0, unknown: 0 };

  for (const pr of prs) {
    const r = isPendingFor(pr, roles, me);
    if (r.show) {
      mine.push({ pr, author: r.author });
    } else if (r.reason === '自己提的') hidden.self++;
    else if (r.reason === '作者身份未知') hidden.unknown++;
    else if (r.reason === '已批准当前版本') hidden.approved++;
    else hidden.otherGroup++;
  }

  const lines = [''];
  lines.push(`${me.name} · ${me.group}组`);
  lines.push('');
  lines.push(`等你评审（${mine.length}）`);
  lines.push('');

  if (mine.length === 0) {
    lines.push('  没有。');
  } else {
    for (const { pr, author } of mine) {
      const age = humanAge(pr.createdAt);
      const stale = (pr.comments ?? []).some(
        (c) => c.verdict !== null && c.reviewedCommit && c.reviewedCommit !== pr.headRefOid,
      );
      lines.push(
        `  #${String(pr.number).padEnd(4)} ${author.name.padEnd(14)} ${age} 前  ` +
          `${(pr.filesCount != null ? pr.filesCount + ' 文件  ' : '')}${pr.title.slice(0, 34)}` +
          (stale ? '  ⚠ 你审过旧版本，head 已变' : ''),
      );
    }
  }

  lines.push('');
  const parts = [];
  if (hidden.otherGroup) parts.push(`别的组 ${hidden.otherGroup} 个`);
  if (hidden.self) parts.push(`你自己提的 ${hidden.self} 个`);
  if (hidden.approved) parts.push(`你已批准当前版本的 ${hidden.approved} 个`);
  if (hidden.unknown) parts.push(`作者身份未知 ${hidden.unknown} 个`);
  if (parts.length) {
    lines.push(`不显示：${parts.join('、')}。`);
  } else if (mine.length === 0 && prs.length > 0) {
    lines.push('开放 PR 里没有等你审的（别的组、或你自己提的）。');
  }
  lines.push('');
  lines.push('审之前先看改动：wf show --pr <号>');
  lines.push('');
  console.log(lines.join('\n'));
}

/**
 * 打印一个 PR 的全貌：身份、head、改动清单、评论时间线、过期警告。
 */
export async function printShow(cfg, roles, prNumber) {
  const pr = await getPR(cfg, prNumber);
  if (!pr) {
    throw new Error(`✗ 找不到 PR #${prNumber}\n  怎么办：wf board 看现在有哪些开放 PR`);
  }

  const author = pr.authorBotId ? roles.byBotId[pr.authorBotId] : null;
  const lines = [''];
  lines.push(`PR #${pr.number}  ${pr.title}`);
  lines.push('');
  lines.push(
    `  作者    ${author ? `${author.name}（${author.group}组）` : '身份未知（PR 正文没写或写错）'}`,
  );
  lines.push(`  head    ${pr.headRefOid.slice(0, 8)}   base ${pr.baseRefName}   ${pr.mergeable}`);

  if (pr.files?.length) {
    const adds = pr.files.reduce((s, f) => s + (f.additions ?? 0), 0);
    const dels = pr.files.reduce((s, f) => s + (f.deletions ?? 0), 0);
    lines.push(`  改动    ${pr.files.length} 个文件（+${adds} −${dels}）`);
    for (const f of pr.files.slice(0, 12)) {
      lines.push(`    ${f.path}`);
    }
    if (pr.files.length > 12) lines.push(`    … 还有 ${pr.files.length - 12} 个`);
  }

  lines.push('');
  lines.push(`  评论（${(pr.comments ?? []).length}）`);
  if (!(pr.comments ?? []).length) {
    lines.push('    还没有任何评论。');
  } else {
    for (const c of pr.comments ?? []) {
      // 三级降级，最后一级是「普通评论」而不是「（无身份）」：
      //
      //   ① 能解析出身份头 → 显示角色名（最可读）
      //   ② 解析不出但有批准块 → 显示 bot_id（至少能看出是谁的机器人在说话）
      //   ③ 两者都没有 → 「普通评论（非评审）」
      //
      // 为什么第三级不能写「（无身份）」：
      //   作者常用 `gh pr comment` 发进度说明（「改完了，请看」这类），
      //   那种评论本来就不带身份头和批准块。旧文案把它显示成「（无身份）」，
      //   读者会以为是一个匿名第三方插话 —— 而实际就是 PR 作者本人在更新。
      //   把「非评审」写出来，读者一眼就知道这条不参与批准判定，不用去猜是谁。
      //
      //   注意这里只是**显示层**的措辞：判定逻辑完全不看这个字段
      //   （批准与否由 gate.mjs 按标记 + 身份头严格判），所以改文案不影响安全。
      const first = (c.body ?? '').split('\n')[0] ?? '';
      const m = first.match(/\*\*职业 ID\*\*：(.+?)\s*@/);
      const hasReviewBlock = Boolean(c.verdict) || Boolean(c.isLeadApproval);
      const who = m
        ? m[1].trim()
        : (c.approverBotId ?? '普通评论（非评审）');
      const v = c.isLeadApproval
        ? 'lead-approve'
        : c.verdict ?? (hasReviewBlock ? '回复' : '');
      const sha = c.reviewedCommit ? `（审 ${c.reviewedCommit.slice(0, 8)}）` : '';
      const tail = [v, sha].filter(Boolean).join(' ');
      lines.push(`    ${humanAge(c.createdAt).padStart(4)} 前  ${String(who).padEnd(18)} ${tail}`);
    }
  }

  // 过期警告：最新一条评审看的不是当前 head
  const verdicts = (pr.comments ?? []).filter((c) => c.verdict !== null);
  const last = verdicts[verdicts.length - 1];
  if (last && last.reviewedCommit && last.reviewedCommit !== pr.headRefOid) {
    lines.push('');
    lines.push(
      `  ⚠ 最新评审看的是 ${last.reviewedCommit.slice(0, 8)}，当前 head 是 ${pr.headRefOid.slice(0, 8)}`,
    );
    lines.push('    那条结论已经过期。要重新审：wf review / wf approve 会自动填当前 head。');
  }
  const lead = (pr.comments ?? []).filter((c) => c.isLeadApproval).pop();
  if (lead && lead.reviewedCommit && lead.reviewedCommit !== pr.headRefOid) {
    lines.push('');
    lines.push('  ⚠ 主 Agent 的批准也已过期（head 变了）。');
  }

  lines.push('');
  console.log(lines.join('\n'));
}
