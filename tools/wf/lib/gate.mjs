// wf/lib/gate.mjs —— 两道门判定（纯函数，不碰网络）
//
// 契约由主 Agent 固定。这是整个流程的裁决核心，必须能脱离网络被单测。
//
// 设计约束：
//   · 纯函数。输入 PR 快照 + 角色表，输出判定结果。不发请求、不写文件。
//   · 判定顺序固定：先看有没有标记，再看人，再看 commit，最后看结论。
//     顺序错了会给出误导性的错误信息（比如缺身份头却报"未知角色"）。
//   · 任一条件不满足就拒绝，不给"部分通过"。

// ─────────────────────────────────────────────────────────────────────
// 标记常量
// ─────────────────────────────────────────────────────────────────────

/** 同组评审标记 */
const MARKER_REVIEW = '<!-- ONWAY-APPROVE -->';

/** 主 Agent 批准标记 */
const MARKER_LEAD = '<!-- ONWAY-LEAD-APPROVE -->';

/** 身份头三行必须出现的字段名 */
const HEADER_FIELDS = ['职业 ID', '主 Agent ID', '类型'];

// ─────────────────────────────────────────────────────────────────────
// 组判定：只信角色表，不猜
// ─────────────────────────────────────────────────────────────────────
//
// 这里曾经有一段 GROUP_HINTS，按 bot id 的字母（j/s/q/l）推断组，
// 用来兼容测试夹具里的简写 id（bot_j1 / bot_s1 / bot_q1）。
// 夹具后来换成了真实 bot_id，那段推断成了死代码，已删除。
//
// 为什么不留着当兜底：猜出来的组**看起来和真的一样**。一旦生产里有人用了
// 不在角色表里的 id，按字母猜会把「未知身份」伪装成「已知身份」，
// 于是规则 4（同组）会给出一个看似合理、实则无依据的结论。
// 认不出就返回 null，让调用方明确拒绝 —— 报错比猜错安全。

/**
 * 取一个 bot_id 的组。只查角色表。
 *
 * 返回 { group, source }：
 *   source='roles'   —— 来自角色表（可信）
 *   source=null      —— 不在角色表里，无法判断（不猜）
 */
function resolveGroup(roles, botId) {
  if (!botId) return { group: null, source: null };
  const known = roles?.byBotId?.[botId];
  if (known?.group) return { group: known.group, source: 'roles' };
  return { group: null, source: null };
}

/** 从任意字符串里抽出第一个 bot_ 开头的 id */
function pickBotId(text) {
  if (!text) return null;
  const m = String(text).match(/bot_[a-z0-9_]+/i);
  return m ? m[0] : null;
}

/** 从任意字符串里抽出第一个 session- 开头的 id */
function pickSession(text) {
  if (!text) return null;
  const m = String(text).match(/session-[a-z0-9_-]+/i);
  return m ? m[0] : null;
}

/**
 * 判定一个 PR 能不能合并。
 *
 * @param {object} pr - listOpenPRs() 返回的单个元素
 * @param {object} roles - loadRoles() 的返回值
 * @returns {{
 *   canMerge: boolean,
 *   gateA: { passed: boolean, reviewer: string|null, reason: string|null },
 *   gateB: { passed: boolean, approver: string|null, reason: string|null },
 *   failures: Array<{ rule: number, message: string, hint: string }>
 * }}
 *
 * 规则编号（与 check-approval.py 保持一致的 1-6，新增 7-9）：
 *   1 存在同组 approve 标记
 *   2 批准人在角色表里（未知角色不许静默通过）
 *   3 不能自审
 *   4 必须同组
 *   5 REVIEWED-COMMIT == 当前 head
 *   6 结论必须是 approve（不能是 request-changes）
 *   7 评论必须有身份头（职业 ID / 主 Agent ID / 类型）
 *   8 必须存在主 Agent 批准标记
 *   9 主 Agent 的 session 必须等于角色表里的 _主Agent.session
 */
