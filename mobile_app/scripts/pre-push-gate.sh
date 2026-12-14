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
# 清理：EXIT / INT / TERM 三条路径都挂 trap，正常退出、出错、Ctrl-C 都会清掉
# 自己那份；信号路径清完直接 exit 对应码（130 / 143），见下方 cleanup。
# 只清自己 mktemp 出来的目录 —— 不去动别人正在用的。
# ─────────────────────────────────────────────────────────────────────
# ─────────────────────────────────────────────────────────────────────
# 启动时回收旧 scratch —— 修 T483（临时目录泄漏吃满磁盘）
# ─────────────────────────────────────────────────────────────────────
#
# 事故：TMPDIR 里积了 22 份 onway-gate.* 共 7.5G，把整机磁盘吃到 100%。
# 根因：下方 cleanup() 的 trap 只能在进程正常走完时触发，四类路径它够不到：
#   kill -9 / 上层超时强杀（trap 不执行）、机器重启/崩溃（TMPDIR 残留永久留）、
#   KEEP_SCRATCH=1 排障保留（设计如此）、并发失败时子进程被 kill trap 未跑完。
# 没有回收机制时，每次异常退出都给 TMPDIR 留一具 285M~数百 M 的尸体，只增不减。
#
# 做法：每次启动、自己 mktemp 之前，先扫一遍 TMPDIR 下的 onway-gate.*，
# 把「不属于本进程、且目录 mtime 超过阈值」的旧目录清掉，并打印数量与释放量。
#   - 不属于本进程：本脚本刚 mktemp 出来的目录还没建（扫描在它之前跑），
#     扫到的必然是别人的/历史的残留，天然避开自己那份，不会误删活动目录；
#   - mtime 超阈值：目录 mtime 是最后一次写入时间。正在跑的门禁会持续写
#     日志与构建产物、mtime 不断刷新，6 小时不动的必然不是活动中的构建；
#   - 阈值 6 小时（ONWAY_GATE_STALE_HOURS）：门禁本身数十秒级、最长测试
#     也远不到小时级；6 小时是给「挂住的进程 + 排障保留」留的回收窗口，
#     不是拍脑袋 24h（攒尸速度实测：22 份一天就吃满盘）。
#   - mktemp 名字唯一（onway-gate.XXXXXX），glob 命中的只有本脚本建过的，
#     不会碰到 onway-clang-cache 等别的临时目录。
# 清理方式：与下方 cleanup() 同一套——python shutil.rmtree 直接删，仍不用 rm 命令本身。
# 这些是构建中间产物、无恢复价值（见下方「不进废纸篓」论证，本回收同样适用）。
#
# 自检开关：--self-test-leak 时，本次启动额外造一份假旧目录（mtime 回拨到
# 阈值之外），再跑一遍同样的扫描，验证它会被回收，并打印前后数量与释放量。
# 纯验证、不跑 build/test。正常门禁（不带开关）不受影响。
STALE_HOURS="${ONWAY_GATE_STALE_HOURS:-6}"
case "$STALE_HOURS" in
  ''|*[!0-9]*) STALE_HOURS=6 ;;
esac

