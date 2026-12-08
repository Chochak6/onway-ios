#!/bin/bash
# 校验所有 SF Symbols 名称真实存在
#
# 为什么需要这道门禁：
# `Image(systemName: "documents")` 编译是通过的——符号名只是个 String。
# 写错不报错，运行时渲染成一块空白，而且**不会崩溃、不会有日志**。
# 本项目已经踩过两次：
#   · B1 的「Documents」格图标是空的（"documents" 不存在）
#   · C2 的 SUV / Van / Lorry 三格图标全空（"suv" / "van" / "lorry" 都不存在）
#
# 两次都是靠人眼看截图才发现的。门禁把它变成机器检查。

set -uo pipefail

DIR="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$DIR/DesignPreview"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "== SF Symbols 名称校验 =="

# 1) 抽出所有符号名
python3 "$DIR/scripts/extract-symbols.py" "$SRC" > "$WORK/names.txt" || {
  echo "✗ 抽取失败"; exit 1
}
COUNT=$(wc -l < "$WORK/names.txt" | tr -d ' ')
echo "  抽取到 $COUNT 个符号名"

# 2) 编译校验器（缓存到 /tmp，避免每次都编）
VERIFY=/tmp/onway-symverify
if [ ! -x "$VERIFY" ]; then
  cat > "$WORK/verify.swift" <<'SWIFT'
import AppKit
import Foundation
var names: [String] = []
while let line = readLine() {
    let t = line.trimmingCharacters(in: .whitespaces)
    if !t.isEmpty { names.append(t) }
}
var missing: [String] = []
for n in names where NSImage(systemSymbolName: n, accessibilityDescription: nil) == nil {
    missing.append(n)
}
for m in missing { print(m) }
SWIFT
  swiftc -O "$WORK/verify.swift" -o "$VERIFY" 2>/dev/null || {
    echo "✗ 校验器编译失败（跳过本门禁，不当作通过）"; exit 2
  }
fi

# 3) 校验
MISSING=$("$VERIFY" < "$WORK/names.txt")
if [ -n "$MISSING" ]; then
  echo ""
  echo "✗ 存在不存在的 SF Symbol 名称："
  echo "$MISSING" | sed 's/^/    · /'
  echo ""
  echo "  为什么必须挡：写错的符号名编译通过、运行不崩、只渲染成空白。"
  echo "  该怎么做：把名称登记到 DesignKit/DKIcon.swift 里，并在本机符号库核对。"
  echo "            python3 -c \"import plistlib;d=plistlib.load(open('/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist','rb'));print([s for s in d['symbols'] if 'truck' in s])\""
  exit 1
fi

echo "  ✓ 全部 $COUNT 个名称均存在"
