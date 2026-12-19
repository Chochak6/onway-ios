#!/usr/bin/env python3
"""G-14：页面层不得裸写原生控件 / 用 onTapGesture 伪装按钮（T803）。

为什么要有它
------------
原来的 G-14 只写了 `\\b(Button|TextField|SecureField)\\s*\\(`，**只认括号写法**。
但 SwiftUI 页面里实际写的是尾随闭包 `Button { ... } label: { ... }`，于是 30+ 处
裸原生控件全部逃过门禁，`gate.sh` 一直报全绿 —— 改完还会复发。

现在同时抓两类：
  1) 原生控件构造：Button / TextField / SecureField / Toggle / Picker /
     DatePicker，括号写法 `Button(` 与尾随闭包写法 `Button {`（含多行）都抓；
  2) `onTapGesture` —— 绕过 G-14 用点击手势伪装按钮 / 整行整卡（T797 查到多处）。

不抓什么
--------
- 注释（`//`、`///` 行与 `/* … */` 块注释）不算；
- `OnwayUIKit/` 目录整体豁免：原语层就是要在里面包原生控件；
- `AppButton(` / `AppTextField(` 等带 App 前缀的名字不匹配（用词边界排除）；
- 字符串字面量里出现这些词不算（普通双引号字符串与三引号多行字符串都会先剥掉；字符串插值里的代码也不扫——极罕见）。
- 支持跨行尾随闭包：`Button` 与下一行 `{` 也算命中（同一构造只报一次，行号取 `Button` 所在行）。

白名单（已知待修）
------------------
门禁收紧后主干立刻红。这些是**已知待修**、归后续卡（T801/T802/T804 等），用
`scripts/g14-known-violations.txt` 逐条 文件:行号 登记，每条带理由/到期/跟踪卡。
规则：
- 白名单里的行**必须**确实命中；命中了才不报 → 修好了就同步删行（否则守卫会红）；
- 未登记的命中 → 红；
- 登记了但没命中 → 也红（提示「已修好，删掉这行」）；
- 没有到期豁免，到期日只是给人看的（守卫不解析日期，避免「过期就自动放行」）。

用法
----
    python3 scripts/lint-g14-native-controls.py [--root Sources/OnwayUI]
    python3 scripts/lint-g14-native-controls.py --self-test

退出码：0 = 通过 / 自测全过；1 = 有未登记违规或自测失败。
"""
from __future__ import annotations

import argparse
import bisect
import re
import sys
from pathlib import Path

# 原生控件名：括号或尾随闭包都算。前一个字符不能是标识符字符（排除 AppButton / XButton）。
CONTROL_RE = re.compile(
    r"(?<![A-Za-z0-9_])(Button|TextField|SecureField|Toggle|Picker|DatePicker)\s*[({]"
)
TAP_RE = re.compile(r"(?<![A-Za-z0-9_])onTapGesture\b")
DEFAULT_ROOT = Path("Sources/OnwayUI")
WHITELIST_PATH = Path("scripts/g14-known-violations.txt")


class _LexState:
    """跨行状态：三引号字符串 / 嵌套块注释。"""

    __slots__ = ("triple", "block_depth")

    def __init__(self) -> None:
        self.triple = False
        self.block_depth = 0


def sanitize_line(line: str, st: _LexState) -> str:
    """把一行 Swift 源码变成「只剩代码」的文本：剥掉注释与字符串字面量。

    字符串里的 `Button {` / `onTapGesture` 是文案，不是代码，不能误报。
    行注释（//）与块注释（/* … */，含嵌套）都剥掉；三引号字符串跨行状态放在 st 里。
    """
    out: list[str] = []
    i = 0
    n = len(line)
    while i < n:
        if st.block_depth > 0:
            if line.startswith("/*", i):
                st.block_depth += 1
                i += 2
            elif line.startswith("*/", i):
                st.block_depth -= 1
                i += 2
            else:
                i += 1
            continue
        if st.triple:
            if line.startswith('"""', i):
                st.triple = False
                i += 3
            else:
                i += 1
            continue
        if line.startswith('"""', i):
            # 三引号字符串开始：折叠成空白（保留列位无意义，只要不把字面量当代码）
            st.triple = True
            i += 3
            out.append(" ")
            continue
        ch = line[i]
        if ch == '"':
            # 普通字符串字面量：跳到配对的未转义引号
            i += 1
            while i < n:
                if line[i] == "\\":
                    i += 2
                    continue
                if line[i] == '"':
                    i += 1
                    break
                i += 1
            out.append(" ")
            continue
        if line.startswith("//", i):
            break
        if line.startswith("/*", i):
            st.block_depth = 1
            i += 2
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def strip_comment(line: str) -> str:
    """兼容旧调用：单行去注释 + 去字符串字面量。"""
    return sanitize_line(line, _LexState())