cleanup_stale_scratch() {
  # $1 = 标签（正常启动 / 自检），$2 = 要额外保留的目录（当前进程那份，可空）
  local label="${1:-启动回收}" keep="${2:-}"
  local base="${TMPDIR:-/tmp}" now dir mt age_min n=0 freed_kb=0 sz
  now=$(python3 -c 'import time; print(int(time.time()))' 2>/dev/null || echo 0)
  [ "$now" -gt 0 ] || { echo "  ! 无法读取当前时间，跳过旧 scratch 回收" >&2; return 0; }
  echo "▶ ${label}：扫描 ${base}/onway-gate.*（mtime 超 ${STALE_HOURS} 小时的回收）"
  for dir in "$base"/onway-gate.*; do
    [ -d "$dir" ] || continue
    [ -n "$keep" ] && [ "$dir" = "$keep" ] && continue
    case "$dir" in
      "$base"/onway-gate.*) ;;
      *) continue ;;
    esac
    mt=$(python3 -c 'import os,sys; print(int(os.path.getmtime(sys.argv[1])))' "$dir" 2>/dev/null || echo 0)
    [ "$mt" -gt 0 ] || continue
    age_min=$(( (now - mt) / 60 ))
    [ "$age_min" -ge $(( STALE_HOURS * 60 )) ] || continue
    sz=$(du -sk "$dir" 2>/dev/null | cut -f1)
    case "$sz" in ''|*[!0-9]*) sz=0 ;; esac
    python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1], ignore_errors=True)" "$dir" 2>/dev/null || true
    if [ ! -e "$dir" ]; then
      n=$((n + 1)); freed_kb=$((freed_kb + sz))
      echo "    回收 ${dir}（已静止 ${age_min} 分钟，待释放 ${sz} KB）"
    else
      echo "    ! 回收失败（仍在）：${dir}（已静止 ${age_min} 分钟）"
    fi
  done
  if [ "$n" -gt 0 ]; then
    echo "  ✓ ${label}完成：清除 ${n} 份，释放约 $(( freed_kb / 1024 )) MiB"
  else
    echo "  ✓ ${label}完成：无超阈值残留（0 份）"
  fi
  STALE_FREED_KB="$freed_kb"; STALE_COUNT="$n"
  return 0
}

# 自检：造一份假旧目录 + 一份假新目录（负对照），验证只回收超阈值的旧目录（不跑 build/test）
if [ "${1:-}" = "--self-test-leak" ]; then
  echo "▶ 自检 --self-test-leak：造假旧目录 + 假新目录（负对照），验证启动回收"
  FAKE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/onway-gate.XXXXXX")" || { echo "✗ 自检失败：无法造假旧目录" >&2; exit 1; }
  mkdir -p "$FAKE_DIR/pm"
  # 写入约 2MiB 真实内容，让释放量可读出非零（空目录会打印 0 MiB，证明不了什么）
  python3 -c "import sys; open(sys.argv[1]+'/pm/blob.bin','wb').write(b'x'* (2*1024*1024))" "$FAKE_DIR" 2>/dev/null || true
  python3 -c "import os,sys,time; p=sys.argv[1]; t=time.time()-(int(sys.argv[2])*3600+3600); os.utime(p,(t,t))" "$FAKE_DIR" "$STALE_HOURS" 2>/dev/null || true
  echo "  已造假旧目录 ${FAKE_DIR}（含约 2MiB 内容，mtime 回拨到阈值之外 ${STALE_HOURS}h+1h）"
  YOUNG_DIR="$(mktemp -d "${TMPDIR:-/tmp}/onway-gate.XXXXXX")" || { echo "✗ 自检失败：无法造假新目录" >&2; exit 1; }
  mkdir -p "$YOUNG_DIR/pm"
  python3 -c "import sys; open(sys.argv[1]+'/pm/blob.bin','wb').write(b'y'* (1024*1024))" "$YOUNG_DIR" 2>/dev/null || true
  echo "  已造假新目录 ${YOUNG_DIR}（负对照：未超阈值，不应被回收）"
  BEFORE=$(ls -d "${TMPDIR:-/tmp}/onway-gate."* 2>/dev/null | wc -l | tr -d ' ')
  BEFORESZ=$(du -sch "${TMPDIR:-/tmp}/onway-gate."* 2>/dev/null | tail -1 | cut -f1)
  echo "  回收前：${BEFORE} 份，占用 ${BEFORESZ:-0}"
  cleanup_stale_scratch "自检回收" ""
  AFTER=$(ls -d "${TMPDIR:-/tmp}/onway-gate."* 2>/dev/null | wc -l | tr -d ' ')
  OK=1
  if [ -e "$FAKE_DIR" ]; then echo "  ✗ 假旧目录未被回收：${FAKE_DIR}" >&2; OK=0; fi
  if [ ! -e "$YOUNG_DIR" ]; then echo "  ✗ 负对照被误删：假新目录 ${YOUNG_DIR} 不应被回收" >&2; OK=0; fi
  # 清掉负对照假新目录（自检的收尾卫生，不算「回收」，是本次自检自己造的）
  python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1], ignore_errors=True)" "$YOUNG_DIR" 2>/dev/null || true
  if [ "$OK" -eq 1 ] && [ ! -e "$FAKE_DIR" ] && [ ! -e "$YOUNG_DIR" ]; then
    echo "  ✓ 自检通过：假旧目录已回收、假新目录未被误删，剩余 ${AFTER} 份（${BEFORE} → ${AFTER}）"
    exit 0
  else
    echo "  ✗ 自检失败" >&2
    exit 1
  fi
