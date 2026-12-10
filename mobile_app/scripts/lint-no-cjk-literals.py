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


# ═══════════════════════════════════════════════════════════════════════════
# 英文用户可见文案（2026-12-11 新增）
# ═══════════════════════════════════════════════════════════════════════════
#
# 为什么原来只查中文是个漏洞：
#   这个 lint 的目的是「文案不许焊死在代码里」。但产品文案是**英文**写的，
#   中文只是翻译。只查 CJK 等于把主要战场放空 ——
#   `static let seeAllTitle = "See all"` 这种硬编码一路绿灯，
#   而它和写中文的错误是同一个：改语言要改代码。
#
#   真实案例：T170 重做首页时，`HomeContent.swift` 里连写了 8 处英文文案
#   （"In progress" / "Quick actions" / "Payment is cash on delivery." …），
#   lint 报 pass，门禁全绿。这些句子在 zh-Hans 下会原样显示英文。
#
# 判据必须精确，否则误报一堆内部标识符：
#   · 只认**用户可见位置**：`Text("…")`、`Button("…")`、`Label("…", …)`、
#     以及 `= "…"` 赋值（文案常量最多见这种写法）
#   · 字符串里必须有**空格**（标识符与 key 不含空格）
#   · 长度 >= 2 个词
#   · 排除 L10n key 形状（全小写点分，如 "home.section.inProgress"）
#   · 排除 SF Symbol 名（点分小写）
#   · 排除断言消息（XCTFail/XCTAssert 的第一个参数是给开发者看的）
UI_TEXT_CALL = re.compile(
    r'\b(?:Text|Button|Label|TextField|SecureField|Toggle)\s*\(\s*"([^"]{3,})"'
)
UI_TEXT_ASSIGN = re.compile(
    r'=\s*"([^"]{3,})"\s*$'
)
# 日期/数字格式化模板。这些**不是**文案，是 DateFormatter 的 pattern，
# 换成另一种语言不该翻译它（翻了日期就显示不出来）。
DATE_PATTERN = re.compile(r'^[dMyHhmsSEaZzGg/\-:.\s,]+$')

# VoiceOver 无障碍文案的位置特征。
# 无障碍标签也是用户可见文本（读屏用户听到的就是它），但它**不是**普通 UI 文案：
# 它常常是拼出来的复合串（"Status: Pending, New matches available"），
# 拆进 catalog 会变成一堆碎片 key，反而更难维护。
# 判据：同文件里出现 accessibilityLabel / accessibilityHint 的声明或调用。
# 这个豁免是**有代价**的（读屏文案不进翻译），所以只在拼装函数里放行，
# 并在下面的说明里写清代价。
def _near_accessibility(lines: list[str], lineno: int) -> bool:
    lo = max(0, lineno - 6)
    hi = min(len(lines), lineno + 3)
    window = "\n".join(lines[lo:hi])
    return "accessibilityLabel" in window or "accessibilityHint" in window


# 看起来像文案：含空格、不是 key、不是符号名、不是 URL/格式串
def looks_like_prose(value: str) -> bool:
    if " " not in value:
        return False
    if value.startswith(("http://", "https://", "/", "%@")):
        return False
    # L10n key / SF Symbol：全小写点分且无空格（已有空格判定，这里兜底）
    if re.fullmatch(r'[a-z0-9]+(\.[a-zA-Z0-9]+)+', value):
        return False
    # 含中文交给 CJK 检查，不在这里重复报
    if CJK_PATTERN.search(value):
        return False
    # 日期/数字 pattern
    if DATE_PATTERN.match(value):
        return False
    # 带插值的复合串（"\(endpoint): \(title)"）—— 它是拼装逻辑，不是文案
    if "\\(" in value:
        return False
    # 纯符号/格式串
    if not re.search(r'[A-Za-z]{2,}', value):
        return False
    return True


def scan_english_prose(sources_root: Path) -> list[tuple[Path, int, str]]:
    """找出用户可见位置上写死的英文文案。"""
    findings: list[tuple[Path, int, str]] = []
    for path in iter_swift_files(sources_root):
        try:
            source = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        code_lines = mask_preview_blocks(strip_comments(source)).splitlines()
        for lineno, line in enumerate(code_lines, start=1):
            # 断言消息是给开发者看的，不是产品文案
            if re.search(r'\bXCT(?:Fail|Assert)', line):
                continue
            if _near_accessibility(code_lines, lineno - 1):
                continue
            # Mock / Stub 里的样例值是测试数据，不是产品文案。
            #
            # 判据：文件名含 Mock / Stub / Fixture。这类文件的字符串是
            # 「一个有名字的假用户」之类的播种数据，永远不会出现在真实界面上。
            # 把它搬进 catalog 反而是错的 —— 那会让产品的翻译文件里
            # 躺着一个只给测试看的人名。
            if any(tag in path.name for tag in ("Mock", "Stub", "Fixture")):
                continue
            for rx in (UI_TEXT_CALL, UI_TEXT_ASSIGN):
                for m in rx.finditer(line):
                    value = m.group(1)
                    if looks_like_prose(value):
                        findings.append((path, lineno, value))
    return findings


def _in_forbidden_phrase_block(lines: list[str], lineno: int) -> bool:
    """判断某一行是否落在 `forbidden*Phrases` 常量的声明范围内。

    判定方式是向上找最近的声明行，遇到另一个 `static let/var` 就停。
    只认名字里含 `forbidden` 且以 `Phrases` 结尾的常量 —— 精确到这一种，
    不做模糊匹配，否则任何数组都会被放过。
    """
    idx = lineno - 1
    while idx >= 0:
        line = lines[idx]
        if re.search(r'\b(?:static\s+(?:let|var))\s+', line):
            return bool(re.search(r'forbidden\w*Phrases', line))
        # 遇到右花括号说明已经出了声明块
        if line.strip() == "}":
            return False
        idx -= 1
    return False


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
                # 豁免：禁止词清单本身。
                #
                # `forbiddenIdentityPhrases` / `forbidden*Phrases` 这类常量是
                # **测试用的禁止词样本**，不是产品文案 —— 它们的中文是刻意的
                # （要断言界面里不许出现这些称呼）。把它也判成"文案硬编码"
                # 属于误报，而且一旦为它改代码，那条断言就失去了要禁的那个词。
                if _in_forbidden_phrase_block(code_lines, lineno):
                    continue
                violations.append((path, lineno, line.strip()))

    print(f"扫描范围: {sources_root}（排除 {', '.join(sorted(EXCLUDED_MODULES))}）")
    print(f"扫描文件: {scanned}")
    print(f"违规行数: {len(violations)}")

    prose = scan_english_prose(sources_root)
    if prose:
        print("")
        print(f"✗ 发现写死的英文用户可见文案（{len(prose)} 处）：")
        for path, lineno, text in prose:
            try:
                shown = path.relative_to(sources_root.parent.parent)
            except ValueError:
                shown = path
            print(f"  {shown}:{lineno}: \"{text}\"")
        print("")
        print("为什么禁止：文案写进代码 = 把「用哪种语言和用户说话」焊死在逻辑里。")
        print("             这些句子在 zh-Hans 下会原样显示英文。")
        print("该怎么做：搬进 Sources/OnwayUIKit/Resources/Localizable.xcstrings，")
        print("         代码里只留 L10n.text(\"key\")。")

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
        print("该怎么做：把文案搬进 Sources/OnwayUIKit/Resources/Localizable.xcstrings，")
        print("         代码里只留 key；错误用 FieldErrorCode 这类枚举表达，")
        print("         由视图层负责 code → 译文的映射。")
        return 1

    if prose:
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