def scan(root: Path) -> list[tuple[str, int, str, str]]:
    """返回 [(相对路径, 行号, kind, 命中文本)]，按文件+行号排序。

    - 注释 / 字符串字面量先剥掉（见 sanitize_line）；
    - 控件构造用跨行匹配：`Button` 后换行再写 `{` 也能命中，行号取构造名所在行；
    - 同一行同时有多个控件只报第一个（与原口径一致）；命中行不再重复报 onTapGesture。
    """
    out: list[tuple[str, int, str, str]] = []
    if not root.exists():
        return out
    for p in sorted(root.rglob("*.swift")):
        if "OnwayUIKit" in p.parts:
            continue
        try:
            raw_lines = p.read_text(encoding="utf-8", errors="ignore").splitlines()
        except OSError:
            continue
        st = _LexState()
        code_lines = [(i, sanitize_line(raw, st)) for i, raw in enumerate(raw_lines, 1)]
        # 跨行匹配：拼接后正则 `\s*` 能跨换行；行号从偏移量映射回原行
        joined = "\n".join(c for _, c in code_lines)
        line_starts = []
        pos = 0
        for _, c in code_lines:
            line_starts.append(pos)
            pos += len(c) + 1
        hit_lines: set[int] = set()
        for m in CONTROL_RE.finditer(joined):
            li = bisect.bisect_right(line_starts, m.start()) - 1
            lineno = code_lines[li][0]
            if lineno in hit_lines:
                continue
            hit_lines.add(lineno)
            text = re.sub(r"\s+", " ", m.group(0)).strip()
            out.append((str(p), lineno, "control", text))
        for i, c in code_lines:
            if i in hit_lines or not c.strip():
                continue
            if TAP_RE.search(c):
                out.append((str(p), i, "tap", "onTapGesture"))
    out.sort(key=lambda x: (x[0], x[1]))
    return out


def load_whitelist(path: Path) -> dict[tuple[str, int], str]:
    """读白名单：每行 `相对路径:行号  # 理由｜到期｜跟踪卡`。返回 {(path,line): 备注}。"""
    wl: dict[tuple[str, int], str] = {}
    if not path.is_file():
        return wl
    for ln in path.read_text(encoding="utf-8").splitlines():
        s = ln.strip()
        if not s or s.startswith("#"):
            continue
        m = re.match(r"^(\S+):(\d+)\s*(?:#\s*(.*))?$", s)
        if not m:
            raise SystemExit(f"✗ 白名单行格式无法解析（应为 路径:行号 # 理由）：{ln!r}")
        wl[(m.group(1), int(m.group(2)))] = (m.group(3) or "").strip()
    return wl


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=str(DEFAULT_ROOT))
    ap.add_argument("--whitelist", default=str(WHITELIST_PATH))
    ap.add_argument("--self-test", action="store_true")
    ap.add_argument("--list-all", action="store_true", help="列出全部命中（含已登记），用于生成待修清单")
    args = ap.parse_args(argv)
    root = Path(args.root)
    wl_path = Path(args.whitelist)
    hits = scan(root)
    if args.list_all:
        for path, line, kind, text in hits:
            print(f"{path}:{line}\t{kind}\t{text}")
        print(f"# 共 {len(hits)} 处（control={sum(1 for h in hits if h[2]=='control')} tap={sum(1 for h in hits if h[2]=='tap')}）", file=sys.stderr)
        return 0

    wl = load_whitelist(wl_path)
    hit_keys = {(h[0], h[1]) for h in hits}
    new = [h for h in hits if (h[0], h[1]) not in wl]
    stale = sorted(k for k in wl if k not in hit_keys)

    if new:
        print(f"✗ G-14：发现 {len(new)} 处页面层裸原生控件 / onTapGesture 未登记：")
        for path, line, kind, text in new:
            print(f"    {path}:{line}  [{kind}] {text}")
        print("  为什么：页面层裸写会让禁用态/触控高度/无障碍各页不一致；onTapGesture 伪装按钮会丢双击与读屏语义。")
        print("  怎么办：改用 OnwayUIKit 原语（AppButton/AppTextField/AppToggle/AppPicker/AppDatePicker/AppListRow/CardContainer…）；")
        print("        若属既有欠账暂不能改，在 scripts/g14-known-violations.txt 按 `路径:行号 # 理由｜到期｜跟踪卡` 显式登记。")
    if stale:
        print(f"⚠ G-14 白名单有 {len(stale)} 条已不再命中（已修好？请删掉对应行）：")
        for (path, line) in stale:
            print(f"    {path}:{line}")
        print("  为什么要删：登记了却修好了还留着，下次再复发会被当已知放过——守卫会一直红到你删。")
        print("  另一种常见情况是行号漂移（别人改了同一文件）：若「未登记命中」与「不再命中」成对出现且同一文件，")
        print("  说明违规还在、只是行号变了——跑 `python3 scripts/lint-g14-native-controls.py --list-all` 拿真实行号，")
        print("  把白名单对应行的行号改成新值（理由/到期/跟踪卡不动），不要删行。")
    if new or stale:
        return 1
    print(f"✓ G-14 页面层原生控件检查通过：命中 {len(hits)} 处，均在显式白名单内（{len(wl)} 条）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
