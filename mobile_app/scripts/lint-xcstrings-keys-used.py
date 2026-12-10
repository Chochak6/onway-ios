#!/usr/bin/env python3
r"""检查代码里引用的本地化 key 是否真的存在于 catalog 里。

为什么需要它
------------
`lint-xcstrings-locales.py` 只检查 catalog **内部**一致性（每个 key 是否所有
locale 都有译文），它不知道代码里引用了哪些 key。于是下面这类错误全都能过：

    L10n.text("auth.regsiter.title")     ← 拼错一个字母
    L10n.text("field.emial")             ← 同上

后果不是崩溃，是**页面上原样显示这串 key**。只有人肉点到那个页面才看得见。
本脚本把「代码引用」与「catalog 定义」对上。

扫描方式
--------
1. 从 `Sources/` 下所有 `.swift` 收集字符串字面量（剥掉注释、跳过 `#Preview` 块）
2. 只把「看起来像 key」的字面量当候选：匹配 `^[a-z][a-zA-Z0-9]*(\.[a-z][a-zA-Z0-9]*)+$`
   —— 至少两段、点分、小写开头。这样能排除普通句子与标识符
3. 候选必须出现在任一 catalog 里；否则报错

已知局限（**刻意不处理，写在这里防止有人误以为已经覆盖**）
--------------------------------------------------------
- **动态拼接的 key 判断不了**。例如 `"field.\\(error.field)"`，运行期才知道
  具体值。这类会被候选正则过滤掉（含反斜杠/插值），因此**不受本脚本保护**。
  要彻底堵它，得把 key 做成枚举（编译期检查），那是另一个改动。
- 只认静态字面量，不跟踪常量传递（`static let k = "a.b"; L10n.text(k)` 看不到）。
- 不做「key 是否被使用」的反向检查（catalog 里有但没人用不算错）。

用法
----
    python3 scripts/lint-xcstrings-keys-used.py
    python3 scripts/lint-xcstrings-keys-used.py --verbose

退出码：0 = 通过；1 = 有未定义 key；2 = 环境问题。
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

# 与 lint-no-cjk-literals.py 保持一致的排除口径
EXCLUDED_MODULES = {"PreviewRenderer", "OnwaySnapshotSupport"}

# 看起来像本地化 key 的字面量：至少两段、点分、首段小写字母开头。
# 刻意收窄，避免把 "you@example.com"、"RM 189" 这类普通字符串当成 key。
KEY_SHAPE = re.compile(r"^[a-z][a-zA-Z0-9]*(?:\.[a-z][a-zA-Z0-9]*)+$")

# Swift 字符串字面量（单行；含转义的跳过）
STRING_LITERAL = re.compile(r'"((?:[^"\\\n]|\\.)*)"')

# 本地化调用里的第一个字符串字面量：L10n.text("k") / NSLocalizedString("k")
LOCALIZED_CALL = re.compile(r'(?:L10n\.text|NSLocalizedString)\(\s*"([^"]+)"')

# 已知的 key 命名空间。新增命名空间时必须同步这里，否则那条会成为漏网。
# 受保护的 key 命名空间。
#
# 申请加入这里的条件：该前缀下的 key 会在代码里被**当值传递**（不是直接写在
# L10n.text("...") 里），因而规则 1（本地化调用上下文）抓不到。
#
# 2026-12-11 补 home / placeholder：
#   `MainTab.carry.titleKey` 返回 "home.tab.carry" 这样的字符串，
#   `CarryHomeView` 里也是 `L10n.text("placeholder.carry.title")` 走常量。
#   它们不在清单里，所以 catalog 缺这三个 key 时 lint 报了 pass ——
#   界面会原样显示 "home.tab.carry" 这串字。这是真实缺陷（R-20261111-0335），
#   不是理论风险。加进来之后这个命名空间才真正被保护。
KEY_NAMESPACES = {"auth", "error", "field", "common", "a11y", "samples",
                  "home", "placeholder", "send", "carry", "order", "me"}


def strip_comments(source: str) -> str:
    """去注释，保留字符串。与 lint-no-cjk-literals.py 同一实现思路。"""
    out: list[str] = []
    i, n = 0, len(source)
    state = "code"

    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""

        if state == "code":
            if ch == "/" and nxt == "/":
                state = "line_comment"; out.append("  "); i += 2; continue
            if ch == "/" and nxt == "*":
                state = "block_comment"; out.append("  "); i += 2; continue
            if source.startswith('"""', i):
                state = "multiline"; out.append('"""'); i += 3; continue
            if ch == '"':
                state = "string"; out.append(ch); i += 1; continue
            out.append(ch); i += 1; continue

        if state == "line_comment":
            if ch == "\n": state = "code"; out.append("\n")
            else: out.append(" ")
            i += 1; continue

        if state == "block_comment":
            if ch == "/" and nxt == "*": out.append("  "); i += 2; continue
            if ch == "*" and nxt == "/": state = "code"; out.append("  "); i += 2; continue
            out.append("\n" if ch == "\n" else " "); i += 1; continue

        if state == "string":
            if ch == "\\": out.append(source[i:i + 2]); i += 2; continue
            if ch == '"': state = "code"; out.append(ch); i += 1; continue
            out.append(ch); i += 1; continue

        if state == "multiline":
            if source.startswith('"""', i): state = "code"; out.append('"""'); i += 3; continue
            out.append(ch); i += 1; continue

    return "".join(out)


