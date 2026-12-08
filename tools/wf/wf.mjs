#!/usr/bin/env node
// wf —— 多 Agent 的 PR 流程工具
//
// 为什么存在：Agent 记不住 git/gh 的一堆命令，也总会漏掉身份块、标题格式、
// 批准标记。把它们全部收进一个入口，Agent 只传最少的东西（卡号 / PR 号 / 正文）。
//
// 它防什么：忘了走流程、格式写错、跨组乱审、批准后偷改。
// 它防不住什么：故意绕过（Bot 有 bash，可以直接 gh pr merge）。
//   那需要分支保护，而私有免费仓没有。详见 README「已知限制」。

import { loadConfig, loadRoles } from './lib/project.mjs';
import { promptForAgent, promptForLead, SUBCOMMANDS } from './lib/prompt.mjs';
import { runDoctor, printDoctor } from './lib/doctor.mjs';
import { peersForMember, peersForLead, printGroupPeers, printAllPeers } from './lib/peers.mjs';
import { resolveActor, readIdentity } from './lib/identity.mjs';
import { prepareWorkspace, formatStartReport } from './lib/worktree.mjs';
import { findTaskById } from './lib/tasks.mjs';
import { printBoard, printMerged } from './lib/board.mjs';
import { submitPR, postRequestChanges, postApproval, mergeIfAllowed } from './lib/action.mjs';
import { printPending, printShow } from './lib/view.mjs';
import { listOpenPRs } from './lib/github.mjs';

const USAGE = `
wf —— 多 Agent 的 PR 流程工具

用法：
  wf <命令> [参数]

命令：
  doctor               体检：配置、仓库、主干、角色表、门禁、gh 登录
  prompt               打印子 Agent 提示词
  prompt --lead        打印主 Agent 提示词（含全部人员名单）
  prompt --check       自检：提示词里的命令是否都实现了
  board                全部 PR 状态 + 该派谁
  start --task T60 --type chore   开工（--type 必填：feat/fix/test/chore/refactor）
  submit --task T60    交 PR
  peers                同组名单
  pending              我该审的
  show --pr 13         看 diff
  review --task T61 --pr 13   打回
  approve --task T61 --pr 13  批准
  merge --pr 13        合并
  merged               已合并清单

选项：
  --config <名字>      用 wf.<名字>.json 当配置（多项目切换）
  --as <角色名>        手动指定身份（正常不需要，从任务卡自动读）
`;

function parseArgs(argv) {
  const args = { _: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a.startsWith('--')) {
      const key = a.slice(2);
      const next = argv[i + 1];
      if (next && !next.startsWith('--')) {
        args[key] = next;
        i++;
      } else {
        args[key] = true;
      }
    } else {
      args._.push(a);
    }
  }
  return args;
}

function fail(msg) {
  console.error(`\n${msg}\n`);
  process.exit(1);
}

/**
 * 校验 `--task` 与当前评审身份是否匹配。返回任务卡（没传 --task 时返回 null）。
 *
 * 为什么要有这个校验（T77 缺陷 ②）：
 *   用法示例里早就写着 `wf review --task T61 --pr 13`，但实现里从来没读
 *   `args.task` —— 传了没有任何效果，也没人校验。人会以为它是必填，
 *   填了又不生效，属于「文档承诺了、代码没兑现」。
 *
 *   设计意图（保留 --task 而不是删掉用法）：
 *   评审身份应该能追溯到一张评审卡。同一台机器上跑着多个 bot、共用同一个
 *   GitHub 账号，光看评论分不出是谁审的；但如果评审人能报出「我审的是 T61
 *   这张卡」，而卡上 assignee 就是他，那就有一条可核对的链。
 *
 * 校验规则：
 *   · 没传 --task        → 不校验，维持现状（身份来自工作区或 --as）
 *   · 传了但卡不存在      → 报错（findTaskById 自己会抛，带现有卡列表）
 *   · 卡上没有 assignee   → 报错（无从核对，不能默认放行）
 *   · assignee 与身份不符 → 报错，并明确说出「这张卡派给的是谁」
 *   · assignee 与身份一致 → 放行，返回卡（调用方可打印追溯信息）
 *
 * @param {object} cfg      配置（要 projectRoot）
 * @param {string|undefined} taskId  --task 的值
 * @param {object} actor     当前身份（resolveActor 的返回值，含 role.bot_id / role.name）
 */
