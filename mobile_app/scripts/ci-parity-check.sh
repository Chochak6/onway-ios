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
#   # 只检查某个指定的 workflow 文件（自测用，见 ci-parity-selftest.sh）
#   ./scripts/ci-parity-check.sh --ci-yml /path/to/ci.yml
#
# 注意：本脚本只做诊断，不改任何文件。修复动作见 docs/AUTOMATION-STATUS.md。
#
# ─────────────────────────────────────────────────────────────────────
# 2026-12-08 修两处误报（依据：ci.yml 实际内容 + 本人复核）
#
# 误报一：`|| echo 0` 命中的是注释
#   旧判定 `grep -q '|| echo 0' ci.yml` 会把注释里的示例文字当成缺陷。
#   ci.yml 第 125 行确实有一句注释：「用 || echo 0 会变成 "0\n0"」——
#   它是在**解释为什么不能用**，却被判定成「正在用」。
#   真实代码是 `grep -c ... | head -1` + `${COUNT:-0}`，本来就是安全的。
#   → 现在先剥掉 shell 注释再匹配，只认可执行行。
#
# 误报二：只看 tee，不看 pipefail
#   旧判定只要出现 `swift test ... | tee` 就报红，从不看同一个 run 块里
#   有没有 `set -o pipefail`。而 ci.yml 里 pipefail 就写在 tee 上一行，
#   于是这个检查**永远报红**，成了固定噪声。
#   → 现在按 `run:` 块分组，要求「含 | tee 的块内必须有 pipefail」。
#
# 为什么这件事重要：
#   「警告但放行、而且是假警告」是最坏的状态。看两次之后人就开始无视这段
#   输出；到真有缺陷那天它照样被无视。和「假红训练人忽略快照失败」同源。
# ─────────────────────────────────────────────────────────────────────

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(cd "$ROOT/.." && pwd)"

# 默认检查仓库里真正的 ci.yml；--ci-yml 可覆盖（自测夹具用）。
CI_YML="$REPO_ROOT/.github/workflows/ci.yml"
while [ $# -gt 0 ]; do
  case "$1" in
    --ci-yml)
      [ $# -ge 2 ] || { echo "✗ --ci-yml 需要一个路径参数" >&2; exit 2; }
      CI_YML="$2"; shift 2 ;;
    --ci-yml=*)
      CI_YML="${1#--ci-yml=}"; shift ;;
    -h|--help)
      echo "用法: ci-parity-check.sh [--ci-yml <workflow 文件>]"; exit 0 ;;
    *)
      echo "✗ 未知参数: $1" >&2; exit 2 ;;
  esac
done