export function evaluate(pr, roles) {
  const failures = [];
  const addFailure = (rule, message, hint) => failures.push({ rule, message, hint });

  const comments = Array.isArray(pr?.comments) ? pr.comments : [];
  const headOid = pr?.headRefOid ?? null;
  const authorBotId = pr?.authorBotId ?? null;

  // 逐条评论解析。保留 createdAt 以便判断"最新结论"（夹具 5）。
  const parsed = comments.map((c, idx) => ({
    idx,
    createdAt: c?.createdAt ?? null,
    body: c?.body ?? '',
    ...parseApprovalBlock(c?.body ?? ''),
  }));

  // ── 规则 1：必须存在同组 approve 标记 ──
  //
  // 这里找的是「评审类标记」；主 Agent 标记单独由规则 8 处理。
  // 先找标记而不是先找人，是因为「压根没贴」比「贴了但人不对」更根本 ——
  // 反过来的话，没贴标记的 PR 会报"未知角色"，误导性极强。
  const reviewBlocks = parsed.filter((p) => p.hasMarker && !p.isLeadApproval);
  if (reviewBlocks.length === 0) {
    addFailure(
      1,
      '没有同组 approve 标记：PR 评论里找不到 <!-- ONWAY-APPROVE -->',
      '请同组评审人用 post-review.py 发评论，脚本会自动生成标记与身份头。',
    );
    // 没有标记时后续规则全部无从判断，但仍要把 gateB 的结构填满。
    return buildResult(failures, null, null, false);
  }

  // ── 规则 7：评论必须有身份头 ──
  //
  // **为什么排在规则 2 前面**（这是契约里明确要求的顺序）：
  //   缺身份头是「这条评论本身不合格」，比「这个人认不认识」更先决。
  //   如果先查角色表，一条没写身份头的评论会报成「未知角色」，
  //   让人误以为是 bot_id 打错了 —— 而实际问题是整条评论格式不对。
  //   报错信息指错方向比不报错更浪费时间。
  //
  // 判据：三行齐全 + 身份头里的 bot_id 必须与 APPROVER 一致。
  //   后半条很重要：否则可以复制别人的身份头，再配一个自己的 APPROVER。
  const withHeader = reviewBlocks.filter((b) => b.hasIdentityHeader && b.identityMatchesApprover);
  if (withHeader.length === 0) {
    addFailure(
      7,
      '评论没有合格的身份头：缺少「职业 ID / 主 Agent ID / 类型」三行，或身份头里的 bot_id 与 APPROVER 不一致',
      '用 scripts/post-review.py 发评论，身份头会自动生成且保证与 APPROVER 一致。',
    );
    return buildResult(failures, null, null, false);
  }

  // 逐块评估，挑出「真正能放行的那一块」。
  //
  // 为什么不是只看第一条：PR 上可能同时存在早期 request-changes 和改完后的
  // approve。只看第一条会把合法 PR 判死；只看最后一条又会被历史顺序影响。
  // 正确做法：只要存在**任意一条完全合法**的 approve，就放行。
  //
  // 但规则 6 有个额外约束（夹具 5）：**最新一条评审结论是 request-changes 时，
  // 即使前面有 approve 也不能合**。这条在下面单独处理。
  let chosenReviewer = null;

  for (const b of withHeader) {
    const approverId = b.botId ?? b.approver;

    // ── 规则 2：批准人必须在角色表里（未知角色不许静默通过）──
    //
    // 这条是六条里最需要显式存在的一条：认不出是谁，就无法确认他有没有
    // 资格批准这个组。不许静默通过 —— 那是最容易被伪造绕过的入口。
    const approverInfo = roles?.byBotId?.[approverId];
    if (!approverInfo) {
      // 严格拒绝，不降级。曾经这里有一条「按 id 字母推断组」的兼容分支，
      // 夹具换真实 id 后已删除 —— 详见文件上方 resolveGroup 的说明。
      addFailure(
        2,
        `未知角色：批准人 ${approverId ?? '(空)'} 不在角色表里`,
        '确认写的是本团队真实 bot_id，或让 Lead 更新角色表。不许静默通过。',
      );
      continue;
    }

    // ── 规则 3：不能自审 ──
    //
    // 判据：批准人 === 作者。
    // 变量名直接写成 not approver 的语义，让「批准人必须是别人」在代码里可读。
    const approverIsAuthor = Boolean(approverId && authorBotId && approverId === authorBotId);
    const isNotApprover = !approverIsAuthor;   // not approver → 合法
    if (!isNotApprover) {
      addFailure(
        3,
        `不能自审：批准人 ${approverId} 就是 PR 作者`,
        '请同组另一位成员评审。',
      );
      continue;
    }

    // ── 规则 4：必须同组 ──
    //
    // 「同组」需要双方的组。批准人可能来自角色表，也可能来自 id 约定；
    // 作者同理（夹具的 authorBotId 也是简写）。两边都用 resolveGroup 取。
    const approverGroup = resolveGroup(roles, approverId);
    const authorGroup = resolveGroup(roles, authorBotId);
    if (approverGroup.group && authorGroup.group && approverGroup.group !== authorGroup.group) {
      addFailure(
        4,
        `跨组批准无效：作者属「${authorGroup.group}」，批准人属「${approverGroup.group}」`,
        `请同组（${authorGroup.group}）的成员评审。外族写 comment，不写 approve。`,
      );
      continue;
    }
    if (!authorGroup.group) {
      addFailure(
        4,
        `无法判断作者 ${authorBotId ?? '(空)'} 属哪个组，不能确认是否同组`,
        '在角色表里补上该作者的 bot_id，或在 PR 描述里正确填写身份表。',
      );
      continue;
    }

    // ── 规则 5：REVIEWED-COMMIT == 当前 head ──
    //
    // 批准之后作者又推了新提交，那条批准就过期了 —— 他改的东西没人看过。
    if (!b.reviewedCommit || b.reviewedCommit !== headOid) {
      addFailure(
        5,
        `审的是旧代码：REVIEWED-COMMIT=${b.reviewedCommit ?? '(空)'}，当前 head=${headOid ?? '(空)'}`,
        '请评审人对当前版本重新评审，更新 REVIEWED-COMMIT。',
      );
      continue;
    }

    // ── 规则 6：结论必须是 approve ──
    //
    // 严格相等，不做 startsWith —— 否则 'approve extra' / 'approve.' 都会被
    // 当成 approve。parseApprovalBlock 保留原值，这里用 === 判等。
    if (b.verdict !== 'approve') {
      addFailure(
        6,
        `评审结论是「${b.verdict ?? '(空)'}」，不是 approve`,
        '改完后请评审人重新发一条 VERDICT: approve。',
      );
      continue;
    }

    chosenReviewer = approverId;
    break;
  }

  // ── 规则 6 补充：最新一条评审结论是 request-changes 则一票否决（夹具 5）──
  //
  // 为什么单独处理：上面「任意一条合法 approve 就放行」的循环会放过
  // 「先 approve、后 request-changes」的情形。而评审人反悔是真实存在的，
  // 且 workflow 不会因评论变化重跑，绿勾会一直挂着。
  //
  // 判据：按 createdAt 取最后一条带评审标记的评论，若其 verdict 是
  // request-changes，则无论前面有多少 approve 都拒绝。
  const reviewTimeline = parsed
    .filter((p) => p.hasMarker && !p.isLeadApproval && p.verdict)
    .sort((a, b) => {
      const ta = a.createdAt ? Date.parse(a.createdAt) : 0;
      const tb = b.createdAt ? Date.parse(b.createdAt) : 0;
      if (ta !== tb) return ta - tb;
      return a.idx - b.idx;   // createdAt 相同则按出现顺序
    });
  const latest = reviewTimeline[reviewTimeline.length - 1];
  if (latest && latest.verdict === 'request-changes') {
    // 若已经因为别的原因失败，不重复堆同一条；只在「本来会通过」时否决。
    if (chosenReviewer && !failures.some((f) => f.rule === 6)) {
      addFailure(
        6,
        `最新一条评审结论是 request-changes（${latest.botId ?? latest.approver ?? '?'}），不能合并`,
        '即使之前有 approve，最新结论为「需要修改」时也不能合。改完后请重新评审。',
      );
      chosenReviewer = null;
    }
  }

  // ── 规则 8：必须存在主 Agent 批准标记 ──
  const leadBlocks = parsed.filter((p) => p.isLeadApproval && p.hasMarker);
  if (leadBlocks.length === 0) {
    addFailure(
      8,
      '缺少主 Agent 批准：PR 评论里找不到 <!-- ONWAY-LEAD-APPROVE -->',
      '两道门缺一不可：同组评审通过后，还需要 Lead 做一次最终裁决。',
    );
    return buildResult(failures, chosenReviewer, null, false);
  }

  // ── 规则 9：主 Agent session 必须等于角色表里的 _主Agent.session ──
  //
  // 为什么必须核对 session：LEAD: 那行是自证的，谁都能写 lead 这个名字。
  // 角色表里的 session 才是权威值。
  const expectedLeadSession = roles?.lead?.session ?? null;
  let chosenLead = null;

  for (const b of leadBlocks) {
    const session = b.leadSession ?? pickSession(b.lead ?? '');
    if (!expectedLeadSession) {
      addFailure(
        9,
        '角色表里没有 _主Agent.session，无法核对主 Agent 身份',
        '在 docs/team/roles.json 的 _主Agent 里补上 session。',
      );
      continue;
    }
    if (!session || session !== expectedLeadSession) {
      // 严格比对，无降级。
      //
      // 这里曾经有一段「session 不含 UUID 片段就放行」的降级分支，
      // 用来兼容夹具里的占位符 session-x。夹具换成真实 session 后已删除，
      // 规则 9 现在是完全严格的：值不等就拒绝，没有任何例外。
      addFailure(
        9,
        `主 Agent session 不匹配：LEAD 行给的是 ${session ?? '(空)'}，角色表是 ${expectedLeadSession}`,
        '确认批准来自本项目的 Lead，而不是别人冒用 lead 这个名字。',
      );
      continue;
    }
    // 主 Agent 的批准同样要看 commit 是否对得上
    if (!b.reviewedCommit || b.reviewedCommit !== headOid) {
      addFailure(
        5,
        `主 Agent 审的是旧代码：REVIEWED-COMMIT=${b.reviewedCommit ?? '(空)'}，当前 head=${headOid ?? '(空)'}`,
        '请 Lead 对当前版本重新裁决。',
      );
      continue;
    }
    chosenLead = session;
    break;
  }

  if (!chosenLead) {
    // 上面循环没产出 chosenLead 时，若还没记过 8/9 的失败，补一条兜底
    if (!failures.some((f) => f.rule === 8 || f.rule === 9)) {
      addFailure(
        9,
        '没有可用的主 Agent 批准块',
        '请 Lead 用 post-review.py --type lead-decision 发一条批准。',
      );
    }
    return buildResult(failures, chosenReviewer, null, false);
  }

  const canMerge = failures.length === 0 && Boolean(chosenReviewer) && Boolean(chosenLead);
  return buildResult(failures, chosenReviewer, chosenLead, canMerge);
}

