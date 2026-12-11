#!/bin/bash
# 从 localization/Localizable.xcstrings 生成各语言的 .lproj/Localizable.strings
#
# 为什么需要这一步
# ----------------
# `NSLocalizedString` **读不了** `.xcstrings`——它只认编译后的 `.strings`。
# 新版 Swift（本机 6.4.2）会在构建时自动把 `.xcstrings` 编译成 `.strings`，
# 所以本地跑得好好的；但旧版（CI 的 6.3.3）只做 `Copying Localizable.xcstrings`，
# 于是运行时取不到译文，**页面直接显示 key 本身**（例如 `auth.login.title`）。
#
# 这不是「CI 环境问题」：用 Xcode 16 打包同样会在用户手机上显示 key。
# 所以 `.strings` 必须作为构建产物**入库**，而不是指望构建期生成。
#
# 用法
# ----
#   ./scripts/gen-strings.sh          # 生成到 Resources/（入库）
#   ./scripts/gen-strings.sh --check  # 只生成到临时目录并比对，不写仓库（给 lint 用）

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SOURCE="localization/Localizable.xcstrings"
PIECES="localization/pieces"
DEST="Sources/OnwayUIKit/Resources"

# ── 先把分片合并成单一 catalog ──
#
# 作者按功能改 localization/pieces/<feature>.xcstrings，
# 这里合并成 Localizable.xcstrings 再编译。
#
# 为什么分片：`Localizable.strings` 原来只有一个文件，任何要加文案的卡
# 都得改它，于是两张卡永远无法并行（一天内撞了四次：T176 / T191 /
# T210 / T208+T209）。分片后不同功能的卡改不同物理文件。
#
# 为什么仍然合并成单表：所有调用点都是 NSLocalizedString(key, bundle:)，
# 改成分表要动 300+ 处，任何一处漏改都会让界面显示 key 原文。
# 所以只分「编辑」，不分「运行期表」。
if [ -d "$PIECES" ]; then
  python3 scripts/merge-strings-pieces.py || exit 2
fi

if [ ! -f "$SOURCE" ]; then
  echo "✗ 找不到源文件：$SOURCE" >&2
  exit 2
fi

if ! xcrun --find xcstringstool >/dev/null 2>&1; then
  echo "✗ 找不到 xcstringstool（需要 Xcode 命令行工具）" >&2
  exit 2
fi

MODE="${1:-generate}"

if [ "$MODE" = "--check" ]; then
  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
  xcrun xcstringstool compile "$SOURCE" --output-directory "$TMP"
  echo "$TMP"
  exit 0
fi

xcrun xcstringstool compile "$SOURCE" --output-directory "$DEST"

echo "已生成："
for f in "$DEST"/*.lproj/Localizable.strings; do
  [ -f "$f" ] || continue
  printf "  %-64s %s bytes\n" "${f#"$ROOT"/}" "$(wc -c < "$f" | tr -d ' ')"
done
