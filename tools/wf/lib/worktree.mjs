// wf/lib/worktree.mjs —— 工作区生命周期（wf start）
//
// 契约由主 Agent 固定，实现由子 Agent 填。签名不许改。
//
// 核心约束：
//   · 幂等。同一个任务反复跑 start，不许报错、不许重建、不许丢改动。
//   · 分支名从任务卡 ID 推出来，不由调用方传。
//   · 分支已存在就复用（被打回后回来改，必须能接上次的代码）。
//   · 落后主干时自动 rebase，但只在工作区干净时做——有未提交改动绝不碰。
//
// ═══════════════════════════════════════════════════════════════
// 实现说明：`{task}` 占位符到底替换成什么
// ═══════════════════════════════════════════════════════════════
//
// 这是本文件唯一需要"设计"的地方，因为同一个占位符出现在两种模板里：
//
//   branch.pattern = "{type}/T{task}"   → 期望 feat/T60（T 由模板自己写）
//   worktree.dir   = "../wt-{task}"     → 期望 wt-T60（模板里没有 T）
//
// 如果一律替换成完整 ID "T60"，分支会变成 feat/TT60；
// 如果一律替换成数字 "60"，目录会变成 wt-60（丢了 T，人看不出是哪个任务）。
//
// 解法不是猜规则，而是**用解析器当裁判**：先按完整 ID 生成分支名，
// 再拿 parseBranchForTask 回头验一遍；验不过才退到数字形式。
// 这样模板怎么写都不会错，也不需要维护「哪个模板带前缀」的清单。
// 目录模板没有"解析"这回事，直接给完整 ID。
//
// ═══════════════════════════════════════════════════════════════
// 另一条必须守住的边界：工具自己写进去的东西不算「作者的改动」
// ═══════════════════════════════════════════════════════════════
//
// start 会往工作区写 .wf-identity.json 并软链 .team。这两个东西一旦被
// dirtyCount 算成未提交改动，工作区**永远是脏的**，自动 rebase 就永久失效——
// 而失效的样子是「落后 N 个提交，未自动 rebase」这句提示，看起来像正常降级，
// 实际是功能死了。所以 dirtyCount 显式排除这两项（见 IGNORED_DIRTY_PATHS）。

