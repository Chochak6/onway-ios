// wf/lib/identity.mjs —— 身份从任务卡自动注入
//
// 核心约束：Agent 不传 --as、不记 bot_id。身份只有一个来源——它领的那张任务卡。
//
// 工作区 → 任务卡 → 角色 → bot_id，这条链断在哪一环都要明确报错，
// 不许猜。读错身份比报错严重得多（会拿别人的名义去评审）。

import { readFileSync, existsSync, writeFileSync, mkdirSync } from 'node:fs';
import { join, resolve, dirname } from 'node:path';
import { findRole } from './project.mjs';

/** 工作区里记录的身份文件名 */
export const IDENTITY_FILE = '.wf-identity.json';

/**
 * 从当前目录向上找工作区标记（.wf-identity.json），返回其绝对路径或 null。
 */
export function findIdentityFile(startDir) {
  let d = resolve(startDir);
  while (true) {
    const candidate = join(d, IDENTITY_FILE);
    if (existsSync(candidate)) return candidate;
    if (d === resolve(d, '..')) return null;
    d = resolve(d, '..');
  }
}

/** 读工作区身份 */
export function readIdentity(startDir) {
  const f = findIdentityFile(startDir);
  if (!f) return null;
  try {
    const doc = JSON.parse(readFileSync(f, 'utf8'));
    // 记住身份文件所在目录：submit/review 要靠它定位工作区。
    // 缺了它 submitPR 会退回主仓库目录，把别人的未提交改动扫进边界检查。
    doc.dir = dirname(f);
    return doc;
  } catch (e) {
    throw new Error(`✗ 身份文件损坏：${f}\n  ${e.message}\n  怎么办：删掉它，重新 wf start`);
  }
}

/** 写工作区身份（wf start 调用） */
export function writeIdentity(workspaceDir, doc) {
  const path = join(workspaceDir, IDENTITY_FILE);
  writeFileSync(path, JSON.stringify(doc, null, 2) + '\n', 'utf8');
  return path;
}

/**
 * 解析出"这次是谁在操作"。
 *
 * 优先级：
 *   ① 显式 --as（调试/主 Agent 用）
 *   ② 工作区里的身份文件
 *   ③ 都没有 → 报错，并说清怎么解决
 */
export function resolveActor(roles, cwd, explicitAs) {
  if (explicitAs) {
    const role = findRole(roles, explicitAs);
    return { role, source: 'flag' };
  }

  const id = readIdentity(cwd);
  if (id) {
    const role = findRole(roles, id.roleName);
    return { role, source: 'workspace', workspace: id };
  }

  throw new Error(
    '✗ 不知道你是谁。\n\n' +
    '这个目录里没有工作区身份（' + IDENTITY_FILE + '），也没有传 --as。\n\n' +
    '怎么办（三选一）：\n' +
    '  1. 如果你要开始干活：wf start --task <卡号>\n' +
    '  2. 如果你已经有工作区但不在里面：cd 到那个工作区\n' +
    '  3. 如果是要手动指定身份：加 --as "<角色名>"\n\n' +
    '为什么不猜：读错身份会拿别人的名义去评审，比报错严重得多。'
  );
}

/**
 * 从任务卡读 assignee，解析成角色。
 * @returns {{role: object, card: object}}
 */
export function actorFromCard(roles, card) {
  const who = card.assignee?.who;
  if (!who) {
    throw new Error(
      `✗ 任务卡 ${card.id} 没有 assignee。\n\n` +
      `怎么办：node .team/t.mjs task assign ${card.id} --to "<角色名>@<bot_id>"\n` +
      `为什么必须：wf 靠这张卡判断"谁在做这件事"，没有它就无法注入身份。`
    );
  }
  // assignee.who 的格式是 "角色名@bot_id"
  const roleName = who.split('@')[0].trim();
  const role = findRole(roles, roleName);
  return { role, card };
}
