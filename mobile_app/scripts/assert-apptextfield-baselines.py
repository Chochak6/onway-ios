#!/usr/bin/env python3
"""G-AppTextField：离屏渲染「黄条 + 禁止符」断言

背景：AppTextField 在 ImageRenderer 离屏渲染下退化成「亮黄条 + 红色禁止符」，
placeholder / 输入文字 / 光标 / 错误态 / 禁用态 全部不参与像素比对。
结果：含该组件的 20 张基线恒绿 —— 改输入框任何可见行为都不会变红。

本脚本断言：下列 20 张基线里，**不得存在宽度 ≥100px 的黄色横条**。

判据为什么是几何而不是颜色：
  这两个颜色并非本缺陷独有，全库另有 6 张合法使用者：
    - AppToggle_{on,off}.png       黄 54×24、AppToggle_default_dark.png 84×56（开关轨道）
    - LoadingIndicator_{all_dark,centered}.png / CandidateCard_loading.png  32×32 圆形标记
  只按「出现 #FFCC00」判定会误伤这 6 张。黄条的几何特征是「细长横条」：
  受影响图的黄块宽度 139–302px，合法用途最宽只有 84px。故以宽度 100px 为分界。

用法：
  python3 assert-apptextfield-baselines.py [--snapshots DIR]
  退出码 0 = 全部干净（修好后应为此）；1 = 仍有黄条（修复前现状）
"""
from __future__ import annotations

import argparse
import os
import sys

import numpy as np
from PIL import Image

# ── 特征色（实测自 SendPlaceContent_default.png 的像素统计）────────────────
YELLOW = (255, 204, 0)   # #FFCC00  黄条本体，单张最多 24952 px
RED = (255, 56, 60)      # #FF3A3C  禁止符描边/斜杠
TOL = 6                  # 允许 ±6 的抗锯齿偏差

# ── 判据 —— 见文件头：宽度分界是关键，其余为噪声地板 ──────────────────────
BAR_MIN_WIDTH = 100      # 合法用途最宽 84px（AppToggle_default_dark）
BAR_MIN_PIXELS = 200     # 合法用途最少 634px（32×32 圆形），地板取中间偏下

# ── 受影响的 20 张基线（20 个 png；同场景的 _dark 变体单独列出）─────────────
AFFECTED = [
    "AppTextField_default.png",
    "AppTextField_default_dark.png",
    "AppTextField_error.png",
    "CarryCapacityContent_default.png",
    "CarryCapacityContent_default_dark.png",
    "CarryRouteContent_empty.png",
    "CarryRouteContent_filled.png",
    "CarryRouteContent_filled_dark.png",
    "LoginContent_default.png",
    "LoginContent_default_dark.png",
    "LoginStepContent_email.png",
    "LoginStepContent_password.png",
    "RegisterContent_default.png",
    "RegisterContent_default_dark.png",
    "SendParcelContent_default.png",
    "SendParcelContent_default_dark.png",
    "SendPlaceContent_default.png",
    "SendPlaceContent_default_dark.png",
    "SendTimeContent_default.png",
    "SendTimeContent_default_dark.png",
]
EXPECTED_COUNT = 20


def scan(path: str) -> dict:
    """返回该图的黄色横条几何量。"""
    arr = np.asarray(Image.open(path).convert("RGB")).astype(np.int16)
    ymask = (
        (np.abs(arr[:, :, 0] - YELLOW[0]) <= TOL)
        & (np.abs(arr[:, :, 1] - YELLOW[1]) <= TOL)
        & (np.abs(arr[:, :, 2] - YELLOW[2]) <= TOL)
    )
    rmask = (
        (np.abs(arr[:, :, 0] - RED[0]) <= 8)
        & (arr[:, :, 1] <= 80)
        & (np.abs(arr[:, :, 2] - RED[2]) <= 20)
    )
    yellow_px = int(ymask.sum())
    red_px = int(rmask.sum())

    width = height = 0
    if yellow_px:
        ys, xs = np.where(ymask)
        width = int(xs.max() - xs.min() + 1)
        height = int(ys.max() - ys.min() + 1)

    degraded = yellow_px >= BAR_MIN_PIXELS and width >= BAR_MIN_WIDTH
    return {
        "yellow": yellow_px,
        "red": red_px,
        "width": width,
        "height": height,
        "degraded": degraded,
    }


def find_snapshots() -> str:
    """从脚本位置向上找基线目录，兼容脚本放在 .tmp/ 或 scripts/ 两种位置。"""
    cur = os.path.dirname(os.path.abspath(__file__))
    rel = os.path.join("Tests", "OnwayUIKitTests", "__Snapshots__")
    for _ in range(6):
        for base in (os.path.join(cur, "mobile_app"), cur):
            cand = os.path.join(base, rel)
            if os.path.isdir(cand):
                return cand
        parent = os.path.dirname(cur)
        if parent == cur:
            break
        cur = parent
    return rel


def main() -> int:
    default_dir = find_snapshots()
    ap = argparse.ArgumentParser()
    ap.add_argument("--snapshots", default=default_dir)
    args = ap.parse_args()

    if len(AFFECTED) != EXPECTED_COUNT:
        print(f"✗ 清单自检失败：期望 {EXPECTED_COUNT} 项，实际 {len(AFFECTED)} 项")
        return 2

    missing = [f for f in AFFECTED if not os.path.exists(os.path.join(args.snapshots, f))]
    if missing:
        print("✗ 清单自检失败：以下基线不存在（改名了？清单需要同步）")
        for f in missing:
            print(f"    {f}")
        return 2

    bad: list[str] = []
    print(f"{'baseline':46} {'yellow':>7} {'w':>4} {'h':>4} {'red':>5}  判定")
    print("-" * 84)
    for name in AFFECTED:
        r = scan(os.path.join(args.snapshots, name))
        verdict = "✗ 黄条" if r["degraded"] else "✓ 干净"
        if r["degraded"]:
            bad.append(name)
        print(
            f"{name:46} {r['yellow']:7d} {r['width']:4d} {r['height']:4d} "
            f"{r['red']:5d}  {verdict}"
        )

    print("-" * 84)
    print(f"扫描 {len(AFFECTED)} 张 · 仍有黄条 {len(bad)} 张 · 干净 {len(AFFECTED) - len(bad)} 张")
    if bad:
        print("\n✗ 断言失败：这些基线的输入框仍是黄条，改输入框不会变红。")
        return 1
    print("\n✓ 断言通过：20 张基线里已无「细长黄条」，输入区重新参与像素比对。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
