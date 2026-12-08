#!/bin/bash
# 本地 CI 门禁：push 前必须全过
# 这是 GitHub Actions 的本地等价物，但快得多（5 秒内）且不消耗额度

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# ─────────────────────────────────────────────────────────────────────
# 每进程独立的构建目录 —— 修 R-20261209-0303（并发死锁）
# ─────────────────────────────────────────────────────────────────────
#
# 事故：T71 与 T79 两个会话同时 push，pre-push 钩子里的 swift test
# **死锁挂住 20 分钟**，两个 push 一起卡死。上报者用独立 scratch 复跑
# 同一套测试：325 通过 / 0 失败 —— 代码没问题，纯目录争用。
#
# 根因：这里原本把 scratch 与 cache 路径写死成一个固定的共享目录
# （形如 $TMPDIR/onwaypm，见 git 历史）。build 与 test 两步都指向它：
#
#     swift build --scratch-path <固定目录> --cache-path <固定目录>/cache
#     swift test  --scratch-path <固定目录> --cache-path <固定目录>/cache
#
# 两个进程共用同一个 scratch，SwiftPM 会在目录上建锁，并打印
#
#     Another instance of SwiftPM is already running using '<该目录>',
#     waiting until that process has finished execution...
#
# 单看这条是正常排队。但门禁是 **build 然后 test** 两步，两步各自抢锁：
# 进程 A 拿锁 build、进程 B 拿锁 test、A 结束 build 想进 test 时 B 正持锁，
# 而 B 又要等 A 释放…… 在 build/test 交替争用的时序下就变成互等。
# 实测复现：两个进程共用冷 scratch 时能看到上面那条等待日志；
# 事故里挂 20 分钟就是这条等待链没能解开。
#
# 为什么不用「固定路径 + 提速」的老办法（下一个人一定会这么想）：
#   固定路径唯一的好处是复用增量编译缓存。但它的代价是**并发不安全**，
#   而并发在这里是常态不是例外 —— 多个 Agent 在同一台机器上跑，
#   任何时刻都可能有两个 push 撞在一起。用「单次快 3 秒」换「偶发挂 20 分钟」
#   是明显的亏本买卖。
#
# 为什么用 mktemp -d 而不是带 $$：
#   $$ 是 shell 的 PID，同一台机器上会复用（进程结束后 PID 可能被新进程拿到）。
#   mktemp -d 由内核保证唯一，且能顺手拿到 700 权限，不会和别人的残留目录混。
#
# 清理：trap EXIT 兜底，正常退出 / 出错 / Ctrl-C 都会清掉自己那份。
# 只清自己 mktemp 出来的目录 —— 不去动别人正在用的。
# ─────────────────────────────────────────────────────────────────────
SCRATCH_DIR="$(mktemp -d "${TMPDIR:-/tmp}/onway-gate.XXXXXX")" || {
  echo "✗ 无法创建临时构建目录，门禁中止" >&2
  exit 1
}

# 临时日志也放这个目录里：原来写 /tmp/gate-out.txt 这类固定名，
# 并发时两个进程会互相覆盖对方的输出（看到别人的错误，或自己的错误被冲掉）。
LOG_DIR="$SCRATCH_DIR/logs"
mkdir -p "$LOG_DIR" 2>/dev/null || true

cleanup() {
  # 只清自己那份。trash 不可用时（CI/Linux 没有）退化为 Python shutil.rmtree，
  # 不用 rm —— 这是本项目「删除走废纸篓」的规矩。
  if [ -n "${SCRATCH_DIR:-}" ] && [ -d "$SCRATCH_DIR" ]; then
    if command -v trash >/dev/null 2>&1; then
      trash "$SCRATCH_DIR" >/dev/null 2>&1 || true
    fi
    if [ -d "$SCRATCH_DIR" ]; then
      python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1], ignore_errors=True)" \
        "$SCRATCH_DIR" 2>/dev/null || true
    fi
  fi
}
trap cleanup EXIT INT TERM

# git hook 环境写不了 ~/Library 下的 clang ModuleCache（沙箱限制），
# 显式把模块缓存指到可写目录。
# 同样要每进程唯一：共用时 clang 的 module cache 也会出现互相等待。
export CLANG_MODULE_CACHE_PATH="$SCRATCH_DIR/clang-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH" 2>/dev/null || true

# SwiftPM 的共享构建参数，两个步骤（build / test）都用同一份。
# 用数组而不是重复写一长串，避免改了 build 忘了改 test。
SWIFT_FLAGS=(
  --disable-sandbox
  --scratch-path "$SCRATCH_DIR/pm"
  --cache-path "$SCRATCH_DIR/pm/cache"
  --manifest-cache none
)

