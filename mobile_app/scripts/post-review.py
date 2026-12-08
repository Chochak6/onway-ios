#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""统一发评论出口 —— 身份头与批准块由脚本生成，人不手写。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
为什么需要这个脚本（真实卡点）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PR #11 卡住了。Senior 移动端开发 1 的评论原文：

    「复审结论：还需要改 —— 只差 PR 描述；代码部分我 approve」

人话说了，但 check-approval.py 读不了：

    $ python3 scripts/check-approval.py 11
    ✗ PR #11 不允许合并（第 1 条未通过）
      没有同组 approve：PR 上找不到 `<!-- ONWAY-APPROVE -->` 标记。

**评审人说了人话，脚本读机器话。** 中间那道转换不能靠人肉记格式：
  · bot_id 手打会错一位，写错就查不到人（规则 2 直接判未知角色）
  · REVIEWED-COMMIT 手填会填成上一版，导致规则 5 判「审的是旧代码」
  · 忘写 MARKER 就是现在这个局面：人都说 approve 了，脚本说没有

所以把「发评论」这件事收成一个出口：人只写正文和结论，
身份、标记、commit 全部由脚本填。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
用法
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    # 先看（强烈建议，评论发出去撤不回来）
    python3 scripts/post-review.py 11 \\
        --as "Senior 移动端开发 1" \\
        --type review \\
        --verdict approve \\
        --body-file 评审.md \\
        --dry-run

    # 确认无误再真发
    python3 scripts/post-review.py 11 \\
        --as "Senior 移动端开发 1" \\
        --type review \\
        --verdict approve \\
        --body-file 评审.md

    # 自测（不联网）
    python3 scripts/post-review.py --self-test

退出码
    0 = 成功（--dry-run 时表示「正文生成成功」）
    1 = 逻辑拒绝（未知角色 / 自审 / 参数不对）
    2 = 无法执行（取不到 PR / 文件读不到）

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
这个脚本防不了什么（写清楚，免得被当安全边界）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  · 它**不是权限系统**：任何人只要能跑它，就能以任何角色名发评论。
    `--as` 只是「我声明我是谁」，脚本没有、也无法验证操作者身份
    （bot 之间共享同一个机器账号和 token）。
  · 真正拦住自审的是 check-approval.py 的规则 3，不是这里的拦截。
    这里的拦截只是**早点报错、别浪费一次评论**。
  · 绕过它直接手写评论仍然可行 —— 那时规则 7（缺身份头）会把关，
    但那也只是提高门槛，不是防伪造。
