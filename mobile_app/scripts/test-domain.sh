#!/bin/bash
# Onway 全量构建与测试
#
# 为什么需要脚本：SwiftPM 在本机沙箱下有三个坑，不能直接 `swift test`。
# 1. 必须 --disable-sandbox，否则 manifest 编译被 sandbox-apply 挡住
# 2. 必须显式给 --scratch-path 与 --cache-path 到 /tmp（~/Library 不可写）
# 3. swiftc 直接 typecheck 测试文件会因 XCTest 是函数式宏而失败，必须走 swift test
#    同理 SwiftUI 也需要可写的 module cache，脚本统一处理
#
# 用法：
#   ./scripts/test-domain.sh          # 构建并跑全部测试
#   ./scripts/test-domain.sh build    # 只构建
#   ./scripts/test-domain.sh domain   # 只跑 Domain 层测试

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRATCH="${TMPDIR:-/tmp}/onwaypm"

cd "$ROOT"

COMMON=(
  --disable-sandbox
  --scratch-path "$SCRATCH"
  --cache-path "$SCRATCH/cache"
  --manifest-cache none
)

case "${1:-test}" in
  build)
    swift build "${COMMON[@]}"
    ;;
  domain)
    swift test "${COMMON[@]}" --filter OnwayDomainTests
    ;;
  *)
    swift test "${COMMON[@]}"
    ;;
esac
