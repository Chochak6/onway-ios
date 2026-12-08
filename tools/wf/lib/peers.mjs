// wf/lib/peers.mjs —— 人员名单
//
// 两种视角，取决于谁在问：
//   · 子 Agent（在工作区里）→ 只看同组其他人（排除自己）
//   · 主 Agent（不在工作区）→ 全部 24 人，按组列出
//
// 为什么主 Agent 要全部：它的职责是照名单派活。只给它同组的人，
// 它就没法给别的组派任务。

import { findRole, peersOf } from './project.mjs';

/**
 * 子 Agent 视角：同组、非自己。
 * @returns {{mode:'group', me:object, peers:Array}}
 */
export function peersForMember(roles, roleName) {
  const me = findRole(roles, roleName);
  const peers = peersOf(roles, roleName);
  return { mode: 'group', me, peers };
}

/**
 * 主 Agent 视角：全部人员，按组分组。
 * @returns {{mode:'all', groups:Array<{name:string, members:Array}>}}
 */
export function peersForLead(roles) {
  const groups = roles.groups.map((g) => ({
    name: g,
    members: Object.entries(roles.roles)
      .filter(([, v]) => v.group === g)
      .map(([name, v]) => ({ name, botId: v.bot_id, group: v.group })),
  }));
  return { mode: 'all', groups };
}

/** 打印 — 子 Agent 版 */
export function printGroupPeers(result) {
  const { me, peers } = result;
  const lines = [
    '',
    `${me.name} · ${me.group}组 · ${me.bot_id}`,
    '',
    `同组其他人（${peers.length}）：`,
    ...peers.map((p) => `  · ${p.name}  @ ${p.bot_id}`),
    '',
    '你能审他们的 PR，他们也能审你的。你不能审自己。',
    '',
    '要看全部人员，加 --all（主 Agent 视角）',
  ];
  console.log(lines.join('\n'));
}

/** 打印 — 主 Agent 版 */
export function printAllPeers(result, roles) {
  const total = Object.values(roles.roles).length;
  const lines = [
    '',
    `全部人员（${total} 人 / ${result.groups.length} 组）`,
    '',
  ];
  for (const g of result.groups) {
    lines.push(`【${g.name}】${g.members.length} 人`);
    for (const m of g.members) {
      lines.push(`  · ${m.name}  @ ${m.botId}`);
    }
    lines.push('');
  }
  lines.push('派评审时：从 PR 作者的同组里挑，且不能是作者本人。');
  lines.push('');
  console.log(lines.join('\n'));
}
