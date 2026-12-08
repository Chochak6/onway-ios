#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""同组 approve 才能合并 —— 机器判定。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
一个必须先读的现实限制（否则会误以为这里有安全网）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

**这个仓库没有分支保护。** 私有免费仓，GitHub 对
`GET /repos/{owner}/{repo}/branches/{branch}/protection` 返回 403
（Upgrade to GitHub Pro or make this repository public）。

实测：

    $ gh api repos/Chochak6/onway-ios/branches/onway-ios/protection
    {"message":"Upgrade to GitHub Pro or make this repository public to enable
     this feature.","status":403}

意思是：**GitHub 物理上拦不住「没批准就合并」**。哪怕这个脚本判红了，
`gh pr merge` 依然能合并成功，网页上的 Merge 按钮也照样是绿的（可点的）。

所以这套机制的真实定位是：

    让「没批准就合并」这件事**必须经过一道会报错的脚本**，
    而不是「让 GitHub 拒绝合并」。

它防的是「忘了走流程」，不是防「有人故意绕过」。
故意绕过的人只要不跑这个脚本就行了——这一点必须写在这里，
否则下一个人会以为有了保护，反而更危险。

真正的兜底只能是：事后在 PR 上回一条「这条是绕过流程合并的」，
或者升级到有分支保护的套餐。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

用法
    python3 scripts/check-approval.py <PR号>            # 从 GitHub 取数据
    python3 scripts/check-approval.py --data <file>     # 从本地 JSON 夹具取（自测用）

退出码
    0 = 六条全过，可以合并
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

# 身份头里的字段名（规则 7 靠它识别「这条评论有没有写身份」）。
# 与 post-review.py 生成的身份头、以及 PR 描述模板保持同一个词。
IDENTITY_FIELD = "职业 ID"

# 项目根：脚本在 <根>/mobile_app/scripts/ 下，所以要上溯三级才到仓库根。
#   在自测里复制脚本到别处跑变异测试时才需要覆盖，
#   否则「脚本位于哪个目录」会被当成「仓库在哪里」，路径一挪就找不到 roles.json。
REPO_ROOT = Path(
    os.environ.get("ONWAY_REPO_ROOT") or Path(__file__).resolve().parents[2]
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
    注意：不要从整段 body 随便抓「任意一个 bot_」，
    因为正文里可能引用别人的 bot_id（比如评审记录表），会抓错人。
    所以优先在「职业 ID」那一行里找，退化为全文第一个。
    """
    body = pr_body or ""
    for line in body.splitlines():
        if IDENTITY_FIELD in line:
            m = re.search(r"(bot_[a-z0-9]+)", line)
            if m:
                return m.group(1)
    m = re.search(r"(bot_[a-z0-9]+)", body)
    return m.group(1) if m else ""


def has_identity_header(text: str, expected_bot_id: str = "") -> bool:
    """这条评论里有没有「身份头」，且身份头里的 bot_id 与批准人一致。

    为什么要这一条（规则 7）：
        光有 `<!-- ONWAY-APPROVE -->` 标记，不足以证明发言者身份。
        任何人不写身份头也能贴一个标记 + 一个 APPROVER 名字，
        那时规则 2 只能靠 APPROVER 那行里自报的 bot_id 去查 —— 而那是**自证的**。
        身份头让「身份」在评论里显式出现一次，且要求它与 APPROVER 一致，
        把「贴个标记就走」这条捷径堵掉。

    判据（三行都要有）：
        · 「职业 ID」行，且其中出现 expected_bot_id
        · 「主 Agent ID」行
        · 「类型」行

    为什么还要求 bot_id 一致：
        否则可以复制别人的身份头贴上来，再配一个自己的 APPROVER —— 两头都不算了。
    """
    body = text or ""
    if IDENTITY_FIELD not in body:
        return False
    has_lead = "主 Agent ID" in body
    # 「类型」用加粗形式匹配，避免正文里随便一句「类型：xxx」误判
    has_kind = "**类型**" in body or "| 类型 |" in body
    if not (has_lead and has_kind):
        return False
    if expected_bot_id:
        # 身份头里的职业 ID 行必须就是这个批准人
        for line in body.splitlines():
            if IDENTITY_FIELD in line and expected_bot_id in line:
                return True
        return False
    return True


def parse_approval_blocks(text: str):
    """从一段评论文本里解析所有 approve 块。

    返回 list[dict]，每项 {approver_id, reviewed_commit, verdict, has_identity}。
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
        for line in seg.splitlines():
            stripped = line.strip()
            if stripped.startswith("APPROVER:"):
                approver = stripped[len("APPROVER:"):].strip()
            elif stripped.startswith("REVIEWED-COMMIT:"):
                reviewed = stripped[len("REVIEWED-COMMIT:"):].strip()
            elif stripped.startswith("VERDICT:"):
                verdict = stripped[len("VERDICT:"):].strip().lower()
        approver_id = parse_approver_id(approver)
        blocks.append({
            "approver_id": approver_id,
            "approver_raw": approver,
            "reviewed_commit": reviewed,
            "verdict": verdict,
            # 规则 7 的输入：身份头存在且指向同一个 bot_id
            "has_identity": has_identity_header(text, approver_id),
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

    # 逐块评估，挑出**真正能放行的那一块**。
    #
    # 为什么不是「看第一块」：PR 上可能同时存在
    #   · 一条 request-changes（早期评审）
    #   · 一条 approve（改完后重新评审）
    # 只看第一条会把合法 PR 判死；只看最后一条又会被历史顺序影响。
    # 正确做法：只要存在**任意一条完全合法**的 approve，就放行。
    # 同时收集每条失败原因，全部失败时把最相关的那条报出来。
    failures = []
    for b in all_blocks:
        approver_id = b["approver_id"]

        # ── 规则 7：评论必须有身份头，否则标记无效 ──
        #
        # 为什么单独立一条，而不是塞进规则 2：
        #   规则 2 查的是「APPROVER 那行自报的 bot_id 在不在 roles.json」。
        #   但那个 bot_id 是**自证的** —— 谁都能写别人的名字。
        #   身份头要求评论里显式带出「职业 ID / 主 Agent ID / 类型」三行，
        #   且职业 ID 行里的 bot_id 必须与 APPROVER 一致。
        #   这样「贴一个标记 + 一个名字」这条最省事的伪造路径就断了。
        #
        # 顺序放在规则 2 之前：缺身份头是「这条评论不合格」，
        # 比「这个人认不认识」更先决。否则会先报「未知角色」，
        # 让人误以为是 bot_id 写错了，实际上是整条评论格式就不对。
        if not b.get("has_identity"):
            failures.append(reject(
                7,
                "评论没有身份头：虽然有 `<!-- ONWAY-APPROVE -->` 标记，"
                "但缺少「职业 ID / 主 Agent ID / 类型」这三行身份信息"
                "（或身份头里的 bot_id 与 APPROVER 不一致）。\n"
                "  为什么拒绝：APPROVER 那行的 bot_id 是自证的，谁都能写。\n"
                "  身份头让「谁在发言」显式出现一次并可与 APPROVER 互相校验 ——\n"
                "  没有它，任何人不写明身份也能贴一个标记。\n"
                "  该怎么做：用 `scripts/post-review.py` 发评论，身份头会自动生成。",
            ))
            continue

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