"""

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

# 项目根：脚本在 <根>/mobile_app/scripts/ 下，上溯三级
REPO_ROOT = Path(
    os.environ.get("ONWAY_REPO_ROOT") or Path(__file__).resolve().parents[2]
).resolve()

ROLES_PATH = REPO_ROOT / "docs/team/roles.json"

APPROVE_MARKER = "<!-- ONWAY-APPROVE -->"
IDENTITY_FIELD = "职业 ID"

DEFAULT_REPO = (
    os.environ.get("ONWAY_REPO")
    or os.environ.get("GITHUB_REPOSITORY")
    or "Chochak6/onway-ios"
)

VALID_TYPES = ("review", "reply", "note")
VALID_VERDICTS = ("approve", "request-changes")


# ─────────────────────────────────────────────────────────────────────
# 角色表
# ─────────────────────────────────────────────────────────────────────

class UnknownRole(Exception):
    """`--as` 传了 roles.json 里没有的角色名。"""

    def __init__(self, given, candidates):
        self.given = given
        self.candidates = candidates
        super().__init__(given)


def load_roles(path: Path = None) -> dict:
    p = path or ROLES_PATH
    if not p.exists():
        raise RuntimeError(f"找不到角色表：{p}")
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def resolve_role(roles_doc: dict, given: str) -> dict:
    """按角色名查 bot_id / 组 / 主 Agent ID。

    查不到就抛 UnknownRole 并带上候选列表 —— **不许猜**。
    为什么严格：猜错等于以别人的身份发言，比报错严重得多。
    """
    roles = roles_doc.get("roles", {})
    info = roles.get(given)
    if not info:
        raise UnknownRole(given, sorted(roles.keys()))

    lead = roles_doc.get("_主Agent") or {}
    return {
        "name": given,
        "bot_id": info.get("bot_id", ""),
        "group": info.get("group", ""),
        "lead_name": lead.get("name", ""),
        "lead_session": lead.get("session", ""),
    }


# ─────────────────────────────────────────────────────────────────────
# 正文组装（纯函数，自测直接调）
# ─────────────────────────────────────────────────────────────────────

def build_identity_header(role: dict, kind: str) -> str:
    """生成身份头三行。

    为什么用表格而不是纯文本行：与 PR 描述里的「身份信息」表同形，
    check-approval.py 的 parse_author_id 已经在按 `职业 ID` 这一行解析，
    两边保持同一种写法，人和脚本都不用记两套格式。

    主 Agent ID 用 roles.json 的 _主Agent（name + session）。
    注意：_主Agent 里**没有 bot_id**，所以这里只能给 name + session。
    不要伪造一个 bot_ 开头的 id —— 那会让解析器抓到错的人。
    """
    lead_name = role.get("lead_name") or "lead"
    lead_session = role.get("lead_session") or "未知"
    return "\n".join([
        "| 项 | 值 |",
        "|---|---|",
        f"| **{IDENTITY_FIELD}** | {role['name']} @ `{role['bot_id']}` |",
        f"| **主 Agent ID** | `{lead_name}` @ `{lead_session}` |",
        f"| **类型** | {kind} |",
    ])


def build_approval_block(role: dict, verdict: str, head_sha: str) -> str:
    """生成机器可读的批准块。

    REVIEWED-COMMIT 必须由调用方传入**刚从 API 取到的 head sha**，
    绝不允许人工填写 —— 手填最容易填成上一版，直接让规则 5 判过期。
    """
    return "\n".join([
        APPROVE_MARKER,
        f"APPROVER: {role['name']} @ {role['bot_id']}",
        f"REVIEWED-COMMIT: {head_sha}",
        f"VERDICT: {verdict}",
    ])


def build_comment(role: dict, kind: str, verdict: str, body: str,
                  head_sha: str = "", pr_number=None) -> str:
    """拼出最终要发的整条评论。

    结构：
        ## 评审 / 回复 / 备注（标题）
        身份头三行
        <用户正文>
        ---
        <批准块>            ← 仅 review 且有 verdict 时
    """
    title = {"review": "评审", "reply": "回复", "note": "备注"}[kind]
    parts = []

    parts.append(f"## {title}" + (f"（PR #{pr_number}）" if pr_number else ""))
    parts.append("")
    parts.append(build_identity_header(role, kind))
    parts.append("")
    parts.append("---")
    parts.append("")
    if body.strip():
        parts.append(body.rstrip())
    else:
        parts.append("（无正文）")

    if kind == "review" and verdict:
        parts.append("")
        parts.append("---")
        parts.append("")
        parts.append(build_approval_block(role, verdict, head_sha))

    return "\n".join(parts)


def build_footer() -> str:
    return (
        "<sub>本评论由 `scripts/post-review.py` 生成。"
        "身份头与批准块由脚本从 `docs/team/roles.json` 填充，非手写。</sub>"
    )


# ─────────────────────────────────────────────────────────────────────
# 自审拦截
# ─────────────────────────────────────────────────────────────────────

def parse_author_id(pr_body: str) -> str:
    """从 PR 描述的「身份信息」表里抓作者 bot_id（与 check-approval 同逻辑）。"""
    body = pr_body or ""
    for line in body.splitlines():
        if IDENTITY_FIELD in line:
            m = re.search(r"(bot_[a-z0-9]+)", line)
            if m:
                return m.group(1)
    m = re.search(r"(bot_[a-z0-9]+)", body)
    return m.group(1) if m else ""


def check_self_review(role: dict, pr_body: str) -> str:
    """若 --as 就是 PR 作者，返回错误说明；否则返回空串。

    为什么在这里拦：等到 check-approval 阶段才发现要重发一次，
    等于白占一条评论。评论发出去撤不回来。
    """
    author_id = parse_author_id(pr_body)
    if not author_id:
        # 作者未知时**不拦**：可能 PR 还没填身份表。
        # 真正的把关在 check-approval 的规则 3（那边作者未知会直接拒绝）。
        return ""
    if author_id == role["bot_id"]:
        return (
            f"拒绝：不能自审。\n"
            f"  --as 是「{role['name']}」（{role['bot_id']}），"
            f"而这正是本 PR 的作者。\n"
            f"  该怎么做：请同组的另一位成员评审。\n"
            f"  （同组 = {(role.get('group') or '未知')}组）"
        )
    return ""


# ─────────────────────────────────────────────────────────────────────
# GitHub 取数 / 发评论
# ─────────────────────────────────────────────────────────────────────

def _gh(args, repo):
    out = subprocess.run(["gh", *args], capture_output=True, text=True, check=False)
    if out.returncode != 0:
        raise RuntimeError(f"gh {' '.join(args)} 失败：{out.stderr.strip()}")
    return out.stdout


def fetch_pr(pr_number: int, repo: str) -> dict:
    meta = json.loads(_gh(["api", f"repos/{repo}/pulls/{pr_number}"], repo))
    return {
        "number": meta.get("number"),
        "body": meta.get("body") or "",
        "head_sha": (meta.get("head") or {}).get("sha") or "",
    }


def post_comment(pr_number: int, repo: str, body: str):
    # 用 -F body=@- 从 stdin 传，避免命令行长度与引号转义问题
    proc = subprocess.run(
        ["gh", "api", "-X", "POST",
         f"repos/{repo}/issues/{pr_number}/comments",
         "-F", "body=@-"],
        input=body, capture_output=True, text=True, check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError(f"发评论失败：{proc.stderr.strip()}")
    return json.loads(proc.stdout)


# ─────────────────────────────────────────────────────────────────────
# 自测
# ─────────────────────────────────────────────────────────────────────

def self_test() -> int:
    """四个夹具：正常生成 / 未知角色 / 自审 / 缺身份头（跨脚本）。

    这里测的是 post-review 的三件事，第四个夹具额外验证
    check-approval 的第 7 条：缺身份头的评论即使有标记也无效。
    """
    passed = 0
    failed = 0

    def case(name, ok, detail=""):
        nonlocal passed, failed
        if ok:
            print(f"PASS: {name}")
            passed += 1
        else:
            print(f"FAIL: {name}" + (f" —— {detail}" if detail else ""))
            failed += 1

    try:
        roles_doc = load_roles()
    except Exception as e:  # noqa: BLE001
        print(f"FAIL: 读取 roles.json 失败 —— {e}")
        return 1

    # 夹具 1：正常生成 —— 身份头三行齐全，bot_id 来自 roles.json
    try:
        role = resolve_role(roles_doc, "Senior 移动端开发 1")
        head = "ca57349ea341d66af2922a7378dbb2c9367e09b1"
        text = build_comment(role, "review", "approve",
                            "代码层面 approve。", head_sha=head, pr_number=11)
        has_id = f"`{role['bot_id']}`" in text and IDENTITY_FIELD in text
        has_main = "主 Agent ID" in text
        has_type = "**类型**" in text
        has_marker = APPROVE_MARKER in text
        has_commit = f"REVIEWED-COMMIT: {head}" in text
        has_verdict = "VERDICT: approve" in text
        # bot_id 必须真的来自 roles.json，不是硬编码
        from_json = role["bot_id"] == roles_doc["roles"]["Senior 移动端开发 1"]["bot_id"]
        case(
            "正常生成：身份头三行齐全 + bot_id 来自 roles.json + 批准块完整",
            all([has_id, has_main, has_type, has_marker, has_commit,
                 has_verdict, from_json]),
            f"id={has_id} main={has_main} type={has_type} marker={has_marker} "
            f"commit={has_commit} verdict={has_verdict} from_json={from_json}",
        )
    except Exception as e:  # noqa: BLE001
        case("正常生成：身份头三行齐全 + bot_id 来自 roles.json + 批准块完整",
             False, str(e))

    # 夹具 2：未知角色 —— 必须报错并列出合法角色
    try:
        resolve_role(roles_doc, "不存在的角色")
        case("未知角色：报错并列出合法角色", False, "没有抛 UnknownRole")
    except UnknownRole as e:
        ok = len(e.candidates) >= 20 and "Senior 移动端开发 1" in e.candidates
        case("未知角色：报错并列出合法角色", ok,
             f"候选数={len(e.candidates)}")
    except Exception as e:  # noqa: BLE001
        case("未知角色：报错并列出合法角色", False, f"抛了别的异常：{e}")

    # 夹具 3：自审 —— 作者 = --as，必须拒绝
    try:
        role = resolve_role(roles_doc, "Senior 移动端开发 1")
        pr_body = (
            "## 身份信息\n\n| 项 | 值 |\n|---|---|\n"
            f"| **职业 ID** | Senior 移动端开发 1 @ `{role['bot_id']}` |"
        )
        err = check_self_review(role, pr_body)
        case("自审：--as 是 PR 作者时拒绝", bool(err) and "不能自审" in err)
    except Exception as e:  # noqa: BLE001
        case("自审：--as 是 PR 作者时拒绝", False, str(e))

    # 夹具 4：缺身份头但有 ONWAY-APPROVE 标记 → check-approval 应判无效
    try:
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        import importlib
        ca = importlib.import_module("check-approval".replace("-", "_"))
    except Exception:
        # 文件名带连字符，正常 import 不行，用 SourceFileLoader
        try:
            from importlib.machinery import SourceFileLoader
            ca = SourceFileLoader(
                "check_approval",
                str(Path(__file__).resolve().parent / "check-approval.py"),
            ).load_module()
        except Exception as e:  # noqa: BLE001
            ca = None
            load_err = str(e)

    if ca is None:
        case("缺身份头但有标记：check-approval 判无效", False,
             f"无法加载 check-approval.py：{load_err}")
    else:
        role = resolve_role(roles_doc, "Senior 移动端开发 1")
        head = "ca57349ea341d66af2922a7378dbb2c9367e09b1"
        author = resolve_role(roles_doc, "Lead 移动端开发")
        pr = {
            "number": 999,
            "body": (
                "## 身份信息\n\n| 项 | 值 |\n|---|---|\n"
                f"| **职业 ID** | Lead 移动端开发 @ `{author['bot_id']}` |"
            ),
            "head_sha": head,
            "comments": [
                # 有标记、有合法同组批准人、commit 也对，**唯独没有身份头**
                f"{APPROVE_MARKER}\n"
                f"APPROVER: {role['name']} @ {role['bot_id']}\n"
                f"REVIEWED-COMMIT: {head}\n"
                f"VERDICT: approve"
            ],
        }
        res = ca.evaluate(pr, roles_doc)
        case("缺身份头但有标记：check-approval 判无效",
             res["ok"] is False,
             f"竟然通过了：{res}")

    print("")
    print(f"=== 结果：{passed} 通过，{failed} 失败 ===")
    return 0 if failed == 0 else 1


# ─────────────────────────────────────────────────────────────────────
# CLI
# ─────────────────────────────────────────────────────────────────────

def main(argv=None) -> int:
    ap = argparse.ArgumentParser(
        description="统一发 PR 评论：身份头与批准块由脚本生成，不手写",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=(
            "示例：\n"
            "  python3 scripts/post-review.py 11 --as \"Senior 移动端开发 1\" \\\n"
            "      --type review --verdict approve --body-file 评审.md --dry-run\n"
        ),
    )
    ap.add_argument("pr", nargs="?", type=int, help="PR 号")
    ap.add_argument("--as", dest="as_role", help="角色名（必须与 roles.json 完全一致）")
    ap.add_argument("--type", dest="kind", choices=VALID_TYPES, default="review",
                    help="评论类型：review / reply / note（默认 review）")
    ap.add_argument("--verdict", choices=VALID_VERDICTS,
                    help="结论：approve / request-changes（仅 review 类需要）")
    ap.add_argument("--body-file", help="正文文件路径（-表示从 stdin 读）")
    ap.add_argument("--dry-run", action="store_true",
                    help="只打印将要发的完整正文，不真的发")
    ap.add_argument("--self-test", action="store_true", help="跑内置夹具，不联网")
    ap.add_argument("--repo", default=DEFAULT_REPO, help=f"仓库（默认 {DEFAULT_REPO}）")
    ap.add_argument("--roles", help="roles.json 路径（默认 docs/team/roles.json）")

    args = ap.parse_args(argv)

    if args.self_test:
        return self_test()

    # ── 参数校验 ──
    if not args.pr:
        ap.print_usage(sys.stderr)
        print("✗ 缺少 PR 号（或用 --self-test）", file=sys.stderr)
        return 1
    if not args.as_role:
        ap.print_usage(sys.stderr)
        print("✗ 缺少 --as 角色名", file=sys.stderr)
        return 1
    if args.kind == "review" and not args.verdict:
        print("✗ --type review 必须给 --verdict（approve 或 request-changes）",
              file=sys.stderr)
        return 1
    if args.kind != "review" and args.verdict:
        print(f"✗ --verdict 只对 --type review 有效，"
              f"当前 --type {args.kind}", file=sys.stderr)
        return 1

    # ── 角色 ──
    try:
        roles_doc = load_roles(Path(args.roles) if args.roles else None)
        role = resolve_role(roles_doc, args.as_role)
    except UnknownRole as e:
        print(f"✗ 未知角色：{e.given}", file=sys.stderr)
        print("", file=sys.stderr)
        print(f"必须与 docs/team/roles.json 里的名字完全一致。合法的角色名（共 {len(e.candidates)} 个）：",
              file=sys.stderr)
        for n in e.candidates:
            info = roles_doc.get("roles", {}).get(n, {})
            print(f"  · {n}  （{info.get('group', '?')}组）", file=sys.stderr)
        print("", file=sys.stderr)
        print("不猜：名字差一个空格都会被拒，这是故意的 —— 猜错等于以别人的身份发言。",
              file=sys.stderr)
        return 1
    except Exception as e:  # noqa: BLE001
        print(f"✗ 读取角色表失败：{e}", file=sys.stderr)
        return 2

    # ── 正文 ──
    if args.body_file:
        try:
            if args.body_file == "-":
                body = sys.stdin.read()
            else:
                body = Path(args.body_file).read_text(encoding="utf-8")
        except Exception as e:  # noqa: BLE001
            print(f"✗ 读正文失败：{e}", file=sys.stderr)
            return 2
    else:
        body = ""

    # ── 取 PR（需要 body 判自审、需要 head_sha 填 REVIEWED-COMMIT）──
    try:
        pr = fetch_pr(args.pr, args.repo)
    except Exception as e:  # noqa: BLE001
        print(f"✗ 取 PR #{args.pr} 失败：{e}", file=sys.stderr)
        return 2

    # ── 自审拦截 ──
    err = check_self_review(role, pr["body"])
    if err:
        print(f"✗ {err}", file=sys.stderr)
        return 1

    # ── 组装 ──
    text = build_comment(
        role, args.kind, args.verdict or "", body,
        head_sha=pr["head_sha"], pr_number=args.pr,
    )
    text = text + "\n\n" + build_footer()

    if args.dry_run:
        print("")
        print("═" * 72)
        print(f"  将要发到 PR #{args.pr} 的完整正文（未发送）")
        print(f"  以「{role['name']}」（{role['bot_id']}，{role['group']}组）身份")
        print(f"  REVIEWED-COMMIT = {pr['head_sha']}（取自 PR 当前 head）")
        print("═" * 72)
        print("")
        print(text)
        print("")
        print("═" * 72)
        print("  确认无误后去掉 --dry-run 再跑一次")
        print("═" * 72)
        return 0

    try:
        created = post_comment(args.pr, args.repo, text)
    except Exception as e:  # noqa: BLE001
        print(f"✗ 发评论失败：{e}", file=sys.stderr)
        return 2

    print(f"✓ 已发到 PR #{args.pr}：{created.get('html_url', '(无链接)')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