# 转成绝对路径（后面会 cd 到仓库根）
case "$CI_YML" in
  /*) : ;;
  *) CI_YML="$(cd "$(dirname "$CI_YML")" 2>/dev/null && pwd)/$(basename "$CI_YML")" ;;
esac

cd "$REPO_ROOT"

FAIL=0
WARN=0

hard() { echo ""; echo "  ✗ 云端会硬失败：$1"; echo "    影响：$2"; FAIL=1; }
soft() { echo ""; echo "  ⚠ 云端比本地更严（可能误报）：$1"; echo "    影响：$2"; WARN=1; }
okline() { echo "  ✓ $1"; }

echo "=== 云端 CI 规则在本机重放 ==="
SHOWN_YML="$CI_YML"
case "$SHOWN_YML" in
  "$REPO_ROOT"/*) SHOWN_YML="${SHOWN_YML#"$REPO_ROOT"/}" ;;
esac
echo "    源：$SHOWN_YML"

# ─────────────────────────────────────────────────────────
# 公共工具：从 workflow 中抽出 `run:` 块的**可执行行**
#
# 输出格式：`<块号>\t<该行代码（已剥注释）>`
#
# 为什么必须剥注释：YAML 的 run 块里，`#` 之后是 shell 注释。
# 注释里提到某个反模式（例如解释「为什么不能用 || echo 0」）不代表正在用它。
# 不剥就会把「正确做法的说明」判定成「错误做法本身」。
#
# 为什么必须按块分组：pipefail 与被保护的管线在同一个 shell 里才生效。
# 跨块匹配等于把两条无关的语句凑成一个结论。
#
# 已知局限（写在这里以免下一个人误以为它很聪明）：
#   · 注释剥离是「遇到 ` #` 就截断」，不理解引号。若某行代码的字符串字面量
#     里含 " #"，会被误截。当前 ci.yml 无此情况，自测也不覆盖该场景。
#   · 只解析 `- name:` 之下的 `run:` 块；`with:` / `env:` 里的内容不当作代码。
# ─────────────────────────────────────────────────────────
extract_run_blocks() {
  awk '
    function getindent(s,   i) {
      i = 0
      while (substr(s, i + 1, 1) == " ") i++
      return i
    }
    # 剥 shell 注释：整行注释返回 ""；行内注释从第一个 " #" 处截断。
    function strip_comment(s,   p) {
      if (s ~ /^[[:space:]]*#/) return ""
      p = index(s, " #")
      if (p > 0) return substr(s, 1, p - 1)
      return s
    }
    {
      line = $0
      sub(/\r$/, "", line)
      ind = getindent(line)
      body = substr(line, ind + 1)

      # `run: |` / `run: >` —— 进入块模式
      if (body ~ /^run:[[:space:]]*[|>]/) {
        in_run = 1; run_ind = ind; block++
        next
      }
      # `run: cmd`（单行形式）—— 自成一个块
      if (body ~ /^run:[[:space:]]+/) {
        block++
        txt = body
        sub(/^run:[[:space:]]+/, "", txt)
        txt = strip_comment(txt)
        if (txt != "") print block "\t" txt
        in_run = 0
        next
      }
      if (in_run) {
        if (body == "") next                 # 块内空行
        if (ind > run_ind) {                 # 块内容行
          txt = strip_comment(line)
          if (txt != "") print block "\t" txt
          next
        }
        in_run = 0                           # 缩进回到同级 → 块结束
        block++
      }
    }
  ' "$1"
}

if [ ! -f "$CI_YML" ]; then
  echo ""
  echo "✗ 找不到 workflow 文件：$CI_YML"
  exit 2
fi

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
  WARN=1
else
  okline "规则4 硬编码颜色：两边扫描范围不同但当前均无命中"
fi

# ─────────────────────────────────────────────────────────
# 检查 A：数量断言的 `|| echo 0` 缺陷（只认可执行行）
#
# 缺陷形态：`COUNT=$(grep -c ... || echo 0)`
#   grep -c 零匹配时**仍把 "0" 打到 stdout** 且退出码 1，
#   于是 `|| echo 0` 再补一个 "0" → 变量变成多行 "0\n0"
#   → `[ "$COUNT" -lt 100 ]` 报 integer expression expected，
#     该 if 不成立、step 以 0 退出 → **0 tests 反而判过**。
#
# 正确形态：`grep -c ... | head -1` + `${COUNT:-0}` 兜底。
#
# 判定只看 run 块内的可执行行；注释里提到这个写法不算缺陷。
# ─────────────────────────────────────────────────────────
# 结果放变量里，不落临时文件 —— 少一个要清理的东西就少一处遗漏。
CODE_BLOCKS="$(extract_run_blocks "$CI_YML")"

BAD_ECHO0=$(printf '%s\n' "$CODE_BLOCKS" \
  | awk -F'\t' '$2 ~ /\|\|[[:space:]]*echo[[:space:]]+0/ { printf "        第%d块: %s\n", $1, $2 }')

if [ -n "$BAD_ECHO0" ]; then
  hard "云端数量断言在 0 匹配时会假通过（真代码里出现 || echo 0）" \
       "count 变量变成多行 '0\\n0'，整数比较报错但不 fail → 0 tests 也绿灯"
  echo "$BAD_ECHO0"
else
  okline "数量断言：run 块内未出现 || echo 0（注释里的说明不算）"
fi

# ─────────────────────────────────────────────────────────
# 检查 B：`| tee` 的退出码传播（按 run 块分组判断 pipefail）
#
# 缺陷形态：`swift test ... | tee file` 而同一 shell 里没有 pipefail。
#   管线退出码取最后一个命令（tee）的，swift test 失败被吞 → 测试挂了 CI 绿。
#
# 正确形态：同一个 run 块里有 `set -o pipefail`（或 `bash -o pipefail`、
#   `set -euo pipefail` 等等价写法）。
#
# 判定：逐块判断「有 tee 则必须有 pipefail」，跨块不算数。
# ─────────────────────────────────────────────────────────
BAD_TEE=$(printf '%s\n' "$CODE_BLOCKS" | awk -F'\t' '
  { blk = $1; code = $2
    if (code ~ /\|[[:space:]]*tee([[:space:]]|$)/) { has_tee[blk] = 1; tee_line[blk] = code }
    if (code ~ /(^|[[:space:]])pipefail([[:space:]]|$)/) has_pf[blk] = 1
  }
  END {
    for (b in has_tee)
      if (!(b in has_pf)) printf "        第%s块: %s\n", b, tee_line[b]
  }
')

if [ -n "$BAD_TEE" ]; then
  hard "云端跑测试用 | tee 但同一 run 块里没有 pipefail" \
       "swift test 失败时管线退出码仍是 0 → 测试挂了 CI 却绿"
  echo "$BAD_TEE"
else
  okline "测试退出码传播：所有含 | tee 的 run 块都有 pipefail"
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
