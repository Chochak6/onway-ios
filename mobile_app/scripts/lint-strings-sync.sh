#!/bin/bash
# 校验入库的 .strings 与 .xcstrings 同步
#
# 为什么这条 lint 是关键
# ---------------------
# `.strings` 是**生成物**，但必须入库（理由见 gen-strings.sh 头注释）。
# 于是产生一个新的失效模式：
#
#   有人改了 localization/Localizable.xcstrings 的文案 → 忘了重新生成
#   → 入库的 .strings 还是旧的 → 构建用它 → 测试也用它
#   → **测试照常通过，但改动没生效**
#
# 这是最坏的一类 bug：改对了、提交了、绿灯了，线上却没变。
# 所以必须机器比对「重新生成的产物」与「入库的产物」，不一致即失败。
#
# 用法：./scripts/lint-strings-sync.sh
# 退出码：0 = 同步；1 = 不同步；2 = 环境问题

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SOURCE="localization/Localizable.xcstrings"
DEST="Sources/OnwayLocalization/Resources"

if [ ! -f "$SOURCE" ]; then
  echo "✗ 找不到源文件：$SOURCE" >&2
  exit 2
fi

if ! xcrun --find xcstringstool >/dev/null 2>&1; then
  echo "✗ 找不到 xcstringstool（需要 Xcode 命令行工具）" >&2
  exit 2
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

xcrun xcstringstool compile "$SOURCE" --output-directory "$TMP" >/dev/null

FAIL=0

for dir in "$TMP"/*.lproj; do
  [ -d "$dir" ] || continue
  name="$(basename "$dir")"
  fresh="$dir/Localizable.strings"
  committed="$DEST/$name/Localizable.strings"

  if [ ! -f "$committed" ]; then
    echo "✗ 缺少入库文件：${committed#"$ROOT"/}"
    echo "  该怎么做：运行 ./scripts/gen-strings.sh 并提交生成结果"
    FAIL=1
    continue
  fi

  if ! diff -q "$fresh" "$committed" >/dev/null 2>&1; then
    echo "✗ 不同步：${committed#"$ROOT"/}"
    echo "  .xcstrings 与入库的 .strings 不一致 —— 改了文案却没重新生成。"
    echo "  差异（生成 vs 入库）前 10 行："
    diff "$fresh" "$committed" | head -10 | sed 's/^/    /'
    FAIL=1
  fi
done

# 反向检查：入库了但没有对应语言产物的 .lproj（说明 xcstrings 里那个语言被删了）
for dir in "$DEST"/*.lproj; do
  [ -d "$dir" ] || continue
  name="$(basename "$dir")"
  if [ ! -d "$TMP/$name" ]; then
    echo "✗ 残留：${dir#"$ROOT"/} 有入库文件，但 .xcstrings 里已无该语言"
    FAIL=1
  fi
done

if [ "$FAIL" -eq 0 ]; then
  echo "pass"
  exit 0
fi

echo ""
echo "该怎么做：运行 ./scripts/gen-strings.sh 重新生成，然后把 .lproj 下的改动一起提交。"
exit 1
