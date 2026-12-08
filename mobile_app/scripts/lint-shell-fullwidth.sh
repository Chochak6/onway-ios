#!/bin/bash
# lint-shell-fullwidth.sh —— 扫 shell 脚本里「裸变量紧跟非 ASCII 字符」
#
# 为什么有这条 lint（项目守则阶段 7：同一条意见出现第三次，就转成机器检查）
# ---------------------------------------------------------------------
# 同一个文件 lineage 已经踩了三次同一个坑：
#   · dca6cd1     第一次
#   · T89 的 P0   第二次
#   · T104        作者自查时又漏了一个左括号，第三次
# 三次都是同一个形态：变量名后面直接接了一个非 ASCII 字符（全角括号、全角逗号…）。
#
# 为什么这是真 bug（实测，不是推测；--self-test 每次都会真跑一遍复现）
# ------------------------------------------------------------------
# bash 3.2（/bin/bash，macOS 系统自带的那个）在 **UTF-8 locale** 下解析变量名时，
# 会把紧跟其后的多字节字符的字节并进变量名：
#
#   LANG=en_US.UTF-8 /bin/bash -c 'set -u; COUNT=3; echo "v=$COUNT<全角左括号>"'
#   → /bin/bash: COUNT<半个字节>: unbound variable
#
# 两个让它更严重的条件：
#   · 脚本有 set -u（本仓脚本基本都是 set -uo pipefail）→ 直接报错退出，
#     而且报错里那个变量名是乱码，排查的人会以为见鬼了
#   · 脚本没有 set -u → 更坏：静默展开成空值，输出少一段，没人发现
# 两个**不触发**的条件（所以这个 bug 看起来时好时坏）：
#   · LANG=C 或 env -i（没有 locale）→ 不触发。T100 就在 env -i 下跑自测，
#     看着全绿，换个终端就炸。所以本脚本的 --self-test 必须带 UTF-8 locale 跑。
#   · 写成 ${VAR} → 不触发，花括号明确界定了变量名的边界
#
# 范围比「全角标点」更宽（实测结论，别按白名单收窄）
# ------------------------------------------------
# 不只是 （ ） ， 。 ； ： 【】 “” ‘’ 、 —— **任何非 ASCII 字符**都会被并进去：
# 汉字、emoji、箭头、间隔号、全角空格、带音标的拉丁字母，全部触发。
# 所以本 lint 按「非 ASCII」判，不按全角标点白名单判：白名单一定会漏，
# 而漏掉的那一个就是第四次事故。
#
# 豁免（实测安全，不报）
# --------------------
#   · ${VAR} / ${VAR:-x}       花括号已界定边界
#   · $1 $? $# $@ $* $$ $- $!  位置参数与特殊参数：名字里不含字母，
#                              bash 不会把后面的字符并进去
#   · $(cmd)                   命令替换同理
#   · 变量后跟任何 ASCII 字符   半角括号、空格、tab、引号都安全
#   · \$VAR                    转义过的美元符号不展开
#
# 会报但其实无害的（刻意的严格，不要"修好"它）
# ------------------------------------------
# 注释里、单引号里的同样会报。理由：注释掉的坏例子会被取消注释，单引号里的
# 会被改成双引号；而在 lint 里可靠地解析 shell 的引号与注释是做不到的。
# 宁可让人多打一对花括号，也不要漏掉一个真 bug。
#
# 用法：
#   lint-shell-fullwidth.sh <文件…>       扫描给定脚本
#   lint-shell-fullwidth.sh --self-test   自测：种植正反用例 + 真跑 bash 复现
#
# 退出码：0 = 干净；1 = 有违规；2 = 用法或环境错误
#
# 注意：这份脚本自己也要能被自己扫过（门禁用 scripts/*.sh 扫，会把它自己也扫进去），
# 所以下面所有坏样本都是 printf / heredoc 拼出来的，源码里不留字面的「裸变量 + 非 ASCII」。

set -uo pipefail