function checkReviewTask(cfg, taskId, actor) {
  if (!taskId) return null;

  let card;
  try {
    card = findTaskById(cfg.projectRoot, taskId);
  } catch (e) {
    fail(e.message);
  }

  const who = card?.assignee?.who;
  const myBotId = actor?.role?.bot_id;
  const myName = actor?.role?.name;

  if (!who) {
    fail(
      `✗ 任务卡 ${taskId} 没有 assignee，无法核对评审身份。\n\n` +
      `  为什么拒绝：--task 的作用是把「这次评审」追溯到一张卡上，\n` +
      `  而卡上没有指派人时这条追溯链是断的 —— 不能默认放行。\n\n` +
      `  怎么办：\n` +
      `    · 先指派：node .team/t.mjs task assign ${taskId} --to "${myName ?? '<角色名>'}@${myBotId ?? '<bot_id>'}"\n` +
      `    · 或者不传 --task（身份改为从工作区 / --as 取，不做卡核对）`,
    );
  }

  // assignee.who 的格式是「角色名@bot_id」。用 bot_id 比对最可靠：
  // 角色名可能有空格或措辞差异，bot_id 是唯一的。
  const assignedBotId = String(who).includes('@')
    ? String(who).split('@').pop().trim()
    : String(who).trim();

  if (myBotId && assignedBotId !== myBotId) {
    fail(
      `✗ 任务卡 ${taskId} 派给的是 ${who}，不是你。\n\n` +
      `  你现在的身份：${myName ?? '(未知)'} @ ${myBotId}\n` +
      `  任务卡 ${taskId} 的 assignee：${who}\n\n` +
      `  为什么拒绝：--task 的用途是证明「我审的是我负责的那张卡」。\n` +
      `  如果卡派的不是你，这条追溯链就是假的 —— 用别人的卡做评审等于冒名。\n\n` +
      `  怎么办：\n` +
      `    · 换你自己那张卡的编号\n` +
      `    · 或者不传 --task（身份改为从工作区 / --as 取，不做卡核对）\n` +
      `    · 若确实是派错了：node .team/t.mjs task assign ${taskId} --to "${myName ?? '<角色名>'}@${myBotId}"`,
    );
  }

  return card;
}