def mask_preview_blocks(code: str) -> str:
    """跳过 `#Preview { ... }` 整块：预览演示数据里的 key 与产品无关。"""
    lines = code.splitlines(keepends=True)
    out: list[str] = []
    i = 0
    while i < len(lines):
        if "#Preview" not in lines[i]:
            out.append(lines[i]); i += 1; continue
        depth, started = 0, False
        while i < len(lines):
            cur = lines[i]
            for ch in cur:
                if ch == "{": depth += 1; started = True
                elif ch == "}": depth -= 1
            out.append("\n" if cur.endswith("\n") else "")
            i += 1
            if started and depth <= 0:
                break
    return "".join(out)


def load_defined_keys(sources_root: Path) -> tuple[set[str], list[Path]]:
    defined: set[str] = set()
    catalogs: list[Path] = []
    # 源 catalog 现在住在仓库根的 localization/（不在 Sources/ 里），
    # 所以两处都要找。**只认 `.xcstrings`**——`.lproj/*.strings` 是生成物，
    # 里面没有 key 定义，扫进去只会让「已定义 key」计数虚高。
    roots = [sources_root, sources_root.parent / "localization"]
    candidates = []
    for root in roots:
        if root.is_dir():
            candidates.extend(sorted(root.rglob("*.xcstrings")))
    for path in candidates:
        catalogs.append(path)
        try:
            doc = json.loads(path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            print(f"✗ {path} 不是合法 JSON: {exc}", file=sys.stderr)
            raise SystemExit(2)
        defined.update((doc.get("strings") or {}).keys())
    return defined, catalogs


def collect_used_keys(sources_root: Path) -> list[tuple[Path, int, str]]:
    """收集代码里引用的 key。

    **两条判定，缺一不可**：

    1. 位于本地化调用里：`L10n.text("...")` / `NSLocalizedString("...")`
    2. 或匹配已知命名空间前缀（KEY_NAMESPACES）

    为什么不能只用「像 key 的形状」：SF Symbol 名（`"chevron.right"`、
    `"exclamationmark.triangle"`）完全符合点分小写形状，会立刻产生几十条误报。
    实测第一版就是这么错的——52 条误报全是图标名。

    为什么要留前缀这条：`AuthFailureCopy` 这类把 key 当**返回值**的函数，
    key 不写在 `L10n.text(...)` 里，只靠规则 1 会漏。
    新增命名空间时记得同步 KEY_NAMESPACES。
    """
    used: list[tuple[Path, int, str]] = []
    for path in sorted(sources_root.rglob("*.swift")):
        rel = path.relative_to(sources_root)
        if rel.parts and rel.parts[0] in EXCLUDED_MODULES:
            continue
        code = mask_preview_blocks(strip_comments(path.read_text(encoding="utf-8")))

        for lineno, line in enumerate(code.splitlines(), start=1):
            # 规则 1：本地化调用上下文
            for call in LOCALIZED_CALL.finditer(line):
                value = call.group(1)
                if is_static_literal(value):
                    used.append((path, lineno, value))

            # 规则 2：已知命名空间的裸字面量（用于 key 作为返回值的场景）
            for match in STRING_LITERAL.finditer(line):
                value = match.group(1)
                if not is_static_literal(value):
                    continue
                if KEY_SHAPE.match(value) and value.split(".")[0] in KEY_NAMESPACES:
                    # 已经由规则 1 收过的不要重复计数
                    if not any(value in c.group(1) for c in LOCALIZED_CALL.finditer(line)):
                        used.append((path, lineno, value))

    return used


def is_static_literal(value: str) -> bool:
    """含插值或转义的跳过——运行期才知道值，静态判不了。"""
    if "\\(" in value:
        return False
    if "\\" in value:
        return False
    return True


def main() -> int:
    parser = argparse.ArgumentParser(description="检查代码引用的本地化 key 是否都存在")
    parser.add_argument("--sources", default=None)
    parser.add_argument("--verbose", action="store_true")
    args = parser.parse_args()

    sources_root = Path(args.sources) if args.sources else (
        Path(__file__).resolve().parent.parent / "Sources"
    )
    if not sources_root.is_dir():
        print(f"✗ 找不到 Sources 目录: {sources_root}", file=sys.stderr)
        return 2

    defined, catalogs = load_defined_keys(sources_root)
    if not catalogs:
        print("✗ 没找到任何 .xcstrings", file=sys.stderr)
        return 2

    used = collect_used_keys(sources_root)
    missing = [(p, l, k) for p, l, k in used if k not in defined]

    print(f"catalog: {', '.join(str(c.relative_to(sources_root.parent)) for c in catalogs)}")
    print(f"已定义 key: {len(defined)}")
    print(f"代码引用 key: {len(used)}（去重后 {len(set(k for _, _, k in used))}）")

    if missing:
        print("")
        print(f"✗ 发现 {len(missing)} 处引用了不存在的 key（页面上会原样显示 key）：")
        for path, lineno, key in missing:
            try:
                shown = path.relative_to(sources_root.parent.parent)
            except ValueError:
                shown = path
            print(f"  {shown}:{lineno}: \"{key}\"")
        print("")
        print("该怎么做：改用 catalog 里已有的 key，或在 .xcstrings 里补上这一条")
        print("         （并同步所有 locale 的译文，否则 lint-xcstrings-locales 会再报）。")
        return 1

    if args.verbose:
        print("✓ 所有引用的 key 都能在 catalog 里找到")
    else:
        print("pass")
    return 0


if __name__ == "__main__":
    sys.exit(main())
