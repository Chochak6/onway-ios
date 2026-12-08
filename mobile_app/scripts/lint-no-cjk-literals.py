#!/usr/bin/env python3
"""禁止 Sources/ 下出现中文用户可见字面量。

为什么需要它
------------
显示文案一旦写进代码，就等于把「用哪种语言和用户说话」焊死在逻辑里。
本项目已经吃过一次亏：`FieldError` 曾经带 `message: String`，于是领域层、
数据层、ViewModel 各写了一遍中文句子，而页面是英文——同一个错误有三种语言。

判据只留一条：**代码里不许出现 CJK 字符**（注释不算）。

扫描范围
--------
只扫产品模块。`PreviewRenderer` 与 `OnwaySnapshotSupport` 是开发期工具，
它们的输出给开发者看（控制台、失败诊断），不是产品 UI 文案，因此排除。
排除项在 EXCLUDED_MODULES 里显式列出，不靠"恰好没写"。

还会整目录排除 `Sources/**/Previews/`：那里只放演示数据与演示宿主
（`#Preview` 闭包里不能声明 struct，演示宿主只能放文件作用域）。
排除它是**结构性**的——目录里没有产品代码，而不是"为了过验收少看几个文件"。

还会**整块跳过 `#Preview { ... }`**。理由是机制性的：`#Preview` 是
Xcode 画布的演示数据，不参与 App 打包、不会出现在用户手机上；里面的
中文是给人看预览用的，不是产品文案。只跳过该声明本身（按花括号配平），
预览块之外的任何中文仍然会被抓。

用法
----
    python3 scripts/lint-no-cjk-literals.py            # 扫描，违规时 exit 1
    python3 scripts/lint-no-cjk-literals.py --verbose   # 连合规文件也打印

退出码：0 = 无违规；1 = 有违规。
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

# 开发期工具模块：输出面向开发者，不属于产品文案
EXCLUDED_MODULES = {"PreviewRenderer", "OnwaySnapshotSupport"}

# CJK 统一表意文字 + 中文标点 + 全角字符。
# 刻意不做成「只匹配汉字」——中文标点（，。「」）同样是用户可见文案的痕迹。
CJK_PATTERN = re.compile(
    r"[\u4e00-\u9fff"      # 汉字
    r"\u3000-\u303f"       # 中文标点（、。《》「」等）
    r"\uff00-\uffef]"      # 全角字符（，：；！？等）
)


def strip_comments(source: str) -> str:
    """去掉注释，但保留字符串字面量与它们的换行。

    为什么不能用正则一把梭：`"https://example.com"` 里的 `//` 不是注释，
    `"/*"` 也不是块注释起点。必须按状态机扫描：普通代码 / 行注释 /
    块注释 / 字符串 / 多行字符串。

    注释被替换为空格（保留换行），这样行号不变，报错位置仍然准确。
    """
    out: list[str] = []
    i = 0
    n = len(source)
    state = "code"          # code | line_comment | block_comment | string | multiline_string

    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""

        if state == "code":
            if ch == "/" and nxt == "/":
                state = "line_comment"
                out.append("  ")
                i += 2
                continue
            if ch == "/" and nxt == "*":
                state = "block_comment"
                out.append("  ")
                i += 2
                continue
            # 多行字符串 """..."""
            if source.startswith('"""', i):
                state = "multiline_string"
                out.append('"""')
                i += 3
                continue
            if ch == '"':
                state = "string"
                out.append(ch)
                i += 1
                continue
            out.append(ch)
            i += 1
            continue

        if state == "line_comment":
            if ch == "\n":
                state = "code"
                out.append("\n")
            else:
                out.append(" ")
            i += 1
            continue

        if state == "block_comment":
            # 块注释可嵌套（Swift 允许）
            if ch == "/" and nxt == "*":
                out.append("  ")
                i += 2
                continue
            if ch == "*" and nxt == "/":
                state = "code"
                out.append("  ")
                i += 2
                continue
            out.append("\n" if ch == "\n" else " ")
            i += 1
            continue

        if state == "string":
            if ch == "\\":
                # 转义序列整体保留
                out.append(source[i:i + 2])
                i += 2
                continue
            if ch == '"':
                state = "code"
                out.append(ch)
                i += 1
                continue
            out.append(ch)
            i += 1
            continue

        if state == "multiline_string":
            if ch == "\\":
                out.append(source[i:i + 2])
                i += 2
                continue
            if source.startswith('"""', i):
                state = "code"
                out.append('"""')
                i += 3
                continue
            out.append(ch)
            i += 1
            continue

    return "".join(out)


