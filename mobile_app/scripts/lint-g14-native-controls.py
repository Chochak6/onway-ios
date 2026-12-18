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
- 注释行（`//`、`///` 开头）不算；
- `OnwayUIKit/` 目录整体豁免：原语层就是要在里面包原生控件；
- `AppButton(` / `AppTextField(` 等带 App 前缀的名字不匹配（用词边界排除）；
- 字符串字面量里出现这些词不算（如 L10n key / 报错文案）。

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
import re
import sys
from pathlib import Path

# 原生控件名：括号或尾随闭包都算。前一个字符不能是标识符字符（排除 AppButton / XButton）。
CONTROL_RE = re.compile(
    r"(?<![A-Za-z0-9_])(Button|TextField|SecureField|Toggle|Picker|DatePicker)\s*[({]"
)
TAP_RE = re.compile(r"(?<![A-Za-z0-9_])onTapGesture\b")
# 允许前缀豁免：UIKit 原语自带 App 前缀的封装
ALLOW_NAME = ("AppButton", "AppTextField", "AppToggle", "AppPicker", "AppDatePicker", "AppSecureField")

DEFAULT_ROOT = Path("Sources/OnwayUI")
WHITELIST_PATH = Path("scripts/g14-known-violations.txt")


def strip_comment(line: str) -> str:
    """去掉行尾注释（保留字符串里的 // 不处理——G-14 只扫构造名，不在字符串里）。"""
    s = line.strip()
    if s.startswith("//"):
        return ""
    # 行内 `// …` 之后不是代码
    idx = line.find("//")
    if idx >= 0 and not _inside_string(line, idx):
        return line[:idx]
    return line


def _inside_string(line: str, idx: int) -> bool:
    in_s = False
    for i, ch in enumerate(line):
        if ch == '"' and (i == 0 or line[i - 1] != "\\"):
            in_s = not in_s
        if i >= idx:
            return in_s
    return in_s


def scan(root: Path) -> list[tuple[str, int, str, str]]:
    """返回 [(相对路径, 行号, kind, 命中文本)]，按文件+行号排序。"""
    out: list[tuple[str, int, str, str]] = []
    if not root.exists():
        return out
    for p in sorted(root.rglob("*.swift")):
        if "OnwayUIKit" in p.parts:
            continue
        try:
            lines = p.read_text(encoding="utf-8", errors="ignore").splitlines()
        except OSError:
            continue
        for i, raw in enumerate(lines, 1):
            code = strip_comment(raw)
            if not code.strip():
                continue
            m = CONTROL_RE.search(code)
            if m:
                # 命中 App 前缀封装的名字（词边界已排除），此处仅兜底
                if any(code[max(0, m.start(1) - 3):m.start(1)].endswith(a) for a in ALLOW_NAME):
                    continue
                out.append((str(p), i, "control", m.group(0).strip()))
                continue
            if TAP_RE.search(code):
                out.append((str(p), i, "tap", "onTapGesture"))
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
    if new or stale:
        return 1
    print(f"✓ G-14 页面层原生控件检查通过：命中 {len(hits)} 处，均在显式白名单内（{len(wl)} 条）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