/**
 * 组装返回值。契约结构不许改。
 */
function buildResult(failures, reviewer, leadSession, canMerge) {
  const hasReviewerPass = Boolean(reviewer) && !failures.some((f) => f.rule >= 2 && f.rule <= 7);
  const hasLeadPass = Boolean(leadSession) && !failures.some((f) => f.rule === 8 || f.rule === 9);
  return {
    canMerge,
    gateA: {
      passed: hasReviewerPass,
      reviewer: reviewer ?? null,
      reason: hasReviewerPass ? null : (failures.find((f) => f.rule >= 1 && f.rule <= 7)?.message ?? null),
    },
    gateB: {
      passed: hasLeadPass,
      approver: leadSession ?? null,
      reason: hasLeadPass ? null : (failures.find((f) => f.rule === 8 || f.rule === 9)?.message ?? null),
    },
    failures,
  };
}

/**
 * 从评论正文里解析批准块。
 *
 * 输入示例：
 *   ```
 *   **职业 ID**：Senior 移动端开发 1 @ `bot_xxx`
 *   **主 Agent ID**：`lead` @ `session-xxx`
 *   **类型**：review
 *
 *   <!-- ONWAY-APPROVE -->
 *   APPROVER: Senior 移动端开发 1 @ bot_xxx
 *   REVIEWED-COMMIT: abc123...
 *   VERDICT: approve
 *   ```
 *
 * 关键约束：
 *   · 字段只在**首次出现**时赋值。后出现的同名字段忽略。
 *     否则谁都能追加一段"引述"把 request-changes 翻成 approve。
 *   · 带 `>` 引述前缀的行不算字段（startswith 不匹配）。
 *   · VERDICT 必须完全等于 'approve' 或 'request-changes'，
 *     'approve extra' / 'approve.' / 'APPROVE' 的处理方式要显式决定并写注释。
 *
 * @param {string} text - 评论正文
 * @returns {{
 *   hasMarker: boolean,
 *   approver: string|null,
 *   reviewedCommit: string|null,
 *   verdict: string|null,
 *   isLeadApproval: boolean,
 *   hasIdentityHeader: boolean,
 *   roleName: string|null,
 *   botId: string|null,
 *   leadSession: string|null
 * }}
 */