# ─────────────────────────────────────────────────────────
# 检测器
# ─────────────────────────────────────────────────────────
#
# 用 awk 而不是 grep：这里需要「先取变量名，再看紧跟的那一个字节」的两段判断，
# 还要跳过 \$ 转义，grep 的正则表达不了。LC_ALL=C 让 awk 按字节处理，
# 多字节字符的第一个字节必然 >= 0x80，于是「不在 ASCII 可打印集合里」
# 就等价于「非 ASCII」，不需要枚举全角区间。
#
# 一行只报第一处：同一行有多个坏点时刷屏没有额外信息，改完第一个自然会看到下一个。
AWK_PROG='
BEGIN {
  # ASCII 可打印字符（0x20-0x7E）+ tab + CR。不在这个集合里的字节 = 非 ASCII。
  # 用 sprintf 逐字符拼，免得在 awk 源码里写字面引号（会被外层单引号截断）。
  P = "\t\r"
  for (i = 32; i <= 126; i++) P = P sprintf("%c", i)
}
{
  line = $0
  while (match(line, /\$[A-Za-z_][A-Za-z0-9_]*/)) {
    name = substr(line, RSTART, RLENGTH)
    prev = (RSTART > 1) ? substr(line, RSTART - 1, 1) : ""
    nxt  = substr(line, RSTART + RLENGTH, 1)
    if (prev != "\\" && nxt != "" && index(P, nxt) == 0) {
      printf "%s:%d:%s:%s\n", FILE, NR, name, $0
      break
    }
    line = substr(line, RSTART + RLENGTH)
  }
}
'

# 扫描一批文件，命中行打到 stdout（格式 文件:行号:变量名:原始行）
scan_files() {
  local f
  for f in "$@"; do
    if [ ! -f "$f" ]; then
      echo "✗ 找不到文件：$f" >&2
      return 2
    fi
    LC_ALL=C awk -v FILE="$f" "$AWK_PROG" "$f" || return 2
  done
  return 0
}

# ─────────────────────────────────────────────────────────
# 三段式报错（与 gate.sh 的 fail() 同一格式：禁止什么 + 为什么 + 该怎么做）
# ─────────────────────────────────────────────────────────
report_violations() {
  local out="$1"
  local n
  n="$(printf '%s\n' "$out" | grep -c '')"

  echo ""
  echo "✗ 禁止：shell 脚本里裸变量后紧跟非 ASCII 字符（全角标点、汉字、emoji 都算）"
  echo "  为什么：bash 3.2 在 UTF-8 locale 下会把紧跟的多字节字符并进变量名，"
  echo "          于是 set -u 时报 unbound variable 直接退出（报错里的变量名还是乱码）；"
  echo "          没有 set -u 时更坏 —— 静默展开成空值，输出少一段也没人发现。"
  echo "          同一个文件 lineage 已经踩了三次：dca6cd1、T89 的 P0、T104。"
  echo "  该怎么做：给变量加花括号，写成 \${VAR} 再接标点；"
  echo "          或者在变量与后面的文字之间留一个 ASCII 空格。"
  echo ""
  echo "  命中 ${n} 处（文件:行号:变量名:原始行）："
  printf '%s\n' "$out" | sed 's/^/    /'
  echo ""
}

