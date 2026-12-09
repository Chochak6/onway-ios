#!/usr/bin/env python3
"""检查本地化 import 不变量：凡引用 L10n 的文件，必须自己 import。

## 为什么要有这条

`OnwayUIKit.L10n` 是「code → 文案」的唯一入口（2026-12-09 架构收敛后，原
独立本地化 target 已并入 OnwayUIKit）。为了让某些文件不 import 也能编译，
曾经有人在 `AuthValidation.swift` 里放过一个 `internal enum L10n` 转发别名——
那东西会被下一个子 Agent 当惯例复制。

别名删掉之后，需要一条能长期守住「不许再长出第二份入口」的检查。

## 这条为什么不写成「有 N 个文件 import」

因为**数量能凑**。给一个根本不用的文件加一行 import 就能满足。
不变量不能凑：引用了就必须 import，没引用就不该 import。

## 两个必需的自保措施

1. **剥注释再判**
   否则 `// 由视图层用 L10n.text(_:) 解析` 这种说明性注释会让
   「没 import 但看起来在用」的文件误报。

2. **检查对象数必须 > 0**
   这是最容易被忽略的一类恒真：如果 glob 写错、目录改名、或者
   `--filter` 匹配不到任何文件，扫描集为空，一切检查都会 pass。
   「0 个文件被检查」和「0 个文件违规」在输出上一样，但意义完全相反。

退出码 0 = 通过，1 = 有违规。
"""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Sources"

# 收敛后有两种合法形态：
#   · 文件在 OnwayUIKit 内部 —— 同模块，无需 import（本脚本按目录豁免）
#   · 文件在其他 target —— 必须 import OnwayUIKit
IMPORT = "import OnwayUIKit"
IN_MODULE_PREFIX = "Sources/OnwayUIKit/"
USAGE = re.compile(r"\bL10n\.")


def strip_comments(text: str) -> str:
    """去掉 // 行注释与 /* */ 块注释，保留其余内容。"""
    # 块注释（非贪婪，跨行）
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    lines = []
    for line in text.splitlines():
        # 行注释：从第一个不在字符串里的 // 处截断。
        # 简化处理——遇到引号就切换状态，避免把 "https://x" 截断。
        in_str = False
        cut = len(line)
        i = 0
        while i < len(line) - 1:
            ch = line[i]
            if ch == '"':
                in_str = not in_str
            elif not in_str and line[i] == "/" and line[i + 1] == "/":
                cut = i
                break
            i += 1
        lines.append(line[:cut])
    return "\n".join(lines)


def main() -> int:
    if not SOURCES.is_dir():
        print(f"✗ 扫描目录不存在：{SOURCES}")
        return 1

    files = sorted(SOURCES.rglob("*.swift"))
    if not files:
        print(f"✗ {SOURCES} 下没有任何 swift 文件 —— 扫描集为空，检查无意义")
        return 1

    violations = []
    checked = 0

    for f in files:
        code = strip_comments(f.read_text(encoding="utf-8"))
        if not USAGE.search(code):
            continue
        checked += 1
        rel = f.relative_to(ROOT).as_posix()
        if rel.startswith(IN_MODULE_PREFIX):
            continue   # 同模块，不需要 import
        if IMPORT not in code:
            violations.append(rel)

    # 自保：一个引用点都没扫到，说明检查可能失效了
    if checked == 0:
        print(f"✗ 扫了 {len(files)} 个文件，没有任何一处引用 L10n.")
        print("  这不正常 —— 要么实现被删了，要么正则失效。空扫描不算通过。")
        return 1

    print(f"扫描文件: {len(files)}")
    print(f"引用 L10n 的文件: {checked}")

    if violations:
        print(f"\n✗ {len(violations)} 个文件引用了 L10n 但没有 {IMPORT!r}（且不在 OnwayUIKit 内）：")
        for v in violations:
            print(f"  {v}")
        print("\n该怎么做：给该文件加一行 import；如果它其实不该用 L10n，")
        print("          说明呈现逻辑放错了层 —— 字段错误的呈现统一走 FieldErrorText。")
        return 1

    print(f"✓ {checked} 个文件全部自带 import，无违规")
    return 0


if __name__ == "__main__":
    sys.exit(main())