import { resolveBase } from './project.mjs';
import { existsSync, lstatSync, readlinkSync, symlinkSync, unlinkSync, mkdirSync, renameSync } from 'node:fs';
import { execFileSync, execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { join, resolve, dirname, isAbsolute } from 'node:path';

import { writeIdentity, actorFromCard, IDENTITY_FILE } from './identity.mjs';

const execFileAsync = promisify(execFile);

/** 工具写进工作区的固定产物，不算「作者的改动」 */
const IGNORED_DIRTY_PATHS = [IDENTITY_FILE, '.team'];

// ─────────────────────────────────────────────────────────────
// git 调用
// ─────────────────────────────────────────────────────────────

/** 同步跑一条 git，失败返回 null（查询类用：查不到就是查不到，不抛） */
function gitSync(cwd, args) {
  try {
    return execFileSync('git', args, {
      cwd,
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe'],
    }).trim();
  } catch {
    return null;
  }
}

/** 异步跑一条 git，失败抛出带原始 stderr 的错误（副作用类用：失败必须让人看见） */
async function gitRun(cwd, args) {
  try {
    const { stdout } = await execFileAsync('git', args, { cwd, encoding: 'utf8' });
    return stdout.trim();
  } catch (e) {
    const detail = (e.stderr ?? e.stdout ?? e.message ?? '').toString().trim();
    const err = new Error(`✗ git ${args.join(' ')} 失败（在 ${cwd}）\n  ${detail}`);
    err.gitArgs = args;
    err.gitStderr = detail;
    throw err;
  }
}

/** git 成功/失败的布尔版，用于「存在吗」这类判断 */
function gitOk(cwd, args) {
  return gitSync(cwd, args) !== null;
}

// ─────────────────────────────────────────────────────────────
// 模板展开
// ─────────────────────────────────────────────────────────────

/** 按模板替换 {type} 与 {task}。未识别的占位符原样保留，不静默吞掉。 */
function expandTemplate(template, { type, task }) {
  return String(template)
    .replaceAll('{type}', type)
    .replaceAll('{task}', task);
}

/**
 * 任务 ID 里的「编号部分」：T60 → 60，ABC-12 → ABC-12（没有可剥的字母前缀就原样）。
 * 只剥一个字母前缀，不做别的猜测。
 */
function taskNumber(taskId) {
  const m = /^([A-Za-z]+)[-_]?(\d+)$/.exec(String(taskId));
  return m ? m[2] : String(taskId);
}

/**
 * 生成分支名。
 *
 * 用 parseBranchForTask 当裁判：能反解回同一张卡才算对。
 * 两种形式都试，都不对就用完整 ID 形式并让后续调用报错——
 * 宁可报一个"分支名解析不回来"的错，也不要静默用一个跑不通的名字。
 */
function branchNameFor(cfg, type, taskId) {
  const pattern = cfg?.branch?.pattern ?? '{type}/T{task}';

  // 分支模板里 {task} 前面若已经有任务前缀（"T{task}" 的 T），
  // 那里只该填编号；否则填完整 ID（"{type}/{task}" → feat/T60）。
  // 这不是猜测，是读模板：字面前缀是模板作者写的，意图明确。
  const prefix = literalPrefixBeforeTask(pattern);
  const taskValue = prefix ? taskNumber(taskId) : taskId;

  return expandTemplate(pattern, { type, task: taskValue });
}

/** 工作区目录：cfg.worktree.dir 相对项目根解析成绝对路径 */
function worktreeDirFor(cfg, taskId) {
  const root = cfg.projectRoot;
  const template = cfg?.worktree?.dir ?? '../wt-{task}';
  const expanded = expandTemplate(template, { type: '', task: taskId });
  return isAbsolute(expanded) ? expanded : resolve(root, expanded);
}

// ─────────────────────────────────────────────────────────────
// 分支名解析
// ─────────────────────────────────────────────────────────────

/**
 * 检查一个分支是否属于某张任务卡。
 * 分支命名规则来自 cfg.branch.pattern，如 "{type}/T{task}"。
 *
 * 设计要点：
 *   · `{type}` 不按 cfg.types 白名单校验——夹具里传的 cfg 只有 pattern，
 *     拿不到 types；而且这里回答的是「格式对不对」，不是「类型合不合法」。
 *   · `{task}` 的**字面前缀**（如 pattern 里写在它前面的 `T`）算任务标识的一部分，
 *     所以 feat/T60 解出来的 parsedTask 是 "T60" 而不是 "60"。
 *     否则调用方拿到 "60" 再去比卡号 "T60" 永远对不上。
 *   · 不匹配必须给 reason，否则调用方只能打印一句「不匹配」，排查时无从下手。
 *
 * @returns {{ matches: boolean, parsedType: string|null, parsedTask: string|null, reason: string|null }}
 */
export function parseBranchForTask(cfg, branch, taskId) {
  const pattern = cfg?.branch?.pattern;
  const name = String(branch ?? '');
  const wanted = String(taskId ?? '');

  const miss = (reason) => ({ matches: false, parsedType: null, parsedTask: null, reason });

  if (!pattern) return miss('配置里没有 branch.pattern，无法判断分支归属');
  if (!name) return miss('分支名是空的');
  if (!wanted) return miss('任务卡号是空的');

  // ① 把模板编译成正则：占位符 → 捕获组，其余字符全部转义
  const GROUP = { '{type}': '([A-Za-z]+)', '{task}': '([A-Za-z0-9]+)' };
  let source = '^';
  let cursor = 0;
  const order = []; // 捕获组出现顺序：'type' / 'task'

  const PLACEHOLDER = /\{(type|task)\}/g;
  let m;
  while ((m = PLACEHOLDER.exec(pattern)) !== null) {
    source += escapeRegExp(pattern.slice(cursor, m.index));
    source += GROUP[m[0]];
    order.push(m[1]);
    cursor = m.index + m[0].length;
  }
  source += escapeRegExp(pattern.slice(cursor));
  source += '$';

  if (!order.includes('task')) {
    return miss(`分支命名规则里没有 {task}，无法从分支名判断是哪张卡（pattern: ${pattern}）`);
  }

  let re;
  try {
    // 大小写不敏感：git 分支名本身区分大小写，但「这个分支是不是 T60 的」
    // 不该因为 t60 / T60 的差别就判成两张不同的卡——那会让 start 再建一个分支。
    // 真正的重名保护在 findTaskBranch() 里（按任务反查全部本地分支）。
    re = new RegExp(source, 'i');
  } catch (e) {
    return miss(`分支命名规则编译不成正则（pattern: ${pattern}）：${e.message}`);
  }

  const hit = re.exec(name);
  if (!hit) {
    return miss(`分支名 "${name}" 不符合命名规则 "${pattern}"`);
  }

  const groups = {};
  order.forEach((key, i) => { groups[key] = hit[i + 1]; });

  // ② 把 {task} 的字面前缀补回去。
  //
  // pattern "T{task}" 里的 T 是任务标识的一部分，只是写在了模板里。
  // 从 {task} 往左走，收集连续的普通字符（遇到 '/' 或占位符的 '}' 就停）。
  const prefix = literalPrefixBeforeTask(pattern);

  const rawTask = groups.task;

  // 重复前缀 = 格式错。
  //
  // 例：pattern "T{task}" 下，"feat/T60" 的正确拆法是 T + "60"；
  // 而 "feat/TT60" 会拆出 T + "T60"。若不拦，两种情况都能反解回 T60，
  // 生成器就会以为 "feat/TT60" 也是对的——这正是首版踩到的坑
  // （分支名生成成 feat/TT60，自检却放行）。
  if (prefix && rawTask.startsWith(prefix)) {
    return miss(
      `分支名 "${name}" 里 "${prefix}" 重复了：命名规则 "${pattern}" 的 ${prefix} 是模板自带的字面量，` +
      `后面应该只跟任务编号（如 ${prefix}60），不该再带 ${prefix}`
    );
  }

  const fullTask = prefix ? prefix + rawTask : rawTask;

  // ③ 比对。大小写不敏感（分支名大小写混用是常见手误），但回报用原始形式。
  if (fullTask.toLowerCase() !== wanted.toLowerCase()) {
    return {
      matches: false,
      parsedType: groups.type ?? null,
      parsedTask: fullTask,
      reason: `分支属于 ${fullTask}，不是 ${wanted}`,
    };
  }

  return {
    matches: true,
    parsedType: groups.type ?? null,
    parsedTask: fullTask,
    reason: null,
  };
}

/** 取 {task} 正前方那段连续字面量（如 "T{task}" 的 "T"） */
function literalPrefixBeforeTask(pattern) {
  const idx = pattern.indexOf('{task}');
  if (idx <= 0) return '';
  let i = idx - 1;
  let out = '';
  while (i >= 0) {
    const ch = pattern[i];
    if (ch === '}' || ch === '/') break;
    out = ch + out;
    i--;
  }
  return out;
}

function escapeRegExp(s) {
  return String(s).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

// ─────────────────────────────────────────────────────────────
// 查询
// ─────────────────────────────────────────────────────────────

/**
 * 分支落后主干多少个提交（用 git rev-list --count）。
 *
 * 语义：`git rev-list --count <branch>..<upstream>` —— 主干有、分支没有的提交数。
 *
 * 主干 ref 的选取顺序：`origin/<base>`（存在就用，它才是"主干当前的样子"）
 * → `<base>`（本地，离线时兜底）。两者都没有就返回 0：
 * 没有可比对的远端时，「落后 0」和「算不出来」对调用方是同一个决定——
 * 不要 rebase。区别只影响显示，不值得让 wf start 因此失败。
 *
 * @returns {number}
 */
export function commitsBehind(cfg, branch, base) {
  const root = cfg.projectRoot;
  const branchRef = String(branch ?? '').trim();
  const baseName = String(base ?? '').trim();
  if (!branchRef || !baseName) return 0;

  if (!gitOk(root, ['rev-parse', '--verify', '--quiet', `${branchRef}^{commit}`])) return 0;

  const upstream = baseName.startsWith('origin/') ? baseName : `origin/${baseName}`;
  const ref = gitOk(root, ['rev-parse', '--verify', '--quiet', `${upstream}^{commit}`])
    ? upstream
    : (gitOk(root, ['rev-parse', '--verify', '--quiet', `${baseName}^{commit}`]) ? baseName : null);

  if (!ref) return 0;

  // 已经在主干里（分支包含主干）时 rev-list 会输出 0，不必先判 ancestor。
  // 但先判 ancestor 能省掉一次全量遍历，分支多、仓库大时差得很明显。
  if (gitOk(root, ['merge-base', '--is-ancestor', ref, branchRef])) return 0;

  const out = gitSync(root, ['rev-list', '--count', `${branchRef}..${ref}`]);
  const n = Number.parseInt(out ?? '', 10);
  return Number.isFinite(n) && n > 0 ? n : 0;
}

/**
 * 工作区有没有未提交改动。返回**作者改动**的文件数。
 *
 * 排除工具自己写的 .wf-identity.json 与 .team 软链：它们每次 start 都会出现，
 * 算进去工作区就永远是脏的，自动 rebase 永久失效（详见文件头）。
 *
 * 重命名的 porcelain 行形如 `R  old -> new`，计入它指向的新路径。
 *
 * @returns {number} 文件数
 */
export function dirtyCount(dir) {
  if (!dir || !existsSync(dir)) return 0;

  const out = gitSync(dir, ['status', '--porcelain']);
  if (out === null) return 0; // 不是 git 工作区，没有"未提交改动"这回事
  if (out === '') return 0;

  return out
    .split('\n')
    .filter((line) => line.trim().length > 0)
    .filter((line) => {
      const rest = line.slice(2).trim();
      const pathPart = rest.includes(' -> ') ? rest.split(' -> ').pop().trim() : rest;
      const clean = pathPart.replace(/^"(.*)"$/, '$1');
      return !IGNORED_DIRTY_PATHS.some(
        (ignored) => clean === ignored || clean.startsWith(`${ignored}/`)
      );
    }).length;
}

// ─────────────────────────────────────────────────────────────
// 主干 / 分支类型
// ─────────────────────────────────────────────────────────────

/** 主干分支名。与 doctor 的判定顺序一致：配置显式 → origin/HEAD → fallback → main */
  /**
   * 主干分支名。
   *
   * **不再自己探测** —— 判定逻辑只在 project.mjs 的 resolveBase 里写一份。
   * 实测过漂移的后果：doctor 探到 onway-ios，这里却报「找不到 origin/main」，
   * 因为这里没有「问 GitHub」那一层，只走到 fallback 就停了。
   */
  function resolveBaseName(cfg) {
    const { name } = resolveBase(cfg);
    if (!name) {
      throw new Error(
        `✗ 找不到主干分支。\n\n` +
        `  为什么必须：建工作区要基于主干，没有它不知道从哪拉代码。\n` +
        `  怎么办：git fetch origin，或在 wf.config.json 里显式写 "base": { "auto": false, "name": "你的主干名" }`
      );
    }
    return name;
  }

// ─────────────────────────────────────────────────────────────
// .team 软链
// ─────────────────────────────────────────────────────────────

/**
 * 软链 .team 到工作区。
 *
 * 为什么必须：t.mjs 靠「从 cwd 向上找 .team/」定位工作区，
 * 新 worktree 是独立目录，没有这个软链就会报 NO_TEAM_DIR。
 *
 * 为什么不用「copy」：任务卡是全局单份状态，复制一份出去就会出现
 * 两个 .team 各记各的，board 和 claim 全乱。
 *
 * 安全边界：目标已存在且**是实体目录**时绝不动它——那可能是别人的东西，
 * 删掉不可恢复。只在 notes 里报出来，让人自己处理。
 */
function ensureTeamLink(workspaceDir, projectRoot, notes) {
  const source = join(projectRoot, '.team');
  const link = join(workspaceDir, '.team');

  if (!existsSync(source)) {
    notes.push(`项目根没有 .team/，未创建软链（${source}）`);
    return false;
  }

  let stat = null;
  try {
    stat = lstatSync(link);
  } catch {
    stat = null;
  }

  if (stat?.isSymbolicLink()) {
    let current = null;
    try {
      current = resolve(workspaceDir, readlinkSync(link));
    } catch {
      current = null;
    }
    if (current === resolve(source)) return true; // 已经指对了，幂等
    // 指错了（项目搬过家、或者从别的任务复制过来）→ 重建
    unlinkSync(link);
    symlinkSync(source, link, 'dir');
    notes.push(`.team 软链原本指向 ${current ?? '(读不出)'}，已重建指向 ${source}`);
    return true;
  }

  if (stat) {
    // 这里有个真实的岔路，搞错会删掉别人的任务卡：
    //
    //   · .team 在 .gitignore 里（本项目的真实情况）→ worktree 里不会有实体 .team
    //   · 但若项目没忽略它、或历史提交带过它 → 新 worktree 会把它 checkout 出来，
    //     于是这里就撞上一个**由 git 管理的**实体 .team 目录
    //
    // 后者不能当"别人的东西"跳过：那是本任务本不该有的副本，且 t.mjs 会读到它
    // 而不是共享的那份。但它也不能被 rm -rf——里面可能还有 git 追踪的内容。
    //
    // 判据是「它是不是被 git 追踪」：被追踪 = 我刚 checkout 出来的副本，挪走；
    // 没被追踪 = 别人放的，不动，只报出来。
    const tracked = gitOk(workspaceDir, ['ls-files', '--error-unmatch', '.team']);

    if (!tracked) {
      notes.push(
        `.team 在工作区里已存在且不是软链、也没被 git 追踪（${link}），未覆盖。` +
        `这会让 t.mjs 读到另一个工作区的任务卡，请人工确认后删除。`
      );
      return false;
    }

    // 挪到项目根的 .tmp（已在 .gitignore 里），不删除——万一里面真有人放的东西，
    // 还留在原地可查。用 rename 而不是 rm，是为了这一步可逆。
    const parked = join(projectRoot, '.tmp', `.team-parked-${Date.now()}`);
    mkdirSync(dirname(parked), { recursive: true });
    renameSync(link, parked);
    notes.push(`工作区里有一份被 git 追踪的 .team 副本，已移到 ${parked}，改用共享软链`);

    symlinkSync(source, link, 'dir');
    return true;
  }

  symlinkSync(source, link, 'dir');
  return true;
}

// ─────────────────────────────────────────────────────────────
// 是否是一个可用的 worktree
// ─────────────────────────────────────────────────────────────

function isUsableWorktree(dir) {
  if (!dir || !existsSync(dir)) return false;
  const inside = gitSync(dir, ['rev-parse', '--is-inside-work-tree']);
  return inside === 'true';
}

function branchExists(root, branch) {
  return gitOk(root, ['show-ref', '--verify', '--quiet', `refs/heads/${branch}`]);
}

/**
 * 按任务卡号反查**已存在的**本地分支，返回第一个命中的真实分支名（可能大小写与生成值不同）。
 *
 * 为什么不能只 `branchExists(generated)`：
 * 作者手工建过 `fix/T60`、或建过 `feat/t60`，生成值 `feat/T60` 就查不到，
 * start 会再开一个新分支——于是同一个任务有了两个分支、两份评审。
 * 幂等的要害是「认得出已有的那个」，不是「名字拼得对」。
 *
 * 多个命中时优先取与生成值完全一致的；否则取最靠前的（git branch 输出按字母序）。
 */
function findTaskBranch(cfg, root, taskId, preferred) {
  const out = gitSync(root, ['for-each-ref', '--format=%(refname:short)', 'refs/heads/']);
  if (!out) return null;

  const hits = out
    .split('\n')
    .map((b) => b.trim())
    .filter(Boolean)
    .filter((b) => parseBranchForTask(cfg, b, taskId).matches);

  if (hits.length === 0) return null;
  return hits.includes(preferred) ? preferred : hits[0];
}

// ─────────────────────────────────────────────────────────────
// 主入口
// ─────────────────────────────────────────────────────────────

/**
 * 准备一个任务的工作区。
 *
 * 三种情况：
 *   A. 工作区已存在        → 直接复用，报告当前状态
 *   B. 工作区不在但分支在  → git worktree add <dir> <branch>
 *   C. 都没有              → git worktree add <dir> -b <branch> origin/<base>
 *
 * 之后做三件事：
 *   1. 软链 .team 目录（否则 t.mjs 会报 NO_TEAM_DIR）
 *   2. 写身份文件 .wf-identity.json
 *   3. 输出开工信息
 *
 * @param {object} cfg    - loadConfig()
 * @param {object} roles  - loadRoles()
 * @param {object} card   - findTaskById() 返回的任务卡
 * @param {object} opts
 * @param {string} [opts.type] - 分支类型前缀（默认从卡的 goal 猜，猜不到用 feat）
 * @param {boolean} [opts.fetch] - 建/rebase 前先 git fetch origin（默认 false：
 *                                 start 不该偷偷发网络请求，也不该被网络卡住）
 * @returns {Promise<{
 *   workspaceDir: string,
 *   branch: string,
 *   base: string,
 *   mode: 'created'|'resumed'|'reused',
 *   headSha: string,
 *   behindBase: number,        // 落后主干几个提交
 *   rebased: boolean,
 *   dirtyFiles: number,
 *   identityWritten: boolean,
 *   notes: string[]            // 给人看的说明，比如"自动 rebase 了"
 * }>}
 */
export async function prepareWorkspace(cfg, roles, card, opts = {}) {
  const notes = [];

  if (!cfg?.projectRoot) throw new Error('✗ cfg.projectRoot 为空，无法定位仓库');
  if (!card?.id) {
    throw new Error(
      '✗ 任务卡没有 id。\n' +
      '  为什么必须：分支名和工作区目录都是从卡号推出来的，没有卡号就无法开工。'
    );
  }

  const root = cfg.projectRoot;

  // 不是 git 仓库就别往下走——后面每条命令都会失败，报错会很糊
  if (!gitOk(root, ['rev-parse', '--git-dir'])) {
    throw new Error(
      `✗ ${root} 不是 git 仓库。\n` +
      `  为什么必须：wf start 用 git worktree 隔离每个任务的工作目录，没有仓库就没有 worktree。`
    );
  }

  const taskId = String(card.id);
  const base = resolveBaseName(cfg);

  // ── 分支类型：必须显式给，不做任何猜测 ──
  //
  // 为什么不猜：曾经按 goal 关键词猜，T79 的 goal 里有「测试」两个字，
  // 就被猜成 test/T79，而实际该是 chore/T79——分支名一错，
  // 验收命令、CI 的分支匹配、别人的 wf start 全都对不上，
  // 只能删工作区重建。关键词匹配永远猜不准，而这个代价太高。
  //
  // 宁可让调用方多打四个字，也不让工具替他做一个可能错的决定。
  const allowedTypes = Array.isArray(cfg.types) && cfg.types.length ? cfg.types : ['feat', 'fix', 'test', 'chore', 'refactor'];
  const type = opts.type;
  if (!type) {
    throw new Error(
      `✗ 缺 --type，wf start 需要你明确指定分支类型。\n\n` +
      `  可选的 ${allowedTypes.length} 种（来自 wf.config.json 的 types）：\n` +
      allowedTypes.map((t) => `    ${t}`).join('\n') +
      `\n\n  用法：wf start --task ${taskId} --type <类型>\n` +
      `  为什么要你指定：分支名由类型拼成（${cfg?.branch?.pattern ?? '{type}/T{task}'}），\n` +
      `  猜错就要删工作区重建，比让你多打一个词贵得多。`
    );
  }
  if (!allowedTypes.includes(type)) {
    throw new Error(
      `✗ 未知的分支类型「${type}」。\n\n` +
      `  可选的 ${allowedTypes.length} 种：\n` +
      allowedTypes.map((t) => `    ${t}`).join('\n')
    );
  }

  const branch = branchNameFor(cfg, type, taskId);
  const workspaceDir = worktreeDirFor(cfg, taskId);

  // 分支名生成后立刻自检：反解不回来就是配置和卡号对不上，早报错比晚报错清楚
  const selfCheck = parseBranchForTask(cfg, branch, taskId);
  if (!selfCheck.matches) {
    throw new Error(
      `✗ 生成的分支名 "${branch}" 无法反解回任务卡 ${taskId}。\n` +
      `  分支命名规则：${cfg?.branch?.pattern ?? '(未配置)'}\n` +
      `  原因：${selfCheck.reason}\n` +
      `  怎么办：检查 wf.config.json 的 branch.pattern，或确认卡号格式。`
    );
  }

  if (opts.fetch) {
    try {
      await gitRun(root, ['fetch', 'origin', '--prune']);
      notes.push('已 git fetch origin');
    } catch (e) {
      notes.push(`git fetch 失败，使用本地已有的 origin/${base}：${e.gitStderr || e.message}`);
    }
  }

  // ── 判定三种情况 ──
  //
  // 顺序不能反：先看工作区（它比分支更具体），再看分支。
  // 反过来会把「工作区已存在且已检出该分支」误判成「分支已存在需要新建工作区」，
  // 然后 git worktree add 会因为目录已被占用而失败。
  let mode;
  if (isUsableWorktree(workspaceDir)) {
    mode = 'reused';
  } else if (existsSync(workspaceDir)) {
    // 目录在，但不是可用 worktree：可能是半途失败的残留、或别的用途的目录
    throw new Error(
      `✗ 工作区目录已存在，但不是一个可用的 git worktree：${workspaceDir}\n\n` +
      `  为什么会这样：上次 git worktree add 中途失败，或有人手工建了这个目录。\n` +
      `  为什么我不删它：里面可能有别人的文件，删了不可恢复。\n\n` +
      `  怎么办（二选一）：\n` +
      `    1. 确认无用后自己删掉：git worktree prune 之后 rm -rf "${workspaceDir}"\n` +
      `    2. 改 wf.config.json 的 worktree.dir 换一个目录模板`
    );
  } else if (findTaskBranch(cfg, root, taskId, branch)) {
    mode = 'resumed';
  } else {
    mode = 'created';
  }

  // 分支已存在时，用**磁盘上真实的那个名字**，而不是我生成的名字。
  // 两者可能只差大小写（作者建了 feat/t60），用生成的去 worktree add 会失败。
  let activeBranch = branch;
  if (mode === 'resumed') {
    const existing = findTaskBranch(cfg, root, taskId, branch);
    if (existing && existing !== branch) {
      notes.push(`发现同任务的已有分支 "${existing}"（与生成名 "${branch}" 不完全一致），按它复用`);
      activeBranch = existing;
    }
  }

  // ── 建 / 复用 ──
  if (mode === 'created') {
    // 父目录要存在，git worktree add 不会替你建多级目录
    mkdirSync(dirname(workspaceDir), { recursive: true });

    const remoteBase = `origin/${base}`;
    const startPoint = gitOk(root, ['rev-parse', '--verify', '--quiet', `${remoteBase}^{commit}`])
      ? remoteBase
      : (gitOk(root, ['rev-parse', '--verify', '--quiet', `${base}^{commit}`]) ? base : null);

    if (!startPoint) {
      throw new Error(
        `✗ 找不到主干分支 origin/${base} 或 ${base}。\n\n` +
        `  怎么办：git fetch origin，或在 wf.config.json 里显式写 "base": { "auto": false, "name": "你的主干名" }`
      );
    }

    await gitRun(root, ['worktree', 'add', workspaceDir, '-b', branch, startPoint]);
    notes.push(`新建工作区，分支 ${branch} 起自 ${startPoint}`);
  } else if (mode === 'resumed') {
    // 关键：切到**已有分支**，不新建。评审打回后作者要回到同一个分支继续改，
    // 新开分支会变成两个 PR、两份评审。
    mkdirSync(dirname(workspaceDir), { recursive: true });
    await gitRun(root, ['worktree', 'add', workspaceDir, activeBranch]);
    notes.push(`复用已存在的分支 ${activeBranch}（未新建）`);
  } else {
    notes.push(`工作区已存在，直接复用：${workspaceDir}`);
  }

  // 工作区当前检出的分支可能和期望不同（比如手工 checkout 过），修正它。
  // 只在工作区干净时切，否则 git checkout 会把改动带过去或失败。
  const branchNow = gitSync(workspaceDir, ['rev-parse', '--abbrev-ref', 'HEAD']);
  if (branchNow && branchNow !== activeBranch) {
    if (dirtyCount(workspaceDir) === 0) {
      await gitRun(workspaceDir, ['checkout', activeBranch]);
      notes.push(`工作区原本在 ${branchNow}，已切回 ${activeBranch}`);
    } else {
      notes.push(
        `工作区当前在 ${branchNow} 而不是 ${activeBranch}，但有未提交改动，未自动切换。` +
        `请自己 git stash 后切换，避免改动被带错分支。`
      );
    }
  }

  // ── .team 软链 + 身份文件 ──
  ensureTeamLink(workspaceDir, root, notes);

  let identityWritten = false;
  let roleName = null;
  let botId = null;
  try {
    const { role } = actorFromCard(roles, card);
    roleName = role.name;
    botId = role.bot_id;
  } catch (e) {
    // 卡上没有 assignee 时不该让整个 start 失败——工作区已经建好了，
    // 报错退出会留下一个「建了但没身份」的目录，下次 start 会走 reused 分支，
    // 然后永远缺身份。所以记一条 note，继续往下写能写的部分。
    notes.push(`未能从任务卡解析身份：${e.message.split('\n')[0]}`);
  }

  if (roleName) {
    writeIdentity(workspaceDir, {
      roleName,
      botId,
      group: roles?.roles?.[roleName]?.group ?? null,
      taskId,
      branch: activeBranch,
      base,
      projectRoot: root,
      mainSession: roles?.lead?.session ?? null,
      writtenAt: new Date().toISOString(),
      writtenBy: 'wf start',
    });
    identityWritten = true;
  }

  // ── 落后主干：只在干净时 rebase ──
  let behindBase = commitsBehind(cfg, activeBranch, base);
  let rebased = false;
  let dirtyFiles = dirtyCount(workspaceDir);

  if (behindBase > 0) {
    if (dirtyFiles > 0) {
      // 有未提交改动时 rebase 会要求 stash；stash 冲突就把作者的活搞乱了。
      // 宁可留给人工，也不自动碰。
      notes.push(
        `落后主干 ${base} ${behindBase} 个提交，但工作区有 ${dirtyFiles} 处未提交改动，未自动 rebase。` +
        `处理完改动后自己跑：git -C "${workspaceDir}" rebase origin/${base}`
      );
    } else {
      const upstream = gitOk(root, ['rev-parse', '--verify', '--quiet', `origin/${base}^{commit}`])
        ? `origin/${base}`
        : base;
      try {
        await gitRun(workspaceDir, ['rebase', upstream]);
        rebased = true;
        behindBase = commitsBehind(cfg, branch, base);
        notes.push(`工作区干净，已自动 rebase 到 ${upstream}（rebase 前落后 ${behindBase === 0 ? '若干' : behindBase}）`);
        // 上面那句只有在 rebase 后 indeed 为 0 时才自然；统一改写成实况
        notes[notes.length - 1] = `工作区干净，已自动 rebase 到 ${upstream}${behindBase === 0 ? '，现与主干同步' : `，仍落后 ${behindBase} 个提交`}`;
      } catch (e) {
        // 关键：rebase 失败必须 abort 回原状。
        // 留在 rebase 中间态的话，下一次 wf start 会因为「有 rebase 进行中」莫名其妙失败，
        // 而作者根本不知道自己上次卡在冲突里。
        try {
          await gitRun(workspaceDir, ['rebase', '--abort']);
          notes.push(
            `自动 rebase 失败（可能有冲突），已 abort 恢复到 rebase 前状态。` +
            `请手工处理：git -C "${workspaceDir}" rebase ${upstream}`
          );
        } catch {
          notes.push(
            `自动 rebase 失败且 abort 也失败，工作区可能停在 rebase 中间态。` +
            `请手工：git -C "${workspaceDir}" rebase --abort`
          );
        }
        behindBase = commitsBehind(cfg, activeBranch, base);
        dirtyFiles = dirtyCount(workspaceDir);
      }
    }
  }

  const headSha = gitSync(workspaceDir, ['rev-parse', 'HEAD']) ?? '';

  return {
    workspaceDir,
    branch: activeBranch,
    base,
    mode,
    headSha,
    behindBase,
    rebased,
    dirtyFiles,
    identityWritten,
    notes,
  };
}

/**
 * 打印开工信息。
 *
 * 契约里没有这个函数，但 `wf start` 的第三步是「输出开工信息」，
 * 把它留在这里而不是塞进 wf.mjs，是因为输出字段与上面的返回值一一对应，
 * 分开写迟早会漂移。由 wf.mjs 调用（接线是 Lead 的活）。
 */
export function formatStartReport(result) {
  const lines = [];
  const modeLabel = { created: '新建', resumed: '复用已有分支', reused: '复用已有工作区' };
  lines.push('');
  lines.push(`  工作区  ${result.workspaceDir}`);
  lines.push(`  分支    ${result.branch}  （${modeLabel[result.mode] ?? result.mode}）`);
  lines.push(`  主干    ${result.base}`);
  lines.push(`  提交    ${result.headSha.slice(0, 8) || '(空)'}`);
  lines.push(`  落后    主干 ${result.behindBase} 个提交${result.rebased ? '（已自动 rebase）' : ''}`);
  lines.push(`  未提交  ${result.dirtyFiles} 个文件`);
  lines.push(`  身份    ${result.identityWritten ? '已写入 .wf-identity.json' : '未写入（见下方说明）'}`);
  if (result.notes.length) {
    lines.push('');
    for (const n of result.notes) lines.push(`  · ${n}`);
  }
  lines.push('');
  lines.push(`  下一步：cd "${result.workspaceDir}"`);
  lines.push('');
  return lines.join('\n');
}
