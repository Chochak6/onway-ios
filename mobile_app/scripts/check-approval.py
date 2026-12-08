#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""同组 approve 才能合并 —— 流程闸门 + 审计记录。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
这个脚本到底是什么（先读这段，否则会把它当安全控制）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

定位：**流程闸门 + 审计记录**。不是安全控制。

它防的是「忘了走流程」和「事后说不清谁审过」，
**不防**「有人存心绕过」。这两件事必须分开看，混在一起就会产生
「有检查 = 有安全」的错觉，而那个错觉比没有检查更危险。

### 三道它拦不住的门（都是实测过的）

**① 不跑脚本，直接合并。**
   这个仓库没有分支保护（私有免费仓，GitHub 对
   `GET /repos/{owner}/{repo}/branches/{branch}/protection` 返回 403
   Upgrade to GitHub Pro or make this repository public）。实测：

       $ gh api repos/Chochak6/onway-ios/branches/onway-ios/protection
       {"message":"Upgrade to GitHub Pro or make this repository public to
        enable this feature.","status":403}

   所以 GitHub **物理上拦不住**「没批准就合并」：脚本判红时，
   `gh pr merge` 照样成功，网页上的 Merge 按钮也照样是绿的（可点的）。

**② 跑了脚本，但伪造身份头。**
   这条比①更重要，因为①是「明显没走流程」，而②会拿到一颗**看起来正常**的绿灯。

   身份头（职业 ID / 主 Agent ID / 类型）是**评论正文里的手写文本**，
   脚本只读正文，**无法核对评论的真实作者**。原因是架构层面的：

       $ gh api repos/.../issues/12/comments | jq '.[0].user.login'
       "Chochak6"                    ← 三条「不同评审人」的评论，同一个账号
       $ gh api repos/.../collaborators
       Chochak6                      ← 仓库只有 1 个协作者

   **所有 bot 的评论都出自同一个 GitHub 账号。** 所以在当前架构下，
   「这条评论是谁发的」在 GitHub 层面根本不可区分 —— 身份只能靠正文里
   手写的字符串，而那谁都能写。

   实测：作者本人写一条评论，APPROVER 填同组同事的名字与 bot_id，
   脚本会输出「✓ 可以合并」，EXIT=0。

   **所以绿灯的含义是「有人把协议块贴出来了」，
   不是「那个人真的看过这份代码」。**

   不建 24 个 GitHub App 来解决这件事：所有 bot 在同一台机器、
   同一个 token，A 能拿 B 的。建独立身份解决不了防伪，
   只是把假象做得更贵。

**③ 改脚本本身。**
   workflow 曾用 checkout 检出的 PR head 去跑判定脚本，
   于是任何 PR 都能把自己的裁判改成 `sys.exit(0)`。
   现行修法：判定用 **base 分支的脚本**，且自测进了 CI。
   但这仍然是「同一仓库内的自我约束」，不是外部保证。

### 那它剩下的价值是什么

  · **流程闸门**：忘了贴协议块的 PR 会红，逼人回去补。
  · **审计记录**：协议块里有 REVIEWED-COMMIT，事后能查「他审的是哪一版」，
    以及「批准之后作者有没有偷偷再推提交」（规则 5 挡的就是这个）。
  · **减少误会**：自审、跨组、审旧代码这三类常见错误会在合并前被点出来。

这些是真价值，但它们都是「减少事故概率」，不是「阻止恶意」。

真正的兜底只能是：事后在 PR 上回一条「这条是绕过流程合并的」，
或者升级到有分支保护的套餐，或改成公开仓库。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

用法
    python3 scripts/check-approval.py <PR号>            # 从 GitHub 取数据
    python3 scripts/check-approval.py --data <file>     # 从本地 JSON 夹具取（自测用）

退出码
    0 = 判定通过，可以合并
    1 = 不允许合并（会打印具体哪一条没过、为什么）
    2 = 用法错误 / 取数失败（不是「判定为不通过」，是「没法判定」）

设计要点：**取数与判定分离**。
    判定函数 `evaluate(pr, roles)` 是纯函数，只吃数据，不碰网络。
    这样自测可以喂本地构造的 JSON 夹具，不必真的去改 PR 数据。
    （任务卡明确要求：不许真的去改 PR 数据来测。）
"""

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

# 协议标记与字段（与 docs/TEAM-ROLES.md §3.1 严格一致）
APPROVE_MARKER = "<!-- ONWAY-APPROVE -->"

# PR 描述身份表里的字段名。parse_author_id 只认这一行里的 bot_id。
# 定义成常量而不是字面量，避免两处写法不一致导致「一处改了另一处没改」。
IDENTITY_FIELD = "职业 ID"

def find_repo_root(start: Path) -> Path:
    """从 start 往上找，直到找到含 `mobile_app/Package.swift` 的目录。

    为什么不用 `Path(__file__).parents[N]`（这是本项目第四次踩同一个坑）：
        硬编码层级假定「脚本永远在某个固定深度的目录里」。
        一旦脚本被搬到别处，那个 N 就错了，而且**错得很安静** ——
        表现为「找不到 roles.json」，看起来像配置问题，实际是路径问题。

        本项目的四次实例：
          1. gate.sh            `dirname $0/..` 假设在 mobile_app/scripts/
          2. SnapshotHarness    `#filePath` 往上推，搬到 Sources/OnwaySnapshotSupport/ 后失效
          3. post-review.py     parents[2]
          4. check-approval.py  parents[2] —— workflow 把它复制到 .trusted/ 后少一层，
             指向 workspace 的父目录，**导致对所有 PR 永远 exit 2**（含完全合规的 PR）

        前两次是搬家触发，后两次是「运行时位置不同」触发。
        硬编码层级在任何时候都是定时炸弹。

    判据为什么是 `mobile_app/Package.swift`：
        它是这个仓库唯一稳定且唯一的锚点 —— 只要还在这个项目里就有，
        不会因为脚本搬家、被复制到 .trusted/、或装到 PATH 里而消失。
        用 `.git` 不行：copy 到 .trusted/ 后仍在同一个 .git 里，反而找不到「脚本该用哪个仓库」的区分度；
        用 `docs/team/roles.json` 也不行：那正是我们要找的东西，循环依赖。

    找不到就**直接退出**，不猜、不降级 —— 猜错会让脚本读错仓库的 roles.json，
    那比报错严重得多（会拿别人的角色表做权限判断）。
    """
    d = start.resolve()
    while True:
        if (d / "mobile_app" / "Package.swift").exists():
            return d
        if d == d.parent:      # 到根了还没找到
            raise SystemExit(
                "✗ 找不到仓库根：从 {start} 一路向上都没有 mobile_app/Package.swift。\n"
                "  该怎么做：确认脚本在仓库内运行；或显式设置 ONWAY_REPO_ROOT=<仓库根>。\n"
                "  为什么不猜：读错仓库的 roles.json 会拿别人的角色表做权限判断，比报错严重得多。"
                .format(start=start)
            )
        d = d.parent


# 项目根：优先用显式覆盖，否则**从脚本位置向上找**（不再硬编码层级）。
#
# ONWAY_REPO_ROOT 保留的意义：自测要把脚本拷到别处跑「换目录仍能找到 roles.json」
# 这条用例时，给一个明确入口；以及在极少数无法向上找的场景下兜底。
# 但**默认路径不再依赖脚本深度** —— 这才是真正的修复。
REPO_ROOT = Path(
    os.environ.get("ONWAY_REPO_ROOT") or find_repo_root(Path(__file__).resolve().parent)
).resolve()

REQUIRED_ROLES = "docs/team/roles.json"

# 仓库：优先用 GitHub Actions 注入的 GITHUB_REPOSITORY（形如 owner/repo），
# 否则退回默认值。写死会让 fork 或迁移后的仓库去查错的地址。
DEFAULT_REPO = os.environ.get("ONWAY_REPO") or os.environ.get("GITHUB_REPOSITORY") or "Chochak6/onway-ios"


# ─────────────────────────────────────────────────────────────────────
# 解析层
# ─────────────────────────────────────────────────────────────────────

def parse_approver_id(approver_field: str) -> str:
    """从 `APPROVER: Lead 移动端开发 @ bot_mxdg5ce1tmwxq` 里取出 bot_id。

    取第一个 bot_ 开头的 id。取不到返回空串 —— 调用方按「未知角色」拒绝。
    """
    m = re.search(r"(bot_[a-z0-9]+)", approver_field or "")
    return m.group(1) if m else ""


def parse_author_id(pr_body: str) -> str:
    """从 PR 描述的身份表里抓作者 bot_id。

    模板形如：
        | **职业 ID** | Lead 移动端开发 @ `bot_mxdg5ce1tmwxq` |

    抓不到返回空串 —— 调用方按失败处理（违反 PR 模板）。

    **没有回退分支，这是故意的**（PR #14 评审建议 3，已实测复现）：
        旧代码在找不到「职业 ID」行时会退化为「全文第一个 bot_」。
        于是作者只要在正文里随便提一句某个组的 bot_id，就能被判定成那个组。
        实测：作者真实属移动端，正文没填表格、只写了
            「参考了 自动化测试工程师 1 @ bot_mxdlu5av99ny2 的意见」
        结果被判定成质量组，于是质量组的人批准就「同组」通过 ——
        规则 3（自审）和规则 4（同组）用的是同一个 author_id，一起失效。
        也就是说：**作者可以自己挑一个组。**

        删掉回退后，找不到「职业 ID」行就直接拒绝（fail-closed）。
        代价是 PR 模板没填好时会被挡 —— 这正是想要的：
        身份表是判定的唯一输入，缺了就不该继续。
    """
    body = pr_body or ""
    for line in body.splitlines():
        if IDENTITY_FIELD in line:
            m = re.search(r"(bot_[a-z0-9]+)", line)
            if m:
                return m.group(1)
    return ""


def parse_approval_blocks(text: str):
    """从一段评论文本里解析所有 approve 块。

    返回 list[dict]，每项 {approver_id, reviewed_commit, verdict}。
    一段评论里可以有多个块（不同人各发一条），全部收集，由调用方挑。

    格式（允许字段顺序变化、允许行首空白）：
        <!-- ONWAY-APPROVE -->
        APPROVER: 名字 @ bot_xxx
        REVIEWED-COMMIT: <sha>
        VERDICT: approve
    """
    blocks = []
    if APPROVE_MARKER not in (text or ""):
        return blocks

    # 以标记切段：每个标记之后到下一个标记之前，是一个块的候选区
    segments = text.split(APPROVE_MARKER)[1:]
    for seg in segments:
        approver = reviewed = verdict = ""
        # 字段「先到先得」：只在首次出现时赋值，后续同名字段一律忽略。
        #
        # 为什么需要这个（PR #14 评审的阻塞 3，已实测复现）：
        #   旧代码是「逐行遍历、每个字段赋值一次」，后面的值会覆盖前面的。
        #   于是任何人都可以在一条**已有的**评论下面追加一段「引述」：
        #
        #       <!-- ONWAY-APPROVE -->
        #       APPROVER: 某人 @ bot_xxx
        #       VERDICT: request-changes
        #
        #       补充：另一位同事的意见原文是：
        #       APPROVER: 同组同事 @ bot_yyy     ← 把批准人改成别人
        #       VERDICT: approve                 ← 把结论翻成通过
        #
        #   实测后果：本意 request-changes 的评论被解析成 approve，
        #   而且批准人被改写成另一个人。**不需要伪造身份头，只需追加文本。**
        #
        # 注意：Markdown 引述前缀 `> ` 会让 startswith 不匹配，所以带 `>` 的引述
        # 目前不会覆盖；但那是巧合，不是设计。这里按「首次出现生效」修掉根因，
        # 不再依赖「引述必须带 >」这种脆弱前提。
        for line in seg.splitlines():
            stripped = line.strip()
            if not approver and stripped.startswith("APPROVER:"):
                approver = stripped[len("APPROVER:"):].strip()
            elif not reviewed and stripped.startswith("REVIEWED-COMMIT:"):
                reviewed = stripped[len("REVIEWED-COMMIT:"):].strip()
            elif not verdict and stripped.startswith("VERDICT:"):
                verdict = stripped[len("VERDICT:"):].strip().lower()

        # REVIEWED-COMMIT 常被写成带反引号的 `sha`。
        # 不剥会判「第 5 条未通过（审的是旧代码）」，提示清楚但白跑一次来回。
        # 只剥一层包裹的反引号，不做更激进的清洗 —— 免得把错值「修」成看起来对的。
        if len(reviewed) >= 2 and reviewed.startswith("`") and reviewed.endswith("`"):
            reviewed = reviewed[1:-1].strip()

        blocks.append({
            "approver_id": parse_approver_id(approver),
            "approver_raw": approver,
            "reviewed_commit": reviewed,
            "verdict": verdict,
        })
    return blocks


# ─────────────────────────────────────────────────────────────────────
# 判定层（纯函数，不碰网络 —— 自测直接调它）
# ─────────────────────────────────────────────────────────────────────

def evaluate(pr: dict, roles_doc: dict) -> dict:
    """六条规则判定。

    pr 需要这些键（自测夹具照这个形状造）：
        number, body, head_sha, comments: [str, ...]   # 每条评论的正文

    roles_doc 就是 docs/team/roles.json 的内容：
        {"roles": {"角色名": {"bot_id": "...", "group": "移动端"}, ...}}

    返回：
        {"ok": bool, "rule": 失败时是第几条(1..6), "reason": 人话说明,
         "approver": {...} 或 None}
    """
    roles = roles_doc.get("roles", {})
    # bot_id -> (角色名, 组)
    by_bot = {}
    for name, info in roles.items():
        bot = (info or {}).get("bot_id", "")
        if bot:
            by_bot[bot] = {"name": name, "group": (info or {}).get("group", "")}

    def reject(rule, reason, **extra):
        out = {"ok": False, "rule": rule, "reason": reason}
        out.update(extra)
        return out

    # ── 规则 1：存在 approve 标记 ──
    all_blocks = []
    for c in (pr.get("comments") or []):
        all_blocks.extend(parse_approval_blocks(c))
    if not all_blocks:
        return reject(
            1,
            "没有同组 approve：PR 上找不到 `<!-- ONWAY-APPROVE -->` 标记。\n"
            "  该怎么做：请同组评审人在 PR 评论里贴出协议块（见 docs/TEAM-ROLES.md §3.1）。",
        )

    # 作者身份（抓不到就是违反模板 → 拒绝）
    author_id = parse_author_id(pr.get("body") or "")
    if not author_id:
        return reject(
            3,
            "PR 作者身份未知：描述里找不到「职业 ID … bot_xxx」。\n"
            "  该怎么做：按 PR 模板在顶部补「身份信息」表。\n"
            "  为什么按失败处理：没有作者就无法判断是否自审、是否同组——不能默认放行。",
        )
    author_info = by_bot.get(author_id)
    if not author_info:
        return reject(
            2,
            f"PR 作者 `{author_id}` 不在 docs/team/roles.json 里。\n"
            "  该怎么做：确认写的是本团队的真实职业 ID，或让 Lead 更新 roles.json。\n"
            "  为什么按失败处理：作者未知就无法判定同组，不能默认放行。",
        )

    head_sha = (pr.get("head_sha") or "").strip()

    # ── 先看有没有「反悔」：当前 head 上只要有一条 request-changes，就否决 ──
    #
    # 为什么这条要排在「任意一条 approve 就放行」之前（PR #14 评审建议 4）：
    #   旧逻辑是「只要存在任意一条完全合法的 approve 就放行」，好处是能处理
    #   「先 request-changes、改完后 approve」这条正常路径。但副作用是
    #   **approve 不可撤销**：同一 head 上先 approve 后 request-changes，仍然放行。
    #
    #   实测：批准后又反悔（同 commit）→ exit 0，仍放行。
    #   而这条 workflow 又不会因评论变化重跑（pull_request 没有「有新评论」事件），
    #   于是 GitHub 上那颗绿勾会一直挂着，即使评审人已经反悔。
    #
    # 修法：把「否决」的优先级提到「批准」之上。
    #   这更贴近评审直觉 —— 说「还要改」的人，比说「可以了」的人应该更有话语权。
    #   而「先 RC 后 approve」这条正常路径**依然有效**：只要那条 RC 是针对旧 commit 的，
    #   它就不满足「当前 head」这一条件，不会触发否决。
    #   只有当**当前 head 上**同时存在 approve 和 request-changes 时才否决 ——
    #   那种情况本来就应该重新确认。
    # 只在「同一 head 上 approve 与 request-changes 并存」时才触发否决。
    #
    # 为什么不无条件否决：如果一条 RC 是**唯一**的块，走下面的规则 6 会给出
    # 「评审结论是需要修改」这句更直接的提示；把规则 6 变成永远不可达，
    # 等于悄悄删掉一条规则，而自测仍会绿。收窄到「并存」才真正只解决
    # 「approve 不可撤销」这一个问题。
    has_approve_on_head = any(
        x["verdict"] == "approve" and x["reviewed_commit"] == head_sha
        for x in all_blocks
    )
    if has_approve_on_head:
        for b in all_blocks:
            if b["verdict"] != "request-changes":
                continue
            if b["reviewed_commit"] != head_sha:
                continue  # 针对旧 commit 的反对票，不影响当前判定
            who = b.get("approver_raw") or b["approver_id"] or "(未知)"
            return reject(
                9,  # 单独编号，避免与既有六条（1~6，含 7 身份头）混淆
                f"当前版本已有人要求修改：{who} 在 {head_sha[:12]} 上给了 request-changes。\n"
                "  为什么拒绝：说「还要改」比说「可以了」应该更有话语权。\n"
                "  同一 head 上既有 approve 又有 request-changes，需要重新确认结论。\n"
                "  该怎么做：改完后请评审人重新发一条 VERDICT: approve"
                "（并更新 REVIEWED-COMMIT 到新 head）。",
            )

    # 逐块评估，挑出**真正能放行的那一块**。
    #
    # 判据：只要存在**任意一条完全合法**的 approve，就放行。
    # 同时收集每条失败原因，全部失败时把最相关的那条报出来。
    failures = []
    for b in all_blocks:
        approver_id = b["approver_id"]

        # ── 规则 2：批准人必须在 roles.json 里（未知角色不许静默通过）──
        if not approver_id or approver_id not in by_bot:
            failures.append(reject(
                2,
                f"未知角色：批准人 `{b.get('approver_raw') or '(空)'}` "
                f"解析出的 bot_id `{approver_id or '(空)'}` 不在 docs/team/roles.json 里。\n"
                "  为什么拒绝：认不出是谁，就无法确认他有没有资格批准这个组。\n"
                "  不许静默通过 —— 这是最容易被伪造绕过的入口。",
            ))
            continue
        approver_info = by_bot[approver_id]

        # ── 规则 6：结论必须是 approve ──
        if b["verdict"] != "approve":
            failures.append(reject(
                6,
                f"评审结论是「{b['verdict'] or '(空)'}」，不是 approve："
                f"{approver_info['name']} 要求修改，不能合并。\n"
                "  该怎么做：改完代码后请评审人重新发一条 VERDICT: approve。",
            ))
            continue

        # ── 规则 3：不能自审 ──
        if approver_id == author_id:
            failures.append(reject(
                3,
                f"不能自审：批准人 `{approver_info['name']}` 就是 PR 作者。\n"
                "  该怎么做：请同组另一位成员评审。",
            ))
            continue

        # ── 规则 4：必须同组 ──
        if approver_info["group"] != author_info["group"]:
            failures.append(reject(
                4,
                f"跨组批准无效：作者属于「{author_info['group']}」，"
                f"批准人 {approver_info['name']} 属于「{approver_info['group']}」。\n"
                "  为什么拒绝：阻断权跟专业判断绑在一起。外族写 comment，不写 approve。\n"
                "  该怎么做：请同组（" + author_info["group"] + "）的成员评审。",
            ))
            continue

        # ── 规则 5：审的必须是当前 head ──
        if not head_sha:
            failures.append(reject(
                5,
                "无法读取 PR 当前 head sha，不能确认批准是否过期。\n"
                "  为什么按失败处理：宁可挡住，也不要放行一条「不知道审的是哪版」的批准。",
            ))
            continue
        if b["reviewed_commit"] != head_sha:
            failures.append(reject(
                5,
                "审的是旧代码，批准已过期：\n"
                f"    评审时记录的 REVIEWED-COMMIT: {b['reviewed_commit'] or '(空)'}\n"
                f"    当前 PR head            : {head_sha}\n"
                "  为什么拒绝：批准之后作者又推了新提交，他改的东西没人看过。\n"
                "  该怎么做：请评审人对当前版本重新评审并更新 REVIEWED-COMMIT。",
            ))
            continue

        # 六条全过
        return {
            "ok": True,
            "rule": None,
            "reason": (
                f"同组 approve 有效：{approver_info['name']}"
                f"（{approver_info['group']}组）审了 {head_sha[:12]}，"
                f"作者 {author_info['name']}，非同人、同组、commit 匹配。"
            ),
            "approver": {
                "bot_id": approver_id,
                "name": approver_info["name"],
                "group": approver_info["group"],
            },
            "author": {
                "bot_id": author_id,
                "name": author_info["name"],
                "group": author_info["group"],
            },
        }

    # 全部块都不合法：报第一条失败原因（通常是最相关的那条）
    first = failures[0] if failures else reject(1, "没有可用的 approve 块。")
    first["all_failures"] = failures
    return first


# ─────────────────────────────────────────────────────────────────────
# 取数层（只有走真网络时才用；自测不走这里）
# ─────────────────────────────────────────────────────────────────────

def fetch_pr(pr_number: int, repo: str) -> dict:
    """用 gh 取 PR 数据，整理成 evaluate() 要的形状。"""
    def gh(*args):
        out = subprocess.run(
            ["gh", *args], capture_output=True, text=True, check=False
        )
        if out.returncode != 0:
            raise RuntimeError(f"gh {' '.join(args)} 失败：{out.stderr.strip()}")
        return out.stdout

    meta = json.loads(gh(
        "api", f"repos/{repo}/pulls/{pr_number}",
    ))
    # 评论必须分页拉全：--paginate --slurp 返回「页数组的数组」。
    # 不能只用 --jq '.[].body'：body 里含换行时会被拆成多行，解析不可靠。
    comments_json = json.loads(gh(
        "api", "--paginate", "--slurp",
        f"repos/{repo}/issues/{pr_number}/comments",
    ))
    comments = []
    for page in comments_json:
        for c in page:
            comments.append(c.get("body") or "")

    return {
        "number": meta.get("number"),
        "body": meta.get("body") or "",
        "head_sha": (meta.get("head") or {}).get("sha") or "",
        "comments": comments,
    }


def load_roles() -> dict:
    path = REPO_ROOT / REQUIRED_ROLES
    if not path.exists():
        raise RuntimeError(f"找不到 {REQUIRED_ROLES}（在 {REPO_ROOT} 下）")
    with open(path, encoding="utf-8") as f:
        return json.load(f)


# ─────────────────────────────────────────────────────────────────────
# CLI
# ─────────────────────────────────────────────────────────────────────

def main(argv=None) -> int:
    ap = argparse.ArgumentParser(
        description="判定 PR 是否满足「同组 approve 才能合并」",
        epilog="退出码：0 可合并 / 1 不允许 / 2 无法判定（用法或取数错误）",
    )
    ap.add_argument("pr", nargs="?", type=int, help="PR 号")
    ap.add_argument("--data", help="本地 JSON 夹具路径（自测用，不走网络）")
    ap.add_argument("--roles", help=f"roles.json 路径（默认 {REQUIRED_ROLES}）")
    ap.add_argument("--repo", default=DEFAULT_REPO, help=f"仓库（默认 {DEFAULT_REPO}）")
    args = ap.parse_args(argv)

    try:
        roles_doc = load_roles() if not args.roles else json.load(
            open(args.roles, encoding="utf-8")
        )
    except Exception as e:  # noqa: BLE001
        print(f"✗ 无法判定：读取 roles.json 失败 —— {e}", file=sys.stderr)
        return 2

    if args.data:
        try:
            with open(args.data, encoding="utf-8") as f:
                pr = json.load(f)
        except Exception as e:  # noqa: BLE001
            print(f"✗ 无法判定：读取夹具失败 —— {e}", file=sys.stderr)
            return 2
    else:
        if not args.pr:
            print("✗ 用法：check-approval.py <PR号>  或  --data <file>", file=sys.stderr)
            return 2
        try:
            pr = fetch_pr(args.pr, args.repo)
        except Exception as e:  # noqa: BLE001
            print(f"✗ 无法判定：取 PR #{args.pr} 数据失败 —— {e}", file=sys.stderr)
            return 2

    result = evaluate(pr, roles_doc)
    n = pr.get("number", args.pr or "?")

    print("")
    if result["ok"]:
        print(f"✓ PR #{n} 可以合并")
        print(f"  {result['reason']}")
        print("")
        return 0

    print(f"✗ PR #{n} 不允许合并（第 {result['rule']} 条未通过）")
    print(f"  {result['reason']}")
    others = result.get("all_failures") or []
    if len(others) > 1:
        print("")
        print(f"  另外还有 {len(others) - 1} 条 approve 块也不合法：")
        for f in others[1:]:
            print(f"    · 第 {f['rule']} 条：{f['reason'].splitlines()[0]}")
    print("")
    return 1


if __name__ == "__main__":
    sys.exit(main())
