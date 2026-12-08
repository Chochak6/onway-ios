// wf/lib/project.mjs —— 配置加载与项目定位
//
// 唯一的职责：从 wf.config.json 找到"要操作哪个项目"，然后把所有相对路径解析成绝对路径。
//
// 设计要点：
//   · 配置永远在 wf.mjs 旁边，不从 cwd 向上找（工具可能被放在任意位置）
//   · project 字段可以是相对路径（相对 wf.config.json 所在目录）或绝对路径
//   · 所有其他路径都相对 project 解析，写配置的人不需要关心 wf 在哪

import { readFileSync, existsSync, realpathSync } from 'node:fs';
import { dirname, resolve, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';

const __dirname = dirname(fileURLToPath(import.meta.url));

/** wf 工具的根目录（wf.mjs 所在目录） */
export const WF_ROOT = resolve(__dirname, '..');

/** 缺配置时的统一报错文案 */
function missingConfigError(configPath) {
  return [
    `✗ 找不到配置文件：${configPath}`,
    '',
    '怎么办：',
    '  1. 复制模板：cp templates/wf.config.example.json wf.config.json',
    '  2. 改 project 字段指向你的项目根',
    '  3. 跑 wf doctor 检查',
    '',
    '为什么必须有配置：',
    '  没有它，wf 不知道该操作哪个仓库、角色表在哪、门禁命令是什么。',
  ].join('\n');
}

/**
 * 加载配置并解析成绝对路径。
 * @param {string} [configName] 可选指定配置文件（不含 .json），用于多项目切换
 */
export function loadConfig(configName) {
  const fileName = configName ? `${configName}.json` : 'wf.config.json';
  const configPath = join(WF_ROOT, fileName);

  if (!existsSync(configPath)) {
    throw new Error(missingConfigError(configPath));
  }

  let raw;
  try {
    raw = JSON.parse(readFileSync(configPath, 'utf8'));
  } catch (e) {
    throw new Error(`✗ 配置文件不是合法 JSON：${configPath}\n  ${e.message}`);
  }

  // ── project 根（相对配置文件所在目录）──
  const projectPath = resolve(WF_ROOT, raw.project ?? '.');
  if (!existsSync(projectPath)) {
    throw new Error(
      `✗ project 指向的目录不存在：${projectPath}\n` +
      `  配置里写的是：${raw.project}\n` +
      `  怎么办：改成正确的路径（相对 ${WF_ROOT} 或绝对路径）`
    );
  }

  // ── 必填项检查 ──
  const problems = [];
  if (!raw.rolesFile) problems.push('缺 rolesFile（角色表路径）');
  if (!raw.gates?.verify) problems.push('缺 gates.verify（门禁命令）');
  if (!Array.isArray(raw.types) || raw.types.length === 0) problems.push('缺 types（PR 类型白名单）');
  if (!raw.branch?.pattern) problems.push('缺 branch.pattern（分支命名规则）');
  if (problems.length) {
    throw new Error(
      `✗ 配置不完整：${configPath}\n` +
      problems.map((p) => `  · ${p}`).join('\n') +
      `\n\n照 templates/wf.config.example.json 补齐。`
    );
  }

  // ── 解析所有相对路径 ──
  const cfg = {
    ...raw,
    configPath,
    wfRoot: WF_ROOT,
    projectRoot: projectPath,
    rolesPath: resolve(projectPath, raw.rolesFile),
    verifyCmd: raw.gates.verify,
    approvalCmd: raw.gates.approval ?? null,
  };

  return cfg;
}

/**
 * 读角色表。这是 wf 判断"谁属于哪个组"的唯一数据源。
 * 失败时不猜，直接抛错——读错角色表比报错严重得多（会拿别人的权限做判断）。
 */

/**
 * 解析主干分支名。这是全工具唯一的探测入口，doctor 和 worktree 都调它。
 *
 * 为什么要收口：探测逻辑写两处就会漂移。实测过一次——
 * doctor 探到 onway-ios，worktree 却报「找不到 origin/main」，
 * 因为后者用了配置里的默认值 main，没走探测。
 *
 * 探测顺序（每一层都要验证分支在本地的 origin/* 里真的存在）：
 *   ① 配置里显式写了 base.name 且非 auto
 *   ② 问 GitHub（最权威）
 *   ③ 本地 origin/HEAD（可能是过期引用——实测过指向已删除的 main）
 *   ④ 配置里的 baseBranchFallback
 *
 * @returns {{ name: string|null, source: string }}
 */
export function resolveBase(cfg) {
  const root = cfg.projectRoot;
  const git = (args) => {
    try {
      return execFileSync('git', args, { cwd: root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
    } catch {
      return null;
    }
  };
  const exists = (b) => !!git(['rev-parse', '--verify', `origin/${b}`]);

  // ① 配置显式指定
  if (cfg.base && cfg.base.auto === false && cfg.base.name) {
    return { name: cfg.base.name, source: 'config' };
  }

  // ② 问 GitHub
  try {
    const ghDefault = execFileSync(
      'gh', ['repo', 'view', '--json', 'defaultBranchRef', '-q', '.defaultBranchRef.name'],
      { cwd: root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] },
    ).trim();
    if (ghDefault && exists(ghDefault)) return { name: ghDefault, source: 'github' };
  } catch { /* gh 不可用，继续 */ }

  // ③ 本地 origin/HEAD（要验证，可能是过期引用）
  const remoteHead = git(['symbolic-ref', '--short', 'refs/remotes/origin/HEAD']);
  if (remoteHead) {
    const candidate = remoteHead.replace(/^origin\//, '');
    if (exists(candidate)) return { name: candidate, source: 'origin-head' };
  }

  // ④ fallback
  const fb = cfg.baseBranchFallback ?? 'main';
  if (exists(fb)) return { name: fb, source: 'fallback' };

  return { name: null, source: 'none' };
}

export function loadRoles(cfg) {
  if (!existsSync(cfg.rolesPath)) {
    throw new Error(
      `✗ 找不到角色表：${cfg.rolesPath}\n` +
      `  配置里写的是：${cfg.rolesFile}\n` +
      `  为什么必须：wf 用它判断"谁和谁同组"，没有它就做不了评审校验。`
    );
  }
  const doc = JSON.parse(readFileSync(cfg.rolesPath, 'utf8'));

  if (!doc.roles || typeof doc.roles !== 'object') {
    throw new Error(`✗ 角色表格式不对：${cfg.rolesPath}\n  期望有 roles 字段（对象），实际：${Object.keys(doc).join(', ')}`);
  }

  const byBotId = {};
  for (const [name, info] of Object.entries(doc.roles)) {
    if (!info.bot_id) {
      throw new Error(`✗ 角色「${name}」缺 bot_id：${cfg.rolesPath}`);
    }
    if (!info.group) {
      throw new Error(`✗ 角色「${name}」缺 group：${cfg.rolesPath}`);
    }
    byBotId[info.bot_id] = { name, ...info };
  }

  return {
    raw: doc,
    groups: doc.groups ?? [],
    roles: doc.roles,
    byBotId,
    lead: doc._主Agent ?? null,
  };
}

/** 按角色名查（名字必须完全一致，不猜） */
export function findRole(roles, name) {
  const found = roles.roles[name];
  if (!found) {
    const all = Object.keys(roles.roles);
    throw new Error(
      `✗ 未知角色：${name}\n\n` +
      `必须与角色表里的名字完全一致（差一个空格也会被拒）。\n` +
      `合法的 ${all.length} 个：\n` +
      all.map((r) => `  · ${r}  （${roles.roles[r].group}组）`).join('\n')
    );
  }
  return { name, ...found };
}

/** 同组其他人（排除自己） */
export function peersOf(roles, name) {
  const me = findRole(roles, name);
  return Object.entries(roles.roles)
    .filter(([n, v]) => v.group === me.group && n !== name)
    .map(([n, v]) => ({ name: n, ...v }));
}
