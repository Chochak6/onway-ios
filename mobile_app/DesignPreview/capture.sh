#!/bin/bash
# 批量导出 iOS 26 Liquid Glass 设计预览截图
#
# 用法: ./capture.sh [light|dark|both]
#
# 输出到 docs/design/glass-shots/，命名规则 <序号>-<页名>[-dark].png
#
# 为什么要走模拟器而不是 ImageRenderer：
# ImageRenderer 渲染不了 Liquid Glass，系统控件会变成黄色禁止符号。
# 只有真机/模拟器的渲染管线才出玻璃效果。

set -uo pipefail

UDID="${UDID:-F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8}"
BUNDLE="com.onway.designpreview"
DERIVED="/tmp/dp_dd"
PROJ="$(cd "$(dirname "$0")" && pwd)/DesignPreview.xcodeproj"
OUT="/Users/Chochak/Documents/FinalProject/docs/design/glass-shots-v2"
MODE="${1:-both}"

mkdir -p "$OUT"

echo "== 构建 =="
xcodebuild -project "$PROJ" -scheme DesignPreview -sdk iphonesimulator \
  -configuration Debug -derivedDataPath "$DERIVED" build 2>&1 \
  | grep -E "error:|BUILD SUCCEEDED|BUILD FAILED" | head -5

APP="$DERIVED/Build/Products/Debug-iphonesimulator/DesignPreview.app"
echo "== 安装到模拟器 =="
xcrun simctl boot "$UDID" 2>/dev/null
xcrun simctl install "$UDID" "$APP" || exit 1

# 屏幕名 -> 输出文件名（序号决定文档里的顺序）
declare -a SCREENS=(
  "a1:01-welcome"
  "a2:02-register"
  "a3:03-login"
  "send:04-send-home"
  "b1:05-send-parcel"
  "b2:06-send-places"
  "b3:07-send-time"
  "b4:08-send-review"
  "b5:09-matches"
  "b6:10-candidate"
  "b9:11-order-detail"
  "b10:12-cancel"
  "b11:13-timeline"
  "carry:14-carry-home"
  "c1:15-carry-route"
  "c2:16-carry-capacity"
  "c3:17-carry-restrictions"
  "c4:18-available-jobs"
  "c5:19-task-detail"
  "c8:20-job-progress"
  "c9:21-job-complete"
  "o1:22-order-list"
  "d1:23-profile"
  "tabs:24-tab-bar"
  "states:25-states"
)

capture() {
  local appearance="$1"
  local suffix="$2"
  xcrun simctl ui "$UDID" appearance "$appearance" >/dev/null 2>&1
  for entry in "${SCREENS[@]}"; do
    local screen="${entry%%:*}"
    local name="${entry##*:}"
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1
    sleep 0.8
    xcrun simctl launch "$UDID" "$BUNDLE" --screen "$screen" >/dev/null 2>&1
    sleep 2.4
    xcrun simctl io "$UDID" screenshot "$OUT/${name}${suffix}.png" >/dev/null 2>&1
    echo "  ✓ ${name}${suffix}.png"
  done
}

if [[ "$MODE" == "light" || "$MODE" == "both" ]]; then
  echo "== 浅色截图 =="
  capture light ""
fi
if [[ "$MODE" == "dark" || "$MODE" == "both" ]]; then
  echo "== 深色截图 =="
  capture dark "-dark"
fi

xcrun simctl ui "$UDID" appearance light >/dev/null 2>&1

echo ""
echo "== 完成 =="
ls -1 "$OUT"/*.png 2>/dev/null | wc -l | tr -d ' ' | xargs echo "截图数量:"
