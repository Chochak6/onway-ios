#!/usr/bin/env bash
# 校验所有卡面 acceptance 里引用的分支前缀都在 wf types 白名单内。
# 为什么需要：卡面写死分支名曾 8 次写错类型前缀（fix/T345 实际 feat/T345 等），
# 导致 check 恒红，或 grep -c 输出 0 被误读成「内容全没了」。
# 「命令失败」和「结果为 0」在只看数字时无法区分——派卡时就拦住。

set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# .wf 不进 worktree（被 .gitignore 忽略）：从 git commondir 回到主工作区取配置；
# 在主工作区直接跑时 commondir 即 .git，dirname 后正好是项目根。
GITDIR="$(git -C "$ROOT" rev-parse --git-common-dir 2>/dev/null || echo "$ROOT/.git")"
case "$GITDIR" in
  /*) MAIN_ROOT="$(cd "$(dirname "$GITDIR")" && pwd)" ;;
  *)  MAIN_ROOT="$(cd "$ROOT/$GITDIR/.." && pwd)" ;;
esac
CFG="$MAIN_ROOT/.wf/wf.config.json"
[ -f "$CFG" ] || CFG="$ROOT/.wf/wf.config.json"
TEAM="$ROOT/.team/tasks"

# 找不到配置/卡面 = 门禁未配置，必须失败，不许静默放行（G-29 同类假绿）。
# 只有显式 LINT_TASK_BRANCHES_SKIP=1 的只读预览场景才可跳过，默认关。
if [ "${LINT_TASK_BRANCHES_SKIP:-0}" = "1" ]; then
  echo "跳过（LINT_TASK_BRANCHES_SKIP=1）：不校验卡面分支前缀"
  exit 0
fi
if [ ! -f "$CFG" ]; then
  echo "✗ 门禁未配置：找不到 ${CFG}（白名单缺失，拒绝放行）"
  exit 1
fi
if [ ! -d "$TEAM" ]; then
  echo "✗ 门禁未配置：找不到 ${TEAM}（卡面目录缺失，拒绝放行）"
  exit 1
fi

TYPES="$(python3 -c "import json,sys; print(' '.join(json.load(open(sys.argv[1]))['types']))" "$CFG")"
fail=0

for f in "$TEAM"/*/task.json; do
  [ -f "$f" ] || continue
  while read -r p; do
    [ -z "$p" ] && continue
    if ! printf '%s\n' " ${TYPES} " | grep -q " $p "; then
      echo "✗ $(basename "$(dirname "$f")"): 分支前缀 '$p' 不在 types 白名单（${TYPES}）"
      fail=1
    fi
  done < <(python3 - "$f" <<'PY'
import json, sys, re
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    raise SystemExit(0)
for a in d.get('acceptance') or []:
    cmd = a.get('run') or a.get('command') or ''
    if not isinstance(cmd, str):
        continue
    for m in re.findall(r'origin/([A-Za-z]+)/(?:T\d|[A-Za-z])', cmd):
        print(m)
    for m in re.findall(r'--type\s+([A-Za-z]+)', cmd):
        print(m)
    for m in re.findall(r'git\s+(?:show|diff|log|checkout|switch)\s+(?!origin/)([A-Za-z]+)/', cmd):
        print(m)
PY
  )
done

if [ "$fail" -eq 0 ]; then
  echo "✓ 卡面分支前缀均在白名单内（${TYPES}）"
fi
exit $fail
