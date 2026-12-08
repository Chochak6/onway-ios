// wf/lib/tasks.mjs —— 读 .team 任务卡
//
// wf 只读卡，不写卡（写卡是 t.mjs 的事）。
// 唯一的数据来源是 task.json + state.json，不要再去解析 log.md 之类的自由文本。

import { readdirSync, readFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';

/** 列出所有任务卡目录 */
export function listTaskDirs(projectRoot) {
  const base = join(projectRoot, '.team', 'tasks');
  if (!existsSync(base)) {
    throw new Error(
      `✗ 找不到任务卡目录：${base}\n` +
      `  为什么必须：wf 靠任务卡拿身份、拿 PR 关联关系。\n` +
      `  怎么办：这个项目还没初始化团队工作区，先跑 node .team/t.mjs init`
    );
  }
  return readdirSync(base, { withFileTypes: true })
    .filter((e) => e.isDirectory())
    .map((e) => e.name);
}

/** 读单张卡（task.json + state.json 合起来） */
export function readTask(projectRoot, dirName) {
  const dir = join(projectRoot, '.team', 'tasks', dirName);
  const taskPath = join(dir, 'task.json');
  const statePath = join(dir, 'state.json');

  if (!existsSync(taskPath)) return null;

  let task;
  try {
    task = JSON.parse(readFileSync(taskPath, 'utf8'));
  } catch (e) {
    throw new Error(`✗ 任务卡 JSON 坏了：${taskPath}\n  ${e.message}`);
  }

  let state = null;
  if (existsSync(statePath)) {
    try {
      state = JSON.parse(readFileSync(statePath, 'utf8'));
    } catch {
      state = null; // state.json 坏了不致命，能靠事件重建
    }
  }

  return {
    id: task.id ?? dirName.split('-')[0],
    dirName,
    dir,
    ...task,
    statusKey: state?.key ?? 'unknown',
    statusLabel: state?.label ?? '未知',
  };
}

/** 读全部卡 */
export function readAllTasks(projectRoot) {
  return listTaskDirs(projectRoot)
    .map((d) => readTask(projectRoot, d))
    .filter(Boolean);
}

/** 按 ID 找卡（T60 → 目录名以 T60- 开头的那个） */
export function findTaskById(projectRoot, taskId) {
  const dirs = listTaskDirs(projectRoot);
  const hit = dirs.find((d) => d === taskId || d.startsWith(taskId + '-'));
  if (!hit) {
    throw new Error(
      `✗ 找不到任务卡 ${taskId}\n\n` +
      `现有的卡（前 10 张）：\n` +
      dirs.slice(0, 10).map((d) => `  · ${d.split('-')[0]}`).join('\n') +
      `\n\n怎么办：node .team/t.mjs board 看全部`
    );
  }
  return readTask(projectRoot, hit);
}