fi

# 正常启动回收（在自己 mktemp 之前，所以不会误伤本进程那份）
cleanup_stale_scratch "启动回收" ""

SCRATCH_DIR="$(mktemp -d "${TMPDIR:-/tmp}/onway-gate.XXXXXX")" || {
  echo "✗ 无法创建临时构建目录，门禁中止" >&2
  exit 1
}

# 临时日志也放这个目录里：原来写 /tmp/gate-out.txt 这类固定名，
# 并发时两个进程会互相覆盖对方的输出（看到别人的错误，或自己的错误被冲掉）。
LOG_DIR="$SCRATCH_DIR/logs"
mkdir -p "$LOG_DIR" 2>/dev/null || true

# ─────────────────────────────────────────────────────────────────────
# 清理：直接删除，**不进废纸篓** —— Lead 裁决，别改回可恢复删除
# ─────────────────────────────────────────────────────────────────────
#
# 为什么不进废纸篓（下一个人一定会想「为了安全改成可恢复删除」）：
#   $SCRATCH_DIR 是 mktemp 建在 $TMPDIR 下的**一次构建缓存**，
#   属于 AGENTS.md 1.3 定义的「会话产物」（scratch 根下、本进程刚创建、
#   非用户资产、不是交付物）。1.3 允许会话产物直接清除，不进废纸篓。
#   实测代价：每次门禁约 285M，且因 mktemp 每次新名字，废纸篓里**永不覆盖、
#   只累积** —— 6 次 push 攒了 1.9G（废纸篓 2.9G 里 1.9G 来自这里）。
#   把它当「用户资产」扔进废纸篓，既脏又放错了可恢复性语义：
#   它本来就没有恢复价值，恢复回来也只是编译中间产物。
#   所以这里用 shutil.rmtree 直接删。（仍然不用 `rm` 命令本身。）
#
# 幂等：INT/TERM 触发一次后，EXIT 还会再触发一次，用 CLEANED 标志挡住重复清理。
# 退出码：信号路径必须自己 exit，否则 cleanup 返回后脚本会继续往下跑，
#   在已删除的目录上重定向失败，把一次「用户主动中止」误报成「禁止 push」。
#   EXIT 路径不需要 exit —— 它会保留脚本原本的退出码（实测 exit 7 不被覆盖）。
#
# 失败时**保留** scratch（T104，修 R3）：
#   门禁红的时候，人最需要的就是「为什么红」——而原因就在 $BUILD_LOG /
#   $TEST_LOG / $GATE_LOG 里。原来 EXIT trap 无差别删目录，报错里印的路径
#   退出后立刻变成死路径，排障信息全废（评审 T92 的 R3）。
#   所以：失败（FAIL=1）时跳过删除，把目录留下并打印路径 + 占用大小；
#   成功时照旧清掉。信号中断（INT/TERM）也清 —— 那是用户主动中止，
#   不是「失败要排障」，留着只会积垃圾。
KEEP_SCRATCH=0
CLEANED=0
cleanup() {
  local sig="${1:-EXIT}"
  if [ "$CLEANED" -eq 0 ]; then
    CLEANED=1

    # ── 先杀本目录下残留的测试进程 ──
    #
    # 为什么必须杀：失败时 `KEEP_SCRATCH=1` 会**故意保留** $SCRATCH_DIR
    # 供排障（见下方注释），但 `swift test` 派生的 xctest 子进程不会跟着退出，
    # 而它 0% CPU 挂着、还占着测试宿主。
    #
    # 后果是实测的：Junior 移动端开发 4 的 T209 全量测试卡了 27 分钟，
    # 机器上堆了 6 个这样的进程，最早的一个挂了 2 小时 15 分。
    # 排查方向完全跑偏（先怀疑代码，其实是环境）。
    #
    # 只杀路径匹配 $SCRATCH_DIR 的那些 —— 不动别人的。
    if [ -n "${SCRATCH_DIR:-}" ]; then
      pkill -f "$SCRATCH_DIR" 2>/dev/null || true
    fi
    # 失败保留：只在 EXIT 路径生效，且只有明确要求保留时才跳过删除。
    if [ "$sig" = "EXIT" ] && [ "$KEEP_SCRATCH" -eq 1 ]; then
      :
    else
      # 只清自己那份（SCRATCH_DIR 来自 mktemp -d，不会碰到别人的）。
      if [ -n "${SCRATCH_DIR:-}" ] && [ -d "$SCRATCH_DIR" ]; then
        python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1], ignore_errors=True)" \
          "$SCRATCH_DIR" 2>/dev/null || true
      fi
    fi
  fi
  case "$sig" in
    INT)  exit 130 ;;   # 128 + SIGINT(2)
    TERM) exit 143 ;;   # 128 + SIGTERM(15)
  esac
}
trap 'cleanup EXIT' EXIT
trap 'cleanup INT' INT
trap 'cleanup TERM' TERM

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
  # 注意：变量必须写成 ${PARITY_LOG}。bash 3.2 会把后面全角「）」的前导字节
  # 并进变量名，解析成 PARITY_LOG\xef\xbc，在 set -u 下直接 unbound variable，
  # 让这一步从「不阻断」变成整体中断（P0 回归，评审 T92）。
  echo "  ⚠ 云端有硬失败风险，PR 会红（详见 ${PARITY_LOG}）"
  grep -E '✗' "$PARITY_LOG" | head -3
  echo "  处理建议见 docs/AUTOMATION-STATUS.md"
