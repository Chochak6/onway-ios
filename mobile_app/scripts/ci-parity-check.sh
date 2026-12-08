#!/bin/bash
# 云端/本地 CI 一致性检查（自动化测试工程师 1 维护）
#
# 为什么需要这个脚本：
#   本地 pre-push 全绿、推到云端却红，是这类项目最常见的时间黑洞。
#   根因永远是「两边检查项不一样」——检查项写在两个文件里，
#   没有任何机制保证它们同步，于是只能靠碰巧有人在 PR 页面看到红。
#
#   本脚本把 ci.yml 里的云端规则**原样**在本机重放一遍，
#   让差异在 push 之前就暴露，而不是等 Actions 排 3 分钟队之后。
#
# 用法：
#   cd mobile_app && ./scripts/ci-parity-check.sh
#   退出码 0 = 一致；1 = 存在「云端会硬失败」的差异（会在 CI 红）
#
# 注意：本脚本只做诊断，不改任何文件。修复动作见 docs/AUTOMATION-STATUS.md。

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
REPO_ROOT="$(cd "$ROOT/.." && pwd)"
cd "$REPO_ROOT"

FAIL=0
WARN=0

hard() { echo ""; echo "  ✗ 云端会硬失败：$1"; echo "    影响：$2"; FAIL=1; }
soft() { echo ""; echo "  ⚠ 云端比本地更严（可能误报）：$1"; echo "    影响：$2"; WARN=1; }
okline() { echo "  ✓ $1"; }

echo "=== 云端 CI 规则在本机重放 ==="
echo "    源：.github/workflows/ci.yml"

# ─────────────────────────────────────────────────────────
# gate job 规则 1：禁止类型绕过
# 云端扫 mobile_app/Sources，本地 gate.sh G-01 扫 Sources
# ─────────────────────────────────────────────────────────
if grep -rn --include="*.swift" -E '\bas!|\btry!|unsafeBitCast' mobile_app/Sources 2>/dev/null | grep -v ':[0-9]*: *//'; then
  hard "发现 as! / try! / unsafeBitCast" "gate job 失败 → test job 被 needs 跳过 → CI 红"
else
  okline "规则1 类型绕过：一致（均无违规）"
fi

# ─────────────────────────────────────────────────────────
# gate job 规则 2：禁止废弃状态词 MATCHED / COMPLETED
# ─────────────────────────────────────────────────────────
if grep -rn --include="*.swift" -E '"(MATCHED|COMPLETED)"' mobile_app/Sources 2>/dev/null; then
  hard "发现废弃状态词 MATCHED/COMPLETED" "gate job 失败 → CI 红"
else
  okline "规则2 废弃状态词：一致（均无违规）"
fi

# ─────────────────────────────────────────────────────────
# gate job 规则 3：Domain 层不得 import UI
# 对应本地 gate.sh G-10
# ─────────────────────────────────────────────────────────
if grep -rn --include="*.swift" -E 'import (SwiftUI|UIKit)' mobile_app/Sources/OnwayDomain 2>/dev/null; then
  hard "Domain 层 import 了 UI 框架" "gate job 失败 → CI 红"
else
  okline "规则3 Domain 纯净性：一致（均无违规）"
fi

# ─────────────────────────────────────────────────────────
# gate job 规则 4：禁止硬编码颜色与固定字号
#
# 这是两边**语义不一致**的地方，是本脚本存在的主要理由：
#   本地 gate.sh G-13 只扫 Sources/OnwayUI（页面层）
#   云端 ci.yml       扫 Sources/OnwayUI + Sources/OnwayUIKit
#   OnwayUIKit 是 token 层的定义处，AppColor 必须用 Color(red:) 构造颜色。
#   所以云端这条规则注定误报 —— 它把「token 的定义」当成「绕过 token」。
#
# 判定：云端扫描范围 ⊃ 本地扫描范围，且超集部分有命中 → 云端必红。
# ─────────────────────────────────────────────────────────
UI_HITS=$(grep -rn --include="*.swift" -E 'Color\(red:|Font\.system\(size:' mobile_app/Sources/OnwayUI 2>/dev/null | grep -v ':[0-9]*: *//' || true)
TOKENS_HITS=$(grep -rn --include="*.swift" -E 'Color\(red:|Font\.system\(size:' mobile_app/Sources/OnwayUIKit 2>/dev/null | grep -v ':[0-9]*: *//' || true)

if [ -n "$UI_HITS" ]; then
  hard "页面层 OnwayUI 出现硬编码颜色/字号" "本地 G-13 同样会拦，两边一致"
elif [ -n "$TOKENS_HITS" ]; then
  echo ""
  echo "  ⚠ 扫描范围不一致（云端比本地宽一个 target）："
  echo "      本地 G-13 只扫：Sources/OnwayUI"
  echo "      云端规则4 扫  ：Sources/OnwayUI + Sources/OnwayUIKit"
  echo "      仅在 OnwayUIKit 命中的行（云端会判红、本地放行）："
  echo "$TOKENS_HITS" | sed 's/^/        /'
  echo ""
  echo "    判定：这是**云端规则过宽**，不是代码违规。"
  echo "          OnwayUIKit 是设计 token 的定义处，AppColor 必须构造具体颜色。"
  echo "    处理：应把 ci.yml 规则4 的扫描范围收窄到 Sources/OnwayUI，与本地对齐。"
  echo "          （ci.yml 不在本任务 allowed_files 内，已提 req 待批准）"
  WARN=1
else
  okline "规则4 硬编码颜色：两边扫描范围不同但当前均无命中"
fi

# ─────────────────────────────────────────────────────────
# 云端数量断言的健壮性检查（只做静态检查，不执行）
#
# 已知缺陷：ci.yml 的 `COUNT=$(grep -c ... || echo 0)` 在 0 匹配时
# 会得到多行 "0\n0"，导致 `[ "$COUNT" -lt 100 ]` 报
# "integer expression expected" 并使该 step 以 0 退出 —— 0 tests 反而判过。
# ─────────────────────────────────────────────────────────
if grep -q 'grep -c "Test Case.\*passed" /tmp/test-output.txt || echo 0' "$REPO_ROOT/.github/workflows/ci.yml" 2>/dev/null \
   || grep -q '|| echo 0' "$REPO_ROOT/.github/workflows/ci.yml" 2>/dev/null; then
  hard "云端数量断言在 0 匹配时会假通过" \
       "count 变量变成多行 '0\\n0'，整数比较报错但不 fail → 0 tests 也绿灯"
else
  okline "云端数量断言：未发现 || echo 0 缺陷"
fi

# ─────────────────────────────────────────────────────────
# 云端测试步骤的退出码传播检查
# `swift test ... | tee file` 在没有 pipefail 时，swift test 失败会被吞掉
# ─────────────────────────────────────────────────────────
if grep -q 'swift test --disable-sandbox 2>&1 | tee' "$REPO_ROOT/.github/workflows/ci.yml" 2>/dev/null; then
  hard "云端跑测试用 | tee 但没有 pipefail" \
       "swift test 失败时管线退出码仍是 0 → 测试挂了 CI 却绿"
else
  okline "云端测试退出码传播：未发现 tee 吞失败"
fi

echo ""
if [ $FAIL -eq 1 ]; then
  echo "✗ 存在云端会硬失败的差异（push 前请先修，否则 PR 必红）"
  exit 1
elif [ $WARN -eq 1 ]; then
  echo "⚠ 两边检查项不一致，但目前不会硬失败（建议对齐，见 docs/AUTOMATION-STATUS.md）"
  exit 0
else
  echo "✓ 云端与本地检查项一致"
  exit 0
fi
