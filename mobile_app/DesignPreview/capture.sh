#!/bin/bash
# 批量导出 iOS 26 Liquid Glass 设计预览截图
# 用法: ./capture.sh [light|dark|both]
set -uo pipefail

UDID="${UDID:-F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8}"
BUNDLE="com.gp08.designpreview"
DERIVED="/tmp/dp_dd"
PROJ="$(cd "$(dirname "$0")" && pwd)/DesignPreview.xcodeproj"
OUT="$(cd "$(dirname "$0")/../../docs/design/glass-shots" && pwd)"
MODE="${1:-both}"

echo "== 构建 =="
xcodebuild -project "$PROJ" -scheme DesignPreview -sdk iphonesimulator \
  -configuration Debug -derivedDataPath "$DERIVED" build 2>&1 \
  | grep -E "error:|BUILD SUCCEEDED|BUILD FAILED" | head -5

APP="$DERIVED/Build/Products/Debug-iphonesimulator/DesignPreview.app"
echo "== 安装到模拟器 =="
xcrun simctl install "$UDID" "$APP" || exit 1

# 屏幕名 -> 输出文件名
declare -a SCREENS=(
  "gallery:01-gallery-overview"
  "login:02-login"
  "send:03-send-request"
  "match:04-matching-results"
  "orders:05-order-list"
  "empty:06-empty-states"
  "form:07-form-components"
)

capture() {
  local appearance="$1"   # light / dark
  local suffix="$2"       # "" 或 "-dark"
  xcrun simctl ui "$UDID" appearance "$appearance" >/dev/null 2>&1
  for entry in "${SCREENS[@]}"; do
    local screen="${entry%%:*}"
    local name="${entry##*:}"
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1
    sleep 1
    xcrun simctl launch "$UDID" "$BUNDLE" --screen "$screen" >/dev/null 2>&1
    sleep 3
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
echo "== 完成，输出目录: $OUT =="
ls -1 "$OUT" | wc -l | xargs echo "截图数量:"