fi

echo ""
echo "── 本次旧 scratch 回收汇总 ──"
if [ "${STALE_COUNT:-0}" -gt 0 ] 2>/dev/null; then
  echo "  本次启动清除 ${STALE_COUNT} 份残留，释放约 $(( ${STALE_FREED_KB:-0} / 1024 )) MiB（阈值 ${STALE_HOURS} 小时，见脚本头部）"
else
  echo "  本次启动无超阈值残留（阈值 ${STALE_HOURS} 小时）"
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
  echo ""
  # 失败时保留 scratch 供排障（T104 / R3）。必须在 exit 之前置位，
  # 因为 EXIT trap 在 exit 语句之后才跑，那时才读 KEEP_SCRATCH。
  KEEP_SCRATCH=1
  echo "  构建目录已保留，供排查用："
  echo "    $SCRATCH_DIR"
  echo "  日志："
  echo "    $LOG_DIR/"
  # du 只在目录还在时才算；拿不到就跳过，不能让打印本身失败。
  SCRATCH_SIZE="$(du -sh "$SCRATCH_DIR" 2>/dev/null | cut -f1 || true)"
  # 注意：同样必须写成 ${SCRATCH_SIZE}，理由与上面 ${PARITY_LOG} 一致 ——
  # bash 3.2 会把紧跟其后的全角「（」前导字节并进变量名。
  if [ -n "${SCRATCH_SIZE:-}" ]; then
    echo "  占用：${SCRATCH_SIZE}（确认问题解决后请自行删除该目录）"
  else
    echo "  确认问题解决后请自行删除该目录"
  fi
  echo ""
  exit 1
fi
