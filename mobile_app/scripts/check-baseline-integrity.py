#!/usr/bin/env python3
"""G-快照完整性：基线文件与测试声明必须对得上，且不允许「两张内容完全相同」

为什么有这条（2026-12-12，从「注释说过头」的审计里长出来的）
================================================================
审计 `Tests/OnwayUIKitTests/SnapshotCoverageTests.swift` 各段 `MARK:` 的覆盖声明时发现：

  AppToggle 段（L195）写「这三张基线钉住 label 文案、**开/关两种数据态**下的布局与深色 token」，
  但 `AppToggle_on.png` 与 `AppToggle_off.png` 的 SHA-256 完全相同 ——
  两个场景只有 `isOn` 参数不同，而系统 Toggle 在 ImageRenderer 下不渲染，
  所以两种「数据态」产出的是同一张图。**开/关的视觉从来没有被拍过。**

这类问题的共同形态是：**基线存在、测试通过、注释声称覆盖，但那个状态在像素上不存在。**
它比门禁漏洞更隐蔽 —— 门禁漏洞至少会让门禁红，而一张内容重复的基线永远绿。

本脚本把可机器判定的部分抽出来，做成三条硬检查：

  1. 重复基线：任意两张 .png 内容完全相同 → 至少一张是白挂的
     （同一个组件两个不同状态拍出同一张图，说明那个状态没被渲染）
  2. 孤儿基线：某个 .png 没有任何测试引用 → 图在，但没人拿它比对
  3. 缺基线：测试声明了 name 但没有对应文件 → 测试会红（应当已在 CI 拦住，这里兜底）

用法
----
  python3 check-baseline-integrity.py            # 检查，不合格 exit 1
  python3 check-baseline-integrity.py --verbose  # 附带全部统计

退出码：0 通过 / 1 不合格 / 2 环境问题
"""
from __future__ import annotations

import argparse
import glob
import hashlib
import os
import re
import sys

# 已知死资产：已被仓库自己标注为「死资产」的基线。
# `Tests/OnwayUITests/HomeSegmentSnapshotTests.swift:58` 原文：
#   「那两张旧 PNG 是死资产（`HomeContent_default.png` / `_default_dark.png`）」
# 它们不产生失败（有据可查），但计入报告，避免被遗忘。
KNOWN_DEAD = {
    "HomeContent_default.png",
    "HomeContent_default_dark.png",
}


def repo_root() -> str:
    cur = os.path.dirname(os.path.abspath(__file__))
    for _ in range(6):
        if os.path.isdir(os.path.join(cur, "mobile_app")):
            return os.path.join(cur, "mobile_app")
        parent = os.path.dirname(cur)
        if parent == cur:
            break
        cur = parent
    return os.getcwd()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()

    root = repo_root()
    tests_dir = os.path.join(root, "Tests")
    if not os.path.isdir(tests_dir):
        print(f"✗ 找不到测试目录: {tests_dir}", file=sys.stderr)
        return 2

    # ── 收集：测试声明的基线名 ────────────────────────────────────────────
    declared: set[str] = set()
    for f in glob.glob(os.path.join(tests_dir, "**", "*.swift"), recursive=True):
        try:
            txt = open(f, encoding="utf-8").read()
        except OSError:
            continue
        for m in re.finditer(r'name:\s*"([^"]+)"', txt):
            declared.add(m.group(1))

    # ── 收集：实际基线文件 ────────────────────────────────────────────────
    snap_dirs = set(
        os.path.dirname(p)
        for p in glob.glob(os.path.join(tests_dir, "**", "__Snapshots__", "*.png"), recursive=True)
    )
    files: list[str] = []
    for d in snap_dirs:
        files.extend(sorted(glob.glob(os.path.join(d, "*.png"))))
    if not files:
        print("✗ 没有找到任何基线 png", file=sys.stderr)
        return 2

    names = {os.path.basename(p)[:-4]: p for p in files}
    problems: list[str] = []

    # ── 检查 1：重复基线 ─────────────────────────────────────────────────
    by_hash: dict[str, list[str]] = {}
    for p in files:
        h = hashlib.sha256(open(p, "rb").read()).hexdigest()
        by_hash.setdefault(h, []).append(os.path.basename(p))
    dups = {h: v for h, v in by_hash.items() if len(v) > 1}
    for h, group in dups.items():
        problems.append(
            "重复基线（内容完全相同）: "
            + " == ".join(group)
            + f"  [{h[:12]}…]\n"
            + "      → 两个状态产出同一张图，说明至少有一个状态没被真正渲染。\n"
            + "      → 要么补成能区分的渲染方式，要么合并成一张并在注释里说明「该状态不可拍」。"
        )

    # ── 检查 2：孤儿基线 ─────────────────────────────────────────────────
    orphans = sorted(set(names) - declared)
    dead = [n for n in orphans if n + ".png" in KNOWN_DEAD]
    real_orphans = [n for n in orphans if n not in dead]
    for n in real_orphans:
        problems.append(
            f"孤儿基线: {n}.png —— 没有任何测试引用它\n"
            "      → 图在库里，但没人拿它比对；它不看守任何东西，只让人以为被看守着。"
        )

    # ── 检查 3：声明了但没有文件 ─────────────────────────────────────────
    missing = sorted(declared - set(names))
    for n in missing:
        problems.append(f"缺基线文件: {n}（测试会直接失败）")

    # ── 报告 ─────────────────────────────────────────────────────────────
    print(f"基线 png {len(files)} 张 · 不同内容 {len(by_hash)} 种 · 测试声明 {len(declared)} 个")
    if args.verbose:
        print(f"  快照目录: {', '.join(sorted(snap_dirs))}")
        print(f"  已知死资产（不判失败）: {len(dead)} 张" + (f" → {', '.join(sorted(dead))}" if dead else ""))
    print()

    if dead:
        print(f"ℹ 已知死资产 {len(dead)} 张（仓库自己标注过，建议清掉）:")
        for n in sorted(dead):
            print(f"    - {n}.png")
        print()

    if problems:
        print(f"✗ 发现 {len(problems)} 处问题:\n")
        for i, p in enumerate(problems, 1):
            print(f"  {i}. {p}\n")
        return 1

    print("✓ 基线完整性通过：无重复内容、无孤儿、无缺失")
    return 0


if __name__ == "__main__":
    sys.exit(main())
