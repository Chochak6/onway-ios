#!/bin/bash
# 键盘验证：真机/模拟器上把输入框点出来，截图证明布局没坏
#
# 为什么必须有这个脚本（不是「有空再做」）
# ──────────────────────────────────────────────────────────────────────────
# 「键盘弹出时布局会不会坏」离屏快照**拍不到** —— ImageRenderer 里没有真实键盘，
# safeAreaPadding 效果为 0。本项目已经为此返工两次（T159/T162）。
#
# 所以这一类缺陷只有一条可靠的发现途径：把页面真的跑起来、真的把键盘叫出来、
# 真的截一张图。这个脚本就是那条路。
#
# 用法：
#   ./scripts/verify-keyboard.sh <页面名>
#   ./scripts/verify-keyboard.sh login
#
# 输出：/tmp/onway-kb/<页面名>-keyboard.png
set -uo pipefail

MOBILE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$MOBILE_ROOT"

PAGE="${1:-}"
if [ -z "$PAGE" ]; then
  echo "✗ 缺页面名"
  echo "  用法：./scripts/verify-keyboard.sh <login|register|parcel|carry-route>"
  exit 2
fi

# 模拟器：优先 iPhone 17 Pro（iOS 27），没有就取第一个可用 iPhone
DEVICE="${ONWAY_SIM_ID:-}"
if [ -z "$DEVICE" ]; then
  DEVICE=$(xcrun simctl list devices available \
    | grep -E "iPhone 17 Pro \(" | head -1 \
    | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
fi
if [ -z "$DEVICE" ]; then
  echo "✗ 找不到可用 iPhone 模拟器"
  exit 3
fi

BUNDLE="com.onway.app"
OUT_DIR="/tmp/onway-kb"
mkdir -p "$OUT_DIR"

echo "=== 键盘验证：$PAGE ==="
echo "模拟器 $DEVICE"
echo "输出 $OUT_DIR/$PAGE-keyboard.png"
echo ""

# ── 构建 ──
# 用独立 derivedDataPath：与别人的构建互不干扰
DERIVED="/tmp/onway-kb-dd-$PAGE"
echo "[1/5] 构建…"
if ! xcodebuild -project OnwayApp/OnwayApp.xcodeproj -scheme OnwayApp \
      -destination "platform=iOS Simulator,id=$DEVICE" \
      -derivedDataPath "$DERIVED" \
      build 2>&1 | tail -3 | grep -q "BUILD SUCCEEDED"; then
  echo "✗ 构建失败。跑完整输出看原因："
  echo "    xcodebuild -project OnwayApp/OnwayApp.xcodeproj -scheme OnwayApp -destination 'platform=iOS Simulator,id=$DEVICE' -derivedDataPath $DERIVED build"
  exit 4
fi

APP_PATH="$DERIVED/Build/Products/Debug-iphonesimulator/OnwayApp.app"
if [ ! -d "$APP_PATH" ]; then
  echo "✗ 找不到产物 $APP_PATH"
  exit 5
fi

# ── 启动干净实例 ──
echo "[2/5] 启动…"
xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null || true
xcrun simctl uninstall "$DEVICE" "$BUNDLE" 2>/dev/null || true
xcrun simctl install "$DEVICE" "$APP_PATH" || exit 6
xcrun simctl launch "$DEVICE" "$BUNDLE" || exit 7
sleep 3

# ── 截图：键盘未弹出 ──
echo "[3/5] 截图（键盘未弹出）…"
xcrun simctl io "$DEVICE" screenshot "$OUT_DIR/$PAGE-idle.png" 2>/dev/null

# ── 点输入框弹键盘 ──
#
# 这里**不写死坐标**。不同页面、不同机型输入框位置都不同，
# 写死坐标的验证脚本第二次就会点到别的地方去，然后「验证通过」。
# 所以改成要求人手动点一次 —— 脚本只负责把它拍下来。
echo "[4/5] 请在模拟器里点击一个输入框，让键盘弹出。"
echo "      完成后按回车继续（最多等 60 秒）…"
read -t 60 -r _ || true
sleep 1

# ── 截图：键盘已弹出 ──
echo "[5/5] 截图（键盘已弹出）…"
xcrun simctl io "$DEVICE" screenshot "$OUT_DIR/$PAGE-keyboard.png" 2>/dev/null

if [ ! -f "$OUT_DIR/$PAGE-keyboard.png" ]; then
  echo "✗ 截图失败"
  exit 8
fi

echo ""
echo "✓ 两张截图："
echo "   $OUT_DIR/$PAGE-idle.png      （键盘未弹出）"
echo "   $OUT_DIR/$PAGE-keyboard.png  （键盘已弹出）"
echo ""
echo "下一步：人眼对比这两张，确认"
echo "  · 主按钮没有被键盘盖住，位置也没漂移"
echo "  · 标题没有压在输入框上"
echo "  · 输入框本身完整可见"
echo ""
echo "通过后把结论写进 .team/evidence/t165-keyboard-matrix.md 对应行，"
echo "状态改「已验证」并把证据路径填进「证据」列。"