FAIL=0
step() { echo ""; echo "▶ $1"; }
ok()   { echo "  ✓ $1"; }
bad()  { echo "  ✗ $1"; FAIL=1; }

step "1/4 静态门禁（分层与禁用模式）"
# 规则条数从 gate.sh 动态数，不写死。
# 为什么：这里原本硬编码「9 条规则全过」，而 gate.sh 实际已有 18 条
# （G-01~G-15 加 W28 新增的 G-16/17/18）。写死的数字会随规则增加持续说谎，
# 且没人会记得同步——这正是「基建静默漂移」的典型样本。
GATE_RULES=$(grep -oE '^[[:space:]]*#[[:space:]]*G-[0-9]+' ./scripts/gate.sh 2>/dev/null | grep -oE 'G-[0-9]+' | sort -u | wc -l | tr -d ' ')
GATE_RULES=${GATE_RULES:-0}
GATE_LOG="$LOG_DIR/gate-out.txt"
if ./scripts/gate.sh > "$GATE_LOG" 2>&1; then
  ok "${GATE_RULES} 条规则全过"
else
  bad "门禁失败，详见 $GATE_LOG"
  tail -5 "$GATE_LOG"
fi

step "2/4 编译"
BUILD_LOG="$LOG_DIR/build-out.txt"
if swift build "${SWIFT_FLAGS[@]}" > "$BUILD_LOG" 2>&1; then
  ok "Build complete"
else
  bad "编译失败"
  grep "error:" "$BUILD_LOG" | head -5
fi

step "3/4 测试"
TEST_LOG="$LOG_DIR/test-out.txt"
if swift test "${SWIFT_FLAGS[@]}" > "$TEST_LOG" 2>&1; then
  COUNT=$(grep -c "Test Case.*passed" "$TEST_LOG" 2>/dev/null | head -1)
COUNT=${COUNT:-0}
  ok "${COUNT} 个测试通过"
else
  bad "测试失败"
  grep -E "error:|failed" "$TEST_LOG" | head -5
fi

step "4/4 测试数量断言（防 0 tests 假通过）"
# 注意：grep -c 在 0 匹配时会以非 0 退出，若写成 `|| echo 0` 会让变量变成
# 多行 "0\n0"，随后 `[ "$COUNT" -ge 100 ]` 报 "integer expression expected"
# 并且**不进入 bad 分支** —— 0 tests 反而判通过。这里用 head -1 + 兜底保住单值。
COUNT=$(grep -c "Test Case.*passed" "${TEST_LOG:-/dev/null}" 2>/dev/null | head -1)
COUNT=${COUNT:-0}
case "$COUNT" in
  ''|*[!0-9]*) COUNT=0 ;;   # 非数字（含多行）一律归零，宁可误报不可漏报
esac
if [ "$COUNT" -ge 100 ]; then
  ok "测试数量 ${COUNT} ≥ 100"
else
  bad "测试数量异常偏低（${COUNT}），可能没真正跑起来"
fi

# ─────────────────────────────────────────────────────────
# 附加步（非阻断）：云端一致性预警
#
# 为什么放在这里而不阻断：ci.yml 目前有 3 处云端会硬失败的缺陷，
# 但 ci.yml 不在本脚本的 allowed_files 内（已提 req 待批）。
# 阻断会让所有人的 push 全部卡死，代价大于收益。
# 所以这里只做「提前告诉你 PR 会红」，不拦 push。
# ci.yml 修好后，把下面这行的 FAIL=0 兜底删掉即可升级为阻断。
# ─────────────────────────────────────────────────────────
step "附加：云端一致性预警（不阻断）"
PARITY_LOG="$LOG_DIR/parity-out.txt"
if ./scripts/ci-parity-check.sh > "$PARITY_LOG" 2>&1; then
  if grep -q '⚠' "$PARITY_LOG"; then
    echo "  ⚠ 两边检查项有差异（不会拦 push，但 PR 时云端可能报不同结果）"
    grep -E '⚠|✗' "$PARITY_LOG" | head -3
  else
    ok "云端与本地一致"
  fi
else
  echo "  ⚠ 云端有硬失败风险，PR 会红（详见 $PARITY_LOG）"
  grep -E '✗' "$PARITY_LOG" | head -3
  echo "  处理建议见 docs/AUTOMATION-STATUS.md"
fi

echo ""
if [ $FAIL -eq 0 ]; then
  echo "═══════════════════════════════════"
  echo "  ✓ 本地 CI 全部通过，允许 push"
  echo "═══════════════════════════════════"
  exit 0
else
  echo "═══════════════════════════════════"
  echo "  ✗ 本地 CI 未通过，禁止 push"
  echo "═══════════════════════════════════"
  exit 1
fi