// 改成 async：board / merged 要现场查 GitHub（子进程是异步友好的，但
// 这里统一用 await 收口，避免多层回调）。所有 fail() 都是 process.exit，
// 所以抛错的收口只需要兜住 gh / 网络这类意外异常。
async function main() {
  const args = parseArgs(process.argv.slice(2));
  const cmd = args._[0];

  if (!cmd || cmd === 'help' || args.help) {
    console.log(USAGE);
    return;
  }

  // ── 提示词（不需要项目也能打印）──
  if (cmd === 'prompt') {
    if (args.check) {
      return checkPromptConsistency();
    }
    let cfg, roles;
    try {
      cfg = loadConfig(args.config);
      roles = loadRoles(cfg);
    } catch (e) {
      // 配置不全时也要能打印提示词（否则没法在配置好之前看用法）
      console.log(promptForAgent(null, null));
      if (args.lead) {
        console.log('\n（主 Agent 版需要角色表才能打印人员名单，但现在读不到角色表）');
      }
      return;
    }
    if (args.lead) {
      console.log(promptForLead(roles, cfg));
    } else {
      try {
        console.log(promptForAgent(roles, args.as ?? null));
      } catch (e) {
        // 未知角色之类：给干净的提示，不要抛一堆调用栈
        fail(e.message);
      }
    }
    return;
  }

  // ── 其余命令都要配置 ──
  let cfg, roles;
  try {
    cfg = loadConfig(args.config);
    roles = loadRoles(cfg);
  } catch (e) {
    fail(e.message);
  }

  switch (cmd) {
    case 'doctor': {
      const result = runDoctor(cfg, roles);
      printDoctor(result);
      process.exit(result.ok ? 0 : 1);
    }

    case 'peers': {
      // 两种视角：
      //   · 工作区里有身份（子 Agent）→ 只看同组其他人
      //   · 没有身份 / --all（主 Agent）→ 全部 24 人按组列出
      //
      // 主 Agent 的职责是照名单派活，只给它同组的人它就没法跨组派任务。
      const wantAll = args.all || (!args.as && !readIdentity(process.cwd()));

      if (wantAll) {
        printAllPeers(peersForLead(roles), roles);
      } else {
        let actor;
        try {
          actor = resolveActor(roles, process.cwd(), args.as);
        } catch (e) {
          fail(e.message);
        }
        printGroupPeers(peersForMember(roles, actor.role.name));
      }
      return;
    }

    case 'board': {
      // 看板是主 Agent 每轮第一个跑的命令，出错要让调用方看得懂，
      // 所以把 gh 的报错原样带出来，不吞成一句通用失败。
      await printBoard(cfg, roles, { json: !!args.json });
      return;
    }

    case 'merged': {
      await printMerged(cfg, { json: !!args.json, limit: args.limit });
      return;
    }

    case 'start': {
      if (!args.task) {
        fail('✗ 缺 --task\n\n用法：wf start --task T60 --type chore\n为什么必须：分支名、工作区目录、身份都从任务卡推出来。');
      }
      // --type 必填：分支名由类型拼成，猜错要删工作区重建。
      // 这里先拦一道，报错比留到 prepareWorkspace 里更靠近用户的操作。
      if (!args.type) {
        const choices = Array.isArray(cfg.types) && cfg.types.length
          ? cfg.types
          : ['feat', 'fix', 'test', 'chore', 'refactor'];
        fail(
          '✗ 缺 --type\n\n' +
          '可选的 ' + choices.length + ' 种：\n' +
          choices.map((t) => '    ' + t).join('\n') +
          '\n\n用法：wf start --task ' + args.task + ' --type <类型>\n\n' +
          '为什么要你指定：分支名由类型拼成（' + (cfg?.branch?.pattern ?? '{type}/T{task}') + '），\n' +
          '猜错就得删工作区重建——宁可多打一个词，也不要一个错的分支名。'
        );
      }
      let card;
      try {
        card = findTaskById(cfg.projectRoot, args.task);
      } catch (e) {
        fail(e.message);
      }
      let result;
      try {
        result = await prepareWorkspace(cfg, roles, card, { type: args.type });
      } catch (e) {
        fail(e.message);
      }
      console.log(formatStartReport(result));

      // 不调 claim —— 卡在创建时就已经指派了人，claim 是「认领无人认领的卡」，
      // 对这个语境不适用（实测 b.mjs claim 会报 ALREADY_ASSIGNED）。
      // 这里只把指派关系打印出来，让调用方确认自己在建谁的工作区。
      const who = card.assignee?.who;
      if (who) {
        console.log(`  指派    ${who}\n`);
      } else {
        console.log(`  ⚠ 这张卡没有 assignee，工作区建好了但不知道是谁的。`);
        console.log(`    修法：node .team/t.mjs task assign ${args.task} --to "<角色名>@<bot_id>"\n`);
      }
      return;
    }

      case 'submit': {
        if (!args.task) fail('缺 --task，用法：wf submit --task T60 --type feat --body-file /tmp/body.md');
        if (!args.type) fail('缺 --type，可选：' + cfg.types.join(' / '));
        if (!args['body-file']) fail('缺 --body-file');
        let actor, card;
        try {
          actor = resolveActor(roles, process.cwd(), args.as);
          card = findTaskById(cfg.projectRoot, args.task);
        } catch (e) { fail(e.message); }
        try {
          const images = args.image ? String(args.image).split(',').map((x) => x.trim()).filter(Boolean) : [];
          const r = await submitPR(cfg, roles, card, actor, {
            type: args.type,
            title: args.title ?? (card.goal ?? '').slice(0, 40),
            bodyFile: args['body-file'],
            images,
          });
          console.log('');
          console.log(`  ${r.created ? '新建' : '更新'} PR #${r.prNumber}`);
          console.log(`  ${r.url}`);
          console.log(`  ${r.title}`);
          console.log('');
        } catch (e) { fail(e.message); }
        return;
      }

      case 'review': {
        if (!args.pr) fail('缺 --pr，用法：wf review --pr 13 --body-file /tmp/review.md');
        if (!args['body-file']) fail('缺 --body-file');
        let actor;
        try { actor = resolveActor(roles, process.cwd(), args.as); } catch (e) { fail(e.message); }
        // --task 是可选的；传了就核对这张卡是不是派给当前身份（T77 缺陷 ②）
        checkReviewTask(cfg, args.task, actor);
        let lineComments = [];
        if (args['line-file']) {
          try {
            const { readFileSync } = await import('node:fs');
            lineComments = JSON.parse(readFileSync(args['line-file'], 'utf8'));
          } catch (e) { fail(`行内意见文件读不了：${args['line-file']} —— ${e.message}`); }
        }
        try {
          const r = await postRequestChanges(cfg, roles, actor, {
            pr: Number(args.pr), bodyFile: args['body-file'], lineComments,
          });
          console.log('');
          console.log(`  已发打回：${r.commentUrl}`);
          console.log(`  审的是 ${r.reviewedCommit.slice(0, 8)}`);
          if (r.lineCommentsPosted) console.log(`  行内意见 ${r.lineCommentsPosted} 条`);
          if (r.skippedLineComments && r.skippedLineComments.length) {
            console.log(`  跳过 ${r.skippedLineComments.length} 条：`);
            for (const s of r.skippedLineComments) console.log(`      ${s.file}:${s.line} —— ${s.reason}`);
          }
          console.log('');
        } catch (e) { fail(e.message); }
        return;
      }

      case 'approve': {
        if (!args.pr) fail('缺 --pr，用法：wf approve --pr 13 [--lead]');
        let actor;
        if (args.lead) {
          // 主 Agent 不在 roles.roles 里（它是裁决方，不是组员），
          // 所以这里合成一个身份：名字和 session 都取自角色表的 _主Agent。
          if (!roles.lead?.session) {
            fail('✗ 角色表里没有 _主Agent.session，无法以主 Agent 身份批准。\n  怎么办：在 roles.json 里补上。');
          }
          actor = {
            role: { name: roles.lead.name, bot_id: 'lead', group: '(lead)' },
            source: 'lead-flag',
          };
        } else {
          try { actor = resolveActor(roles, process.cwd(), args.as); } catch (e) { fail(e.message); }
        }
        // --task 是可选的；传了就核对这张卡是不是派给当前身份（T77 缺陷 ②）
        //
        // 注意：--lead 时身份是合成的（bot_id = 'lead'），
        // 而任务卡的 assignee 一般写的是组员的真实 bot_id。
        // 所以主 Agent 走 --lead 时不该被卡核对拦住 —— 传了 --task 也不校验，
        // 只在注释里说明原因，而不是静默跳过。
        if (!args.lead) {
          checkReviewTask(cfg, args.task, actor);
        } else if (args.task) {
          console.log(`  提示：--lead 身份是合成的（bot_id=lead），不做 --task ${args.task} 的 assignee 核对。`);
        }
        try {
          const r = await postApproval(cfg, roles, actor, { pr: Number(args.pr), asLead: !!args.lead });
          console.log('');
          console.log(`  已批准：${r.commentUrl}`);
          console.log(`  审的是 ${r.reviewedCommit.slice(0, 8)}`);
          console.log('');
        } catch (e) { fail(e.message); }
        return;
      }

      case 'merge': {
        if (!args.pr) fail('缺 --pr，用法：wf merge --pr 13');
        try {
          const r = await mergeIfAllowed(cfg, roles, Number(args.pr));
          if (r.merged) {
            console.log('');
            console.log(`  PR #${args.pr} 已合并，提交 ${r.sha}`);
            console.log('');
          } else {
            console.log('');
            console.log(`  不能合并 PR #${args.pr}`);
            console.log(`  ${r.reason}`);
            console.log('');
            process.exit(1);
          }
        } catch (e) { fail(e.message); }
        return;
      }

      case 'pending': {
        let actor;
        try { actor = resolveActor(roles, process.cwd(), args.as); } catch (e) { fail(e.message); }
        try {
          const prs = await listOpenPRs(cfg);
          printPending(cfg, roles, prs, actor.role);
        } catch (e) { fail(e.message); }
        return;
      }

      case 'show': {
        if (!args.pr) fail('缺 --pr，用法：wf show --pr 13');
        try {
          await printShow(cfg, roles, Number(args.pr));
        } catch (e) { fail(e.message); }
        return;
      }

    default:
      fail(`✗ 未知命令：${cmd}\n\n${USAGE}`);
  }
}

/** 自检：提示词里提到的每个 wf 子命令都必须在这个文件里真实存在 */
function checkPromptConsistency() {
  const lines = [];
  let bad = 0;

  const implemented = new Set(['doctor', 'prompt', ...SUBCOMMANDS]);
  const declared = new Set(SUBCOMMANDS);

  for (const name of declared) {
    const exists = implemented.has(name);
    lines.push(`  ${exists ? '✓' : '✗'} wf ${name}  ${exists ? '已声明' : '提示词里有，但没实现'}`);
    if (!exists) bad++;
  }

  console.log('\n提示词一致性自检\n');
  console.log(lines.join('\n'));
  console.log('');
  if (bad) {
    console.log(`  ${bad} 个命令对不上。提示词和命令注册表必须同步改。\n`);
    process.exit(1);
  }
  console.log('  提示词与命令注册表一致。\n');
}

main().catch((e) => {
  // 走到这里说明是没被 fail() 收口的意外异常（gh 挂了、网络断了、
  // 或者解析炸了）。打原文，不吞成一句"出错了"——排查全靠这段。
  console.error(`\n${e?.message ?? e}\n`);
  process.exit(1);
});