# ─────────────────────────────────────────────────────────
# 自测
# ─────────────────────────────────────────────────────────
#
# 两类断言，缺一个都不算数：
#   A. 种植用例：正例必须全部命中，反例必须一个都不命中。
#      反例覆盖 ${VAR}、$1 / $? / $@ 等特殊参数、$(cmd)、ASCII 标点、
#      tab、行尾、转义美元符号。
#   B. 运行时复现：把种植的坏样本**真的用 /bin/bash 跑一遍**，证明
#      UTF-8 locale 下确实报 unbound variable、LANG=C 下确实不报、
#      加花括号确实能修好。
#      为什么必须真跑：只测正则的话，整条规则可能建立在想象上 ——
#      而「这个 bug 需要 UTF-8 locale」这件事本身就是 T100 踩出来的。
#
# 样本一律用 printf / 引号 heredoc 生成，不放进 bash 数组：
# 数组元素要多过一层引号处理，tab 会被吃掉、转义美元符号会被展开，
# 结果测的就不是想测的东西了。
run_self_test() {
  local PASS=0 FAILN=0 SKIPN=0
  local TMP
  TMP="$(mktemp -d "${TMPDIR:-/tmp}/t109-lint-selftest.XXXXXX" 2>/dev/null)"
  if [ -z "$TMP" ] || [ ! -d "$TMP" ]; then
    echo "✗ 建不了临时目录，自测无法进行" >&2
    return 2
  fi

  # 非 ASCII 样本字符。写成 $'…'：源码里 $ 后面跟的是单引号，不构成
  # 「裸变量紧跟非 ASCII」，所以这份脚本不会被自己扫出来。
  local FW_LP=$'（' FW_RP=$'）' FW_COMMA=$'，' FW_PERIOD=$'。'
  local FW_SEMI=$'；' FW_COLON=$'：' FW_LBRK=$'【' FW_RBRK=$'】'
  local FW_LDQ=$'“' FW_RDQ=$'”' FW_LSQ=$'‘' FW_RSQ=$'’'
  local FW_ENUM=$'、' FW_SPACE=$'　' CJK=$'个' EMOJI=$'🎉'
  local ARROW=$'→' ACCENT=$'é' MIDDOT=$'·'

  # 坏样本 / 花括号修法生成器。printf 的格式串里 $ 后面跟的是 %，
  # 所以这两行源码本身是干净的。
  mk_bad()        { printf 'echo "v=$%s%sdone"\n' "$1" "$2"; }
  mk_good_brace() { printf 'echo "v=${%s}%sdone"\n' "$1" "$2"; }

  local N=0
  expect_hit() {   # $1=说明  $2=样本文件
    local out
    out="$(scan_files "$2" 2>/dev/null)"
    if [ -n "$out" ]; then
      PASS=$((PASS + 1)); echo "  PASS: $1"
    else
      FAILN=$((FAILN + 1)); echo "  FAIL: $1 —— 没扫出来，样本是：$(cat "$2")"
    fi
  }
  expect_clean() { # $1=说明  $2=样本文件
    local out
    out="$(scan_files "$2" 2>/dev/null)"
    if [ -z "$out" ]; then
      PASS=$((PASS + 1)); echo "  PASS: $1"
    else
      FAILN=$((FAILN + 1)); echo "  FAIL: $1 —— 误报了：$out"
    fi
  }
  next_file() { N=$((N + 1)); printf '%s/case-%03d.sh' "$TMP" "$N"; }

  # ── A1 正例：裸变量紧跟非 ASCII，必须命中 ──
  echo ""
  echo "── A1 正例：必须命中 ──"
  local desc var ch f
  for entry in \
    "全角左括号|COUNT|$FW_LP" \
    "全角右括号|COUNT|$FW_RP" \
    "全角逗号|COUNT|$FW_COMMA" \
    "全角句号|COUNT|$FW_PERIOD" \
    "全角分号|COUNT|$FW_SEMI" \
    "全角冒号|COUNT|$FW_COLON" \
    "全角方括号（左）|COUNT|$FW_LBRK" \
    "全角方括号（右）|COUNT|$FW_RBRK" \
    "全角双引号（左）|COUNT|$FW_LDQ" \
    "全角双引号（右）|COUNT|$FW_RDQ" \
    "全角单引号（左）|COUNT|$FW_LSQ" \
    "全角单引号（右）|COUNT|$FW_RSQ" \
    "顿号|COUNT|$FW_ENUM" \
    "全角空格|COUNT|$FW_SPACE" \
    "间隔号|COUNT|$MIDDOT" \
    "汉字|COUNT|$CJK" \
    "emoji（4 字节）|COUNT|$EMOJI" \
    "箭头|COUNT|$ARROW" \
    "带音标拉丁字母|COUNT|$ACCENT" \
    "变量名带下划线与数字|MY_VAR2|$FW_LP" \
    "变量名很长|SOME_LONG_NAME_99|$FW_COMMA" \
    "变量名后还有字母（整体是另一个名字）|COUNTx|$FW_LP"
  do
    desc="${entry%%|*}"
    var="$(printf '%s' "$entry" | cut -d'|' -f2)"
    ch="$(printf '%s' "$entry" | cut -d'|' -f3)"
    f="$(next_file)"
    mk_bad "$var" "$ch" > "$f"
    expect_hit "$desc" "$f"
  done

  # ── A2 反例：安全写法，必须一个都不命中 ──
  echo ""
  echo "── A2 反例：必须不命中 ──"
  f="$(next_file)"; printf 'echo "ok=${COUNT}（done"\n'      > "$f"; expect_clean "花括号 + 全角括号" "$f"
  f="$(next_file)"; printf 'echo "ok=${COUNT}个文件"\n'      > "$f"; expect_clean "花括号 + 汉字" "$f"
  f="$(next_file)"; printf 'echo "ok=${COUNT:-0}（done"\n'   > "$f"; expect_clean "花括号带默认值" "$f"
  f="$(next_file)"; printf 'echo "ok=$1（done"\n'            > "$f"; expect_clean "位置参数 \$1" "$f"
  f="$(next_file)"; printf 'echo "ok=$?（done"\n'            > "$f"; expect_clean "特殊参数 \$?" "$f"
  f="$(next_file)"; printf 'echo "ok=$#（done"\n'            > "$f"; expect_clean "特殊参数 \$#" "$f"
  f="$(next_file)"; printf 'echo "ok=$@（done"\n'            > "$f"; expect_clean "特殊参数 \$@" "$f"
  f="$(next_file)"; printf 'echo "ok=$*（done"\n'            > "$f"; expect_clean "特殊参数 \$*" "$f"
  f="$(next_file)"; printf 'echo "ok=$$（done"\n'            > "$f"; expect_clean "特殊参数 \$\$" "$f"
  f="$(next_file)"; printf 'echo "ok=$-（done"\n'            > "$f"; expect_clean "特殊参数 \$-" "$f"
  f="$(next_file)"; printf 'echo "ok=$(pwd)（done"\n'        > "$f"; expect_clean "命令替换 \$(cmd)" "$f"
  f="$(next_file)"; printf 'echo "ok=$COUNT(done"\n'         > "$f"; expect_clean "ASCII 半角括号" "$f"
  f="$(next_file)"; printf 'echo "ok=$COUNT （done"\n'       > "$f"; expect_clean "ASCII 空格隔开" "$f"
  f="$(next_file)"; printf 'echo "ok=$COUNT"（done）\n'      > "$f"; expect_clean "ASCII 双引号隔开" "$f"
  f="$(next_file)"; printf 'printf "ok=$COUNT\tdone"\n'      > "$f"; expect_clean "tab 隔开" "$f"
  f="$(next_file)"; printf 'echo "ok=$COUNT"\n'              > "$f"; expect_clean "变量在行尾" "$f"
  f="$(next_file)"; printf 'X=$COUNT\n'                      > "$f"; expect_clean "赋值语句里变量在行尾" "$f"
  # 转义美元符号：用引号 heredoc 写，才能让样本文件里真的留下反斜杠
  f="$(next_file)"
  cat > "$f" <<'FIXTURE'
echo 'esc=\$COUNT（done'
FIXTURE
  expect_clean "转义过的美元符号不展开" "$f"

  # ── A3 花括号修法必须真的不命中（把每个正例都改成花括号再扫一遍）──
  echo ""
  echo "── A3 加花括号后必须不再命中 ──"
  local fixed_hits=0 fixed_total=0
  for entry in \
    "COUNT|$FW_LP" "COUNT|$FW_RP" "COUNT|$FW_COMMA" "COUNT|$CJK" \
    "COUNT|$EMOJI" "MY_VAR2|$FW_LP" "SOME_LONG_NAME_99|$FW_COMMA"
  do
    var="${entry%%|*}"; ch="${entry#*|}"
    f="$(next_file)"
    mk_good_brace "$var" "$ch" > "$f"
    fixed_total=$((fixed_total + 1))
    [ -n "$(scan_files "$f" 2>/dev/null)" ] && fixed_hits=$((fixed_hits + 1))
  done
  if [ "$fixed_hits" -eq 0 ]; then
    PASS=$((PASS + 1)); echo "  PASS: $fixed_total 个正例加花括号后全部不再命中"
  else
    FAILN=$((FAILN + 1)); echo "  FAIL: 有 $fixed_hits 个正例加了花括号还被扫出来"
  fi

  # ── B 运行时复现：证明这条规则不是建立在想象上 ──
  echo ""
  echo "── B 运行时复现（/bin/bash + set -u）──"
  local BASH3=/bin/bash ver="" ver_ok=0 bad_line good_line o rc o_hit=0
  if [ -x "$BASH3" ]; then ver="$("$BASH3" --version 2>/dev/null | head -1)"; fi
  # 判子串一律用 case，不用 `printf … | grep -q`：
  # 本脚本开了 pipefail，grep -q 一匹配就退出并关闭管道，上游 printf 收到
  # SIGPIPE → 整个管道返回 141，条件反而为假。第一版就是这么误报的。
  case "$ver" in *'version 3.'*) ver_ok=1 ;; *) ver_ok=0 ;; esac
  if [ "$ver_ok" -ne 1 ]; then
    SKIPN=$((SKIPN + 3))
    echo "  SKIP: /bin/bash 不是 3.x（本机：${ver:-没有}），运行时复现跳过。"
    echo "        种植用例已全跑；这条 bug 只在 bash 3.2 + UTF-8 locale 下触发。"
  else
    # B1 UTF-8 locale 下必须炸
    bad_line="$(mk_bad COUNT "$FW_LP")"
    o="$(env LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 "$BASH3" -c "set -u; COUNT=3; $bad_line" 2>&1)"; rc=$?
    case "$o" in *'unbound variable'*) o_hit=1 ;; *) o_hit=0 ;; esac
    if [ "$rc" -ne 0 ] && [ "$o_hit" -eq 1 ]; then
      PASS=$((PASS + 1)); echo "  PASS: UTF-8 locale 下确实报 unbound variable（exit=${rc}）"
      printf '%s\n' "$o" | sed 's/^/        bash 说：/'
    else
      FAILN=$((FAILN + 1)); echo "  FAIL: UTF-8 locale 下没复现（exit=${rc}，输出：${o}）"
    fi

    # B2 LANG=C 下不炸 —— 这正是 T100 在 env -i 下自测全绿的原因
    o="$(env -i PATH=/usr/bin:/bin LANG=C LC_ALL=C "$BASH3" -c "set -u; COUNT=3; $bad_line" 2>&1)"; rc=$?
    if [ "$rc" -eq 0 ]; then
      PASS=$((PASS + 1)); echo "  PASS: LANG=C 下不触发（exit=0）—— 所以自测必须带 UTF-8 locale 跑"
    else
      FAILN=$((FAILN + 1)); echo "  FAIL: LANG=C 下居然也炸了（exit=${rc}，输出：${o}），规则前提要重查"
    fi

    # B3 加花括号必须真的修好
    good_line="$(mk_good_brace COUNT "$FW_LP")"
    o="$(env LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 "$BASH3" -c "set -u; COUNT=3; $good_line" 2>&1)"; rc=$?
    case "$o" in *'v=3'*) o_hit=1 ;; *) o_hit=0 ;; esac
    if [ "$rc" -eq 0 ] && [ "$o_hit" -eq 1 ]; then
      PASS=$((PASS + 1)); echo "  PASS: 加花括号后 UTF-8 locale 下正常输出（${o}）"
    else
      FAILN=$((FAILN + 1)); echo "  FAIL: 加花括号仍不正常（exit=${rc}，输出：${o}）—— 替代方案是错的"
    fi
  fi

  # ── 清理：送进废纸篓，不用 rm（与 check-approval-selftest.sh 同一约定）──
  if command -v trash >/dev/null 2>&1; then
    trash "$TMP" >/dev/null 2>&1 || true
  else
    python3 -c 'import shutil,sys; shutil.rmtree(sys.argv[1], ignore_errors=True)' "$TMP" 2>/dev/null || true
  fi

  echo ""
  echo "=== 自测：$PASS 通过，$FAILN 失败，$SKIPN 跳过 ==="
  [ "$FAILN" -eq 0 ] || return 1
  return 0
}

# ─────────────────────────────────────────────────────────
# 入口
# ─────────────────────────────────────────────────────────
usage() {
  cat >&2 <<USAGE
用法：
  $(basename "$0") <文件…>       扫描给定 shell 脚本
  $(basename "$0") --self-test   自测（种植正反用例 + 真跑 bash 复现）

退出码：0 = 干净；1 = 有违规；2 = 用法或环境错误
USAGE
}

if [ "$#" -eq 0 ]; then
  usage
  exit 2
fi

if [ "$1" = "--self-test" ]; then
  if [ "$#" -ne 1 ]; then
    echo "✗ --self-test 不接受其它参数" >&2
    exit 2
  fi
  run_self_test
  exit $?
fi

VIOLATIONS="$(scan_files "$@")"
SCAN_RC=$?
if [ "$SCAN_RC" -ne 0 ]; then
  exit 2
fi

if [ -z "$VIOLATIONS" ]; then
  echo "pass"
  exit 0
fi

report_violations "$VIOLATIONS"
exit 1