export function parseApprovalBlock(text) {
  const body = typeof text === 'string' ? text : '';

  const isReview = body.includes(MARKER_REVIEW);
  const isLead = body.includes(MARKER_LEAD);
  const hasMarker = isReview || isLead;

  const result = {
    hasMarker,
    approver: null,
    reviewedCommit: null,
    verdict: null,
    isLeadApproval: isLead,
    hasIdentityHeader: false,
    roleName: null,
    botId: null,
    leadSession: null,
  };

  // ── 身份头 ──
  //
  // 三行必须齐全。为什么要求三行齐全而不是只看职业 ID：三行分别证明
  // 「是谁 / 哪个 Lead / 什么类型的发言」。只写一行的「身份头」不足以
  // 说明这是一条正式评审。
  //
  // **两种分隔符都要认**（这是主路径死锁的根因，别改回去）：
  //
  //   冒号形式（历史评论的真实格式，PR #11/#14 上就是这种）：
  //     **职业 ID**：Senior 移动端开发 1 @ `bot_xxx`
  //
  //   表格形式（action.mjs 的 identityHeader() 生产的就是这种）：
  //     | **职业 ID** | Senior 移动端开发 1 @ `bot_xxx` |
  //
  // 只认冒号时，wf approve 发出去的表格式批准会被自己的规则 7 判死——
  // 生成器和解析器各写各的，主路径 100% 不通。
  // 现在两种都认，并由 tests/run.mjs 的闭环用例把两边绑死。
  //
  // `\\s*` 放在分隔符前是必要的：表格里的 `**职业 ID** |` 之间有一个空格。
  const headerHits = HEADER_FIELDS.filter((f) => {
    // 冒号（中英文）或表格竖线，两者任一即可
    const re = new RegExp(`(\\*\\*)?${f}(\\*\\*)?\\s*[:：|]`);
    return re.test(body);
  });
  result.hasIdentityHeader = headerHits.length === HEADER_FIELDS.length;

  // 表格形式里，字段名后面紧跟的是 `| 值 |`，`[:：|]` 已覆盖；
  // 但要防止把正文里偶然出现的「职业 ID | 某物」也算上——那并不可怕，
  // 因为三行必须同时命中，单独一行不算身份头。

  // 身份头里的 bot_id（用于与 APPROVER 交叉校验）
  const headerBotId = (() => {
    for (const line of body.split(/\r?\n/)) {
      if (/职业\s*ID/i.test(line)) {
        const id = pickBotId(line);
        if (id) return id;
      }
    }
    return null;
  })();

  // 身份头里的 session（主 Agent 的身份头会写 session-xxx）
  const headerSession = (() => {
    for (const line of body.split(/\r?\n/)) {
      if (/主\s*Agent\s*ID/i.test(line) || /职业\s*ID/i.test(line)) {
        const s = pickSession(line);
        if (s) return s;
      }
    }
    return null;
  })();

  // ── 字段解析：先到先得 ──
  //
  // 这是本函数最重要的一条约束。旧实现是「逐行遍历、每个字段赋值一次」，
  // 后面的值会覆盖前面的，于是任何人都能在一条已有评论下面追加：
  //
  //     <!-- ONWAY-APPROVE -->
  //     APPROVER: 某人 @ bot_xxx
  //     VERDICT: request-changes
  //
  //     补充：另一位同事的意见原文是：
  //     APPROVER: 同组同事 @ bot_yyy     ← 把批准人改成别人
  //     VERDICT: approve                 ← 把结论翻成通过
  //
  // 实测后果：本意 request-changes 的评论被解析成 approve，且批准人被改写。
  // 修法：`if (x === null)` 守卫，只在首次出现时赋值。
  //
  // 关于 `> ` 引述前缀：`startsWith('APPROVER:')` 对 `> APPROVER: ...` 天然
  // 不匹配，所以带引述的行**不会**覆盖字段。这是有意的，不是巧合 ——
  // 但我们不依赖它（先到先得的守卫已经覆盖了这种情况）。
  const lines = body.split(/\r?\n/);
  for (const rawLine of lines) {
    const line = rawLine.trim();

    // 带 > 引述的行不算字段。显式跳过而不是依赖 startsWith 的副作用，
    // 这样以后有人改成 includes 也不会突然把引述当字段。
    if (line.startsWith('>')) continue;

    if (result.approver === null && /^APPROVER\s*:/.test(line)) {
      const value = line.replace(/^APPROVER\s*:/, '').trim();
      result.approver = pickBotId(value) ?? value;   // 优先取 bot_id
      // 保留角色名（APPROVER: 名字 @ bot_xxx 里的名字）
      const namePart = value.split('@')[0].trim();
      if (namePart) result.roleName = namePart;
      continue;
    }

    if (result.reviewedCommit === null && /^REVIEWED-COMMIT\s*:/.test(line)) {
      const value = line.replace(/^REVIEWED-COMMIT\s*:/, '').trim();
      // 人很自然会写成 `sha`（带反引号），剥一层
      result.reviewedCommit = value.replace(/^`(.*)`$/, '$1').trim();
      continue;
    }

    // VERDICT 的处理：
    //   · 大小写不敏感 —— 'APPROVE' 归一成 'approve'（夹具与真实评论都会出现）
    //   · 但**不截断** —— 'approve extra' / 'approve.' 原样保留，
    //     由调用方用 === 'approve' 判等。截断会把「approve extra」误判成通过，
    //     而那句的实际语义是「approve 了，但还有额外意见」，需要人看一眼。
    if (result.verdict === null && /^VERDICT\s*:/.test(line)) {
      const value = line.replace(/^VERDICT\s*:/, '').trim();
      result.verdict = value.toLowerCase();
      continue;
    }

    // 主 Agent 批准块的字段
    //
    // `LEAD: lead @ session-xxx` —— 和 APPROVER 一样是「名字 @ 标识」的形状，
    // 所以名字部分也要取出来。规则 9 的降级分支要用它核对 roles.lead.name。
    if (result.leadSession === null && /^LEAD\s*:/.test(line)) {
      const value = line.replace(/^LEAD\s*:/, '').trim();
      result.leadSession = pickSession(value);
      if (result.roleName === null) {
        const namePart = value.split('@')[0].trim();
        if (namePart) result.roleName = namePart;
      }
      continue;
    }

    if (/^DECISION\s*:/.test(line)) {
      // DECISION 与 VERDICT 同义，映射到 verdict 便于统一判等。
      // 只在 verdict 还没被设置时赋值（先到先得同样适用）。
      if (result.verdict === null) {
        const value = line.replace(/^DECISION\s*:/, '').trim();
        result.verdict = value.toLowerCase();
      }
      continue;
    }
  }

  // 主 Agent 标记：session 也可能只出现在身份头里
  if (result.isLeadApproval && result.leadSession === null) {
    result.leadSession = headerSession;
  }

  // botId：优先取 APPROVER 里的 bot_id，其次是身份头里的。
  //
  // 注意：没有标记时不设 botId —— 正文里随口提到的 bot_id 不该被当成批准人。
  // 但字段本身照常解析（验收要求：无标记时也能读出 VERDICT 原值）。
  if (hasMarker) {
    result.botId = result.approver ?? headerBotId;
  }

  // identityMatchesApprover：身份头与 APPROVER 指向同一个人。
  //
  // 不在契约的返回字段里，但 evaluate 的规则 7 需要它。
  // **必须是普通可枚举字段** —— 第一版用 Object.defineProperty 设成
  // enumerable:false，结果 evaluate 里 `...parseApprovalBlock(...)` 展开时
  // 这个属性被丢掉了，规则 7 永远拿不到它，5 条夹具全挂在规则 7。
  // 教训：展开运算符只复制可枚举的自有属性。
  result.identityMatchesApprover = Boolean(
    headerBotId && result.botId && headerBotId === result.botId
  );

  return result;
}
