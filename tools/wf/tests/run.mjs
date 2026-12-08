#!/usr/bin/env node
// wf/tests/run.mjs —— 测试运行器
//
// 读 fixtures.json，跑 gate.mjs 的 parseApprovalBlock / evaluate，逐条比对。
// 只依赖 node 内置模块，不需要任何测试框架。

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseApprovalBlock, evaluate } from '../lib/gate.mjs';
import { parseBranchForTask } from '../lib/worktree.mjs';
import { buildReviewComment } from '../lib/action.mjs';
import { loadConfig, loadRoles } from '../lib/project.mjs';

const __dirname = dirname(fileURLToPath(import.meta.url));
const fixtures = JSON.parse(readFileSync(join(__dirname, 'fixtures.json'), 'utf8'));

let pass = 0, fail = 0;
const failures = [];

// 闭环测试专用：输出前缀是「⟳」而不是「  PASS」，
// 因为两类测试的性质不同——夹具考"解析器对已知样本的判断"，
// 闭环考"生成器与解析器是否互相对得上"。分开统计才能看出是哪一类坏了。
// 计数仍然统一进 pass/fail，总数是诚实的。
let loopPass = 0, loopFail = 0;
function loopCheck(name, actual, expected) {
  const mismatches = [];
  for (const [k, v] of Object.entries(expected)) {
    if (actual[k] !== v) {
      mismatches.push(`期望 ${k}=${JSON.stringify(v)}，实际 ${JSON.stringify(actual[k])}`);
    }
  }
  if (mismatches.length === 0) {
    loopPass++; pass++;
    console.log(`  ⟳ PASS: ${name}`);
  } else {
    loopFail++; fail++;
    console.log(`  ⟳ FAIL: ${name}`);
    mismatches.forEach((m) => console.log(`          ${m}`));
  }
}

function check(name, actual, expected, note) {
  const mismatches = [];
  for (const [k, v] of Object.entries(expected)) {
    if (actual[k] !== v) {
      mismatches.push(`期望 ${k}=${JSON.stringify(v)}，实际 ${JSON.stringify(actual[k])}`);
    }
  }
  if (mismatches.length === 0) {
    pass++;
    console.log(`  PASS: ${name}`);
  } else {
    fail++;
    failures.push({ name, mismatches, note });
    console.log(`  FAIL: ${name}`);
    mismatches.forEach((m) => console.log(`        ${m}`));
  }
}

console.log('\n── parseApprovalBlock ──');
for (const c of fixtures.parseApprovalBlock) {
  let actual;
  try {
    actual = parseApprovalBlock(c.input);
  } catch (e) {
    fail++;
    console.log(`  FAIL: ${c.name}\n        抛了异常：${e.message}`);
    continue;
  }
  check(c.name, actual, c.expect);
}

console.log('\n── evaluate ──');
const cfg = loadConfig();
const roles = loadRoles(cfg);
for (const c of fixtures.evaluate) {
  let actual;
  try {
    actual = evaluate(c.pr, roles);
  } catch (e) {
    fail++;
    console.log(`  FAIL: ${c.name}\n        抛了异常：${e.message}`);
    continue;
  }
  const expect = { canMerge: c.expect.canMerge };
  if (c.expect.failsRule) {
    const has = (actual.failures ?? []).some((f) => f.rule === c.expect.failsRule);
    if (!has) {
      fail++;
      console.log(`  FAIL: ${c.name}`);
      console.log(`        期望第 ${c.expect.failsRule} 条失败，实际失败规则：${JSON.stringify((actual.failures ?? []).map(f => f.rule))}`);
      continue;
    }
  }
  check(c.name, actual, expect);
}

if (fixtures.parseBranchForTask) {
  console.log('\n── parseBranchForTask ──');
  for (const c of fixtures.parseBranchForTask) {
    let actual;
    try {
      actual = parseBranchForTask({ branch: { pattern: c.pattern } }, c.branch, c.taskId);
    } catch (e) {
      fail++;
      console.log(`  FAIL: ${c.name}\n        抛了异常：${e.message}`);
      continue;
    }
    check(c.name, actual, c.expect);
  }
}

// ─────────────────────────────────────────────────────────────
// 闭环测试：生成器 → 解析器
// ─────────────────────────────────────────────────────────────
//
// 为什么必须有这条：T78 的主路径死锁就是"生成器发表格、解析器只认冒号"。
// 而当时的夹具全是手写冒号形式，等于把被测代码的假设抄了一遍，
// 所以两边早就对不上、测试却全绿。
//
// 这条用例不看手写样本，只看**生产代码真正会发出去的东西**：
//   buildReviewComment(...) 的输出 → parseApprovalBlock 的输入
// 任何一方改格式，这条立刻红。
if (typeof buildReviewComment === 'function') {
  console.log('\n── 闭环：生成器 → 解析器 ──');

  const cfg2 = loadConfig();
  const roles2 = loadRoles(cfg2);

  // 挑一个真实同组角色当评审人（用角色表里的真 bot_id）
  const someRole = Object.entries(roles2.roles)[0];
  const identity = { role: { name: someRole[0], bot_id: someRole[1].bot_id } };

  const cases = [
    { name: '闭环: approve 正文能被自己的解析器认', verdict: 'approve', expectedVerdict: 'approve' },
    { name: '闭环: request-changes 正文能被自己的解析器认', verdict: 'request-changes', expectedVerdict: 'request-changes' },
  ];

  for (const c of cases) {
    let out, parsed;
    try {
      out = buildReviewComment(identity, roles2, {
        verdict: c.verdict,
        reviewedCommit: 'abc123def',
        body: '这是一条闭环测试正文。',
        branch: 'feat/T78',
        taskId: 'T78',
      });
      parsed = parseApprovalBlock(out);
    } catch (e) {
      loopFail++; fail++;
      console.log(`  ⟳ FAIL: ${c.name}\n          抛了异常：${e.message}`);
      continue;
    }
    loopCheck(c.name, parsed, {
      hasIdentityHeader: true,          // ← 死锁的核心断言
      identityMatchesApprover: true,
      verdict: c.expectedVerdict,
      reviewedCommit: 'abc123def',
    });
  }

  // 主 Agent 批准正文同样要能解析回来（另一条生产路径）
  let leadOut, leadParsed;
  try {
    const leadIdentity = { role: { name: 'lead', bot_id: 'bot_lead_test' } };
    leadOut = buildReviewComment(leadIdentity, roles2, {
      verdict: 'approve',
      reviewedCommit: 'abc123def',
      body: '主 Agent 批准。',
      asLead: true,
    });
    leadParsed = parseApprovalBlock(leadOut);
  } catch (e) {
    loopFail++; fail++;
    console.log(`  ⟳ FAIL: 闭环: 主 Agent 批准正文能被解析\n          抛了异常：${e.message}`);
  }
  if (leadParsed) {
    loopCheck('闭环: 主 Agent 批准正文能被解析', leadParsed, {
      isLeadApproval: true,
      reviewedCommit: 'abc123def',
    });
    // leadSession 必须与角色表一致，否则规则 9 会拒
    loopCheck('闭环: 主 Agent session 与角色表一致', leadParsed, {
      leadSession: roles2.lead?.session ?? null,
    });
  }
}

console.log(`\n=== ${pass} 通过，${fail} 失败 ===\n`);
process.exit(fail === 0 ? 0 : 1);
