// wf/doctor.mjs 的逻辑放在 wf.mjs 里，这里是它的体检项实现
//
// 体检的目的：换项目后第一件事跑它，比等某个命令半路报错早发现问题。

import { existsSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { join } from 'node:path';

function sh(cmd, args, cwd) {
  try {
    return execFileSync(cmd, args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
  } catch (e) {
    return null;
  }
}

/**
 * 跑全部体检项，返回 { checks: [...], ok: bool }
 * 每项：{ name, ok, detail, hint }
 */
export function runDoctor(cfg, roles) {
  const checks = [];
  const root = cfg.projectRoot;

  // ① 配置
  checks.push({
    name: '配置文件',
    ok: true,
    detail: cfg.configPath,
  });

  // ② 项目目录
  checks.push({
    name: '项目目录',
    ok: existsSync(root),
    detail: root,
  });

  // ③ 是不是 git 仓库
  const isGit = existsSync(join(root, '.git'));
  checks.push({
    name: 'git 仓库',
    ok: isGit,
    detail: isGit ? root : '找不到 .git',
    hint: isGit ? null : 'wf 只能在 git 仓库里工作',
  });

  // ④ 仓库名（auto 或显式）
  let repo = cfg.repo?.auto === false ? cfg.repo.name : null;
  if (!repo && isGit) {
    repo = sh('gh', ['repo', 'view', '--json', 'nameWithOwner', '-q', '.nameWithOwner'], root);
  }
  checks.push({
    name: 'GitHub 仓库',
    ok: !!repo,
    detail: repo ?? '探测失败',
    hint: repo ? null : '检查 gh 是否登录：gh auth status',
  });

  // ⑤ 主干分支
  //
  // 顺序很重要：本地 origin/HEAD 可能是**过期引用**（远端默认分支改了、
  // 或旧分支被删了，但本地没更新）。实测过：origin/HEAD 指向 origin/main，
  // 而 origin/main 根本不存在。所以要先用 GitHub 的真实默认分支，
  // 并且**验证它在本地的 origin/* 里存在**，不能只信 symbolic-ref。
  let base = cfg.base?.auto === false ? cfg.base.name : null;

  if (!base && isGit) {
    // ① 问 GitHub（最权威）
    const ghDefault = sh('gh', ['repo', 'view', '--json', 'defaultBranchRef', '-q', '.defaultBranchRef.name'], root);
    if (ghDefault) base = ghDefault;

    // ② 验证它在本地存在，不存在就作废
    if (base && !sh('git', ['rev-parse', '--verify', `origin/${base}`], root)) {
      base = null;
    }

    // ③ 退回本地 symbolic-ref（同样要验证）
    if (!base) {
      const remoteHead = sh('git', ['symbolic-ref', '--short', 'refs/remotes/origin/HEAD'], root);
      if (remoteHead) {
        const candidate = remoteHead.replace(/^origin\//, '');
        if (sh('git', ['rev-parse', '--verify', `origin/${candidate}`], root)) {
          base = candidate;
        }
      }
    }

    // ④ 最后试配置里的 fallback
    if (!base) {
      const candidate = cfg.baseBranchFallback ?? 'main';
      if (sh('git', ['rev-parse', '--verify', `origin/${candidate}`], root)) {
        base = candidate;
      }
    }
  }
  checks.push({
    name: '主干分支',
    ok: !!base,
    detail: base ?? '探测失败',
    hint: base ? null : '在配置里写 "base": { "auto": false, "name": "你的主干名" }',
  });

  // ⑥ 角色表
  const rolesOk = !!roles && Object.keys(roles.roles ?? {}).length > 0;
  checks.push({
    name: '角色表',
    ok: rolesOk,
    detail: rolesOk
      ? `${Object.keys(roles.roles).length} 个角色 / ${roles.groups.length} 个组`
      : `读不到 ${cfg.rolesPath}`,
  });

  // ⑦ 主 Agent 信息
  const leadOk = !!roles?.lead?.session;
  checks.push({
    name: '主 Agent',
    ok: leadOk,
    detail: leadOk ? `${roles.lead.name} @ ${roles.lead.session}` : '角色表缺 _主Agent 字段',
    hint: leadOk ? null : '角色表里加上 "_主Agent": {"name":"lead","session":"session-..."}',
  });

  // ⑧ 门禁命令
  const verifyPath = join(root, cfg.verifyCmd);
  const verifyOk = existsSync(verifyPath);
  checks.push({
    name: '门禁命令',
    ok: verifyOk,
    detail: verifyOk ? verifyPath : `找不到 ${verifyPath}`,
    hint: verifyOk ? null : '改配置里的 gates.verify',
  });

  // ⑨ gh 登录
  const ghUser = sh('gh', ['api', 'user', '-q', '.login'], root);
  checks.push({
    name: 'gh 登录',
    ok: !!ghUser,
    detail: ghUser ?? '未登录',
    hint: ghUser ? null : '跑 gh auth login',
  });

  // ⑩ 工作区是否干净（警告，不影响通过）
  //
  // 为什么不判失败：工作区有未提交改动是开发中的常态，
  // 拿它当错误会让 doctor 天天红，红久了就没人看了。
  const dirty = isGit ? sh('git', ['status', '--porcelain'], root) : null;
  const clean = dirty === '';
  checks.push({
    name: '工作区',
    ok: true,
    warning: !clean,
    detail: !isGit ? '—' : clean ? '干净' : `${dirty.split('\n').filter(Boolean).length} 处未提交改动`,
    hint: clean ? null : '警告：wf start 会基于当前状态建分支，建议先提交或 stash',
  });

  return { checks, ok: checks.every((c) => c.ok) };
}

/** 把体检结果打印成人能读的表格 */
export function printDoctor(result) {
  const lines = [''];
  let warnings = 0;
  for (const c of result.checks) {
    const mark = c.ok ? (c.warning ? '⚠' : '✓') : '✗';
    if (c.warning) warnings++;
    lines.push(`  ${mark} ${c.name.padEnd(10, '　')} ${c.detail}`);
    if (c.hint && (!c.ok || c.warning)) {
      lines.push(`      ${c.hint}`);
    }
  }
  lines.push('');
  if (result.ok) {
    lines.push(`  全部正常。${warnings ? `（${warnings} 项警告，不阻塞）` : ''}`);
  } else {
    const failed = result.checks.filter((c) => !c.ok);
    lines.push(`  ${failed.length} 项不合格。按上面的提示逐条修。`);
  }
  lines.push('');
  console.log(lines.join('\n'));
}