def mask_preview_blocks(code: str) -> str:
    """把 `#Preview ... { ... }` 整块替换为空格（保留换行）。

    为什么整块跳过而不是只跳那一行：演示数据往往写在块内的多行里
    （`AppTextField(label: "重量", ...)` 之类）。只跳标题行等于没跳。

    实现要点：从 `#Preview` 出现的那一行起，按 `{` / `}` 配平找到块尾。
    不做语法解析——这是 lint，不是编译器；配平对 SwiftUI 的 preview 足够。
    """
    lines = code.splitlines(keepends=True)
    out: list[str] = []
    i = 0
    while i < len(lines):
        line = lines[i]
        if "#Preview" not in line:
            out.append(line)
            i += 1
            continue

        # 从这一行开始，累计花括号直到配平
        depth = 0
        started = False
        while i < len(lines):
            cur = lines[i]
            for ch in cur:
                if ch == "{":
                    depth += 1
                    started = True
                elif ch == "}":
                    depth -= 1
            out.append("\n" if cur.endswith("\n") else "")
            i += 1
            if started and depth <= 0:
                break
        continue
    return "".join(out)


def iter_swift_files(sources_root: Path):
    for path in sorted(sources_root.rglob("*.swift")):
        rel = path.relative_to(sources_root)
        if rel.parts and rel.parts[0] in EXCLUDED_MODULES:
            continue
        # Sources/**/Previews/ 只放演示数据与演示宿主，无产品代码
        if "Previews" in rel.parts:
            continue
        yield path


def scan(sources_root: Path, verbose: bool = False) -> int:
    violations: list[tuple[Path, int, str]] = []
    scanned = 0

    for path in iter_swift_files(sources_root):
        scanned += 1
        try:
            source = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            violations.append((path, 0, "文件不是 UTF-8，无法扫描"))
            continue

        code_lines = mask_preview_blocks(strip_comments(source)).splitlines()
        for lineno, line in enumerate(code_lines, start=1):
            if CJK_PATTERN.search(line):
                violations.append((path, lineno, line.strip()))

    print(f"扫描范围: {sources_root}（排除 {', '.join(sorted(EXCLUDED_MODULES))}）")
    print(f"扫描文件: {scanned}")
    print(f"违规行数: {len(violations)}")

    if violations:
        print("")
        print("✗ 发现中文用户可见字面量（注释不算，已排除）：")
        for path, lineno, text in violations:
            snippet = text if len(text) <= 110 else text[:107] + "..."
            try:
                shown = path.relative_to(sources_root.parent.parent)
            except ValueError:
                shown = path
            print(f"  {shown}:{lineno}: {snippet}")
        print("")
        print("该怎么做：把文案搬进 Sources/OnwayLocalization/Resources/Localizable.xcstrings，")
        print("         代码里只留 key；错误用 FieldErrorCode 这类枚举表达，")
        print("         由视图层负责 code → 译文的映射。")
        return 1

    if verbose:
        print("✓ 没有中文用户可见字面量")
    else:
        print("pass")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="禁止 Sources 下出现中文用户可见字面量")
    parser.add_argument("--sources", default=None, help="Sources 目录（默认自动定位到仓库内）")
    parser.add_argument("--verbose", action="store_true")
    args = parser.parse_args()

    if args.sources:
        sources_root = Path(args.sources).resolve()
    else:
        sources_root = Path(__file__).resolve().parent.parent / "Sources"

    if not sources_root.is_dir():
        print(f"✗ 找不到 Sources 目录: {sources_root}", file=sys.stderr)
        return 2

    return scan(sources_root, verbose=args.verbose)


if __name__ == "__main__":
    sys.exit(main())
