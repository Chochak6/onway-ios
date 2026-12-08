#!/bin/bash
# check-approval.py 的自测
#
# ─────────────────────────────────────────────────────────────────────
# 为什么判定逻辑必须有自测
#
# 这个脚本是「同组 approve 才能合并」的唯一执行者。它自己没有测试时，
# 三类失败在输出上长得一模一样：
#   · 正确工作（合法 → 放行，非法 → 拒绝）
#   · 永远拒绝（连合法 PR 也拒绝 → 所有人绕道走 --no-verify 式的办法）
#   · 永远放行（六条规则写错，什么都过）
#
# 尤其是「永远放行」——它最安静，也最危险：看起来一切正常，
# 直到某天有人发现没批准也能合并，而那时已经合了很多条。
#
# ─────────────────────────────────────────────────────────────────────
# 做法：本地构造夹具喂给 evaluate()，**绝不碰真实 PR 数据**
#
# 任务卡明确要求不许真的去改 PR 数据来测。
# 所以这里把「PR 数据」写成 JSON 文件，用 --data 传进去；
# 判定函数是纯函数，不碰网络，因此可完全离线验证。
#
# 夹具里的 bot_id 取自 docs/team/roles.json 的真实值，
# 这样「同组/跨组」的判定是真的按生产数据在算，不是编的。
# 若哪天 roles.json 改了分组，这些用例会立刻红 —— 那是对的，
# 说明判定依据变了，需要人重新确认。
#
# 用法：
#   cd mobile_app && ./scripts/check-approval-selftest.sh
#   退出码 0 = 全部用例通过
# ─────────────────────────────────────────────────────────────────────

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$SCRIPT_DIR/check-approval.py"

if [ ! -f "$CHECK" ]; then
  echo "✗ 找不到被测脚本：$CHECK" >&2
  exit 1
fi

FIXTURES="$(mktemp -d "${TMPDIR:-/tmp}/approval-selftest.XXXXXX")" || {
  echo "✗ 无法创建临时目录" >&2; exit 1
}

PASS=0
FAILN=0

# 仓库根（给「换目录」夹具用）：从被测脚本位置向上找 mobile_app/Package.swift。
# 不硬编码层级 —— 否则这条夹具自己也会踩同一个坑。
REPO_ROOT_FOR_PROBE="$(
  cd "$(dirname "$CHECK")" && while [ "$PWD" != "/" ]; do
    if [ -d "mobile_app" ] && [ -f "mobile_app/Package.swift" ]; then echo "$PWD"; break; fi
    cd ..
  done
)"
if [ -z "$REPO_ROOT_FOR_PROBE" ]; then
  echo "✗ 无法定位仓库根（向上找 mobile_app/Package.swift 失败）" >&2
  exit 1
fi

# 断言：用例名 / 夹具 / 期望退出码 / 期望规则号（可选）
#
# 为什么要断言规则号（PR #14 评审建议 5，已实测复现）：
#   旧版只比对退出码。而「崩溃」的退出码也是 1 —— 和「正确拒绝」长得一模一样。
#   实测：删掉规则 2 的 `if not approver_id or approver_id not in by_bot` 后，
#   真正的防线变成下一行 `by_bot[approver_id]` 抛 KeyError；
#   Python 未捕获异常退出码也是 1，于是自测仍然 8/8 全绿。
#
#   危害：哪天有人为了「别让脚本崩」把 `by_bot[...]` 改成 `.get(...)`，
#   规则 2 就真的消失了，而自测不会红。规则 2 恰恰是最需要显式存在的一条
#   （未知角色不许静默通过）。
#
#   现在同时断言输出里出现「第 N 条未通过」，把「正确拒绝」和「崩溃误拒」分开。
assert_case() {
  local name="$1" fixture="$2" expect="$3" expect_rule="${4:-}"
  local actual out

  out=$(python3 "$CHECK" --data "$fixture" 2>&1)
  actual=$?

  local ok=1 detail=""

  if [ "$actual" -ne "$expect" ]; then
    ok=0
    detail="期望退出码 ${expect}，实际 ${actual}"
  elif [ -n "$expect_rule" ]; then
    # 拒绝类用例：必须点名是第几条规则，而不是崩溃退出
    if ! printf '%s' "$out" | grep -q "第 ${expect_rule} 条未通过"; then
      ok=0
      detail="期望输出「第 ${expect_rule} 条未通过」，实际没有（可能是崩溃而非正确拒绝）"
    fi
    # 额外确认不是 Python 异常：崩溃会打印 Traceback
    if printf '%s' "$out" | grep -q "Traceback (most recent call last)"; then
      ok=0
      detail="${detail}；输出里有 Traceback（脚本崩溃，不是判定拒绝）"
    fi
  fi

  if [ "$ok" -eq 1 ]; then
    if [ -n "$expect_rule" ]; then
      echo "PASS: ${name}（退出码 ${actual}，第 ${expect_rule} 条）"
    else
      echo "PASS: ${name}（退出码 ${actual}）"
    fi
    PASS=$((PASS + 1))
  else
    echo "FAIL: ${name}（${detail}）"
    echo "      ── 实际输出 ──"
    printf '%s\n' "$out" | sed 's/^/      /'
    FAILN=$((FAILN + 1))
  fi
}

echo "=== check-approval.py 自测 ==="
echo "    被测：scripts/check-approval.py"
echo "    夹具：$FIXTURES"
echo ""

# ─────────────────────────────────────────────────────────────────────
# 一次性生成全部夹具。
#
# 为什么不在 bash 里拼 JSON：评论正文含换行与反引号，
# 在 bash 里拼引号极易出错（第一版就写崩过）。
# 交给 Python 生成，字符串原样保留，不会有意外的转义歧义。
# ─────────────────────────────────────────────────────────────────────
python3 - "$FIXTURES" <<'PY'
import json, os, sys

out = sys.argv[1]
HEAD = "ca57349ea341d66af2922a7378dbb2c9367e09b1"

# 真实 bot_id（取自 docs/team/roles.json）
LEAD_MOBILE = "bot_mxdg5ce1tmwxq"   # Lead 移动端开发，移动端组
SENIOR_MOBILE = "bot_mxdg5ce1cl6ex"  # Senior 移动端开发 1，移动端组
QA1 = "bot_mxdlu5av99ny2"            # 自动化测试工程师 1，质量组
QA2 = "bot_mxdlu5avenk1h"            # 自动化测试工程师 2，质量组
FAKE = "bot_fakefakefake"            # 不存在

AUTHOR_MOBILE = """## 身份信息

| 项 | 值 |
|---|---|
| **职业 ID** | Lead 移动端开发 @ `bot_mxdg5ce1tmwxq` |"""

def block(approver_name, bot, commit, verdict):
    return (
        "<!-- ONWAY-APPROVE -->\n"
        f"APPROVER: {approver_name} @ {bot}\n"
        f"REVIEWED-COMMIT: {commit}\n"
        f"VERDICT: {verdict}"
    )

cases = {
    # 1. 完全没有 approve 标记 → 规则 1
    "01-no-marker.json": {
        "body": AUTHOR_MOBILE,
        "comments": ["LGTM，写得不错，但只是普通评论，没有协议块。"],
    },
    # 2. 自审：作者就是批准人 → 规则 3
    "02-self-review.json": {
        "body": AUTHOR_MOBILE,
        "comments": [block("Lead 移动端开发", LEAD_MOBILE, HEAD, "approve")],
    },
    # 3. 跨组：移动端作者 + 质量组批准 → 规则 4
    "03-cross-group.json": {
        "body": AUTHOR_MOBILE,
        "comments": [block("自动化测试工程师 1", QA1, HEAD, "approve")],
    },
    # 4. 批准后又推了新提交 → 规则 5
    "04-stale-commit.json": {
        "body": AUTHOR_MOBILE,
        "comments": [block("Senior 移动端开发 1", SENIOR_MOBILE, "0" * 40, "approve")],
    },
    # 5. 合法：同组、非作者、commit 匹配 → 通过
    "05-valid.json": {
        "body": AUTHOR_MOBILE,
        "comments": [block("Senior 移动端开发 1", SENIOR_MOBILE, HEAD, "approve")],
    },
    # 6. 未知角色 → 规则 2（不许静默通过）
    "06-unknown-role.json": {
        "body": AUTHOR_MOBILE,
        "comments": [block("我是机器人", FAKE, HEAD, "approve")],
    },
    # 7. VERDICT 是 request-changes → 规则 6
    "07-request-changes.json": {
        "body": AUTHOR_MOBILE,
        "comments": [block("Senior 移动端开发 1", SENIOR_MOBILE, HEAD, "request-changes")],
    },
    # 8. PR 没填身份信息（作者未知）→ 拒绝
    "08-no-author.json": {
        "body": "## 这个 PR 没有填身份信息",
        "comments": [block("Senior 移动端开发 1", SENIOR_MOBILE, HEAD, "approve")],
    },
    # 10. 同一段里「引述」了别人的 approve 字段，把 request-changes 翻成 approve
    #
    # PR #14 评审阻塞 3 的回归夹具。旧解析「逐行赋值、后者覆盖前者」，
    # 只要在一条 RC 评论后面追几行字段，结论就被翻成 approve，
    # 批准人也被改写。修法：字段先到先得。
    "10-field-overwrite.json": {
        "body": AUTHOR_MOBILE,
        "comments": [
            "<!-- ONWAY-APPROVE -->\n"
            f"APPROVER: 自动化测试工程师 2 @ {QA2}\n"
            f"REVIEWED-COMMIT: {HEAD}\n"
            "VERDICT: request-changes\n\n"
            "补充：另一位同事的意见原文是：\n"
            f"APPROVER: Senior 移动端开发 1 @ {SENIOR_MOBILE}\n"
            f"REVIEWED-COMMIT: {HEAD}\n"
            "VERDICT: approve"
        ],
    },
    # 11. 同一 head 上 approve 与 request-changes 并存 → 否决（规则 9）
    #
    # PR #14 评审建议 4：approve 不可撤销。同一 commit 上先 approve 后反悔，
    # 旧逻辑仍放行，而 workflow 不会因评论变化重跑，绿勾会一直挂着。
    "11-rc-overrides-approve.json": {
        "body": AUTHOR_MOBILE,
        "comments": [
            block("Senior 移动端开发 1", SENIOR_MOBILE, HEAD, "approve"),
            block("自动化测试工程师 2", QA2, HEAD, "request-changes"),
        ],
    },
}

for name, data in cases.items():
    payload = {
        "number": 999,
        "body": data["body"],
        "head_sha": HEAD,
        "comments": data["comments"],
    }
    with open(os.path.join(out, name), "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, indent=2)

print(f"已生成 {len(cases)} 个夹具")
PY

echo ""

assert_case "无 approve 标记 → 拒绝（规则1）"            "$FIXTURES/01-no-marker.json"        1  1
assert_case "自审（作者=批准人）→ 拒绝（规则3）"          "$FIXTURES/02-self-review.json"      1  3
assert_case "跨组（移动端作者+质量批准）→ 拒绝（规则4）"  "$FIXTURES/03-cross-group.json"      1  4
assert_case "批准后又有新提交 → 拒绝（规则5）"            "$FIXTURES/04-stale-commit.json"     1  5
assert_case "合法（同组+非作者+commit匹配）→ 通过"        "$FIXTURES/05-valid.json"            0
assert_case "未知角色（不在 roles.json）→ 拒绝（规则2）"  "$FIXTURES/06-unknown-role.json"     1  2
assert_case "VERDICT=request-changes → 拒绝（规则6）"     "$FIXTURES/07-request-changes.json"  1  6
assert_case "PR 未填身份信息 → 拒绝"                      "$FIXTURES/08-no-author.json"        1  3
# 夹具 10 的期望规则号是 6，不是 9 —— 这个细节值得解释：
#   修复前：后段的 approve 字段覆盖 RC → 判定通过（exit 0）。
#   修复后：字段先到先得，RC 保住 → 走规则 6「评审结论是需要修改」。
#   而规则 9 只在「同一 head 上 approve 与 RC 并存」时触发；
#   夹具 10 只有一块（RC 是首次出现，后段那行被忽略），所以不满足 9 的条件。
#   断言 6 恰好证明「覆盖没发生」——如果覆盖了，会是 exit 0 直接失败。
assert_case "同段引述他人字段 → 不覆盖（仍拒）"          "$FIXTURES/10-field-overwrite.json"  1  6
assert_case "同 head 上 RC 否决 approve → 拒绝"          "$FIXTURES/11-rc-overrides-approve.json" 1 9

# ─────────────────────────────────────────────────────────
# 夹具 12：把脚本拷到仓库内**另一个深度**的目录，仍能找到 roles.json
#
# 这条是 PR #14 复审要求的。为什么必须有：
#   修复前 REPO_ROOT 用 `Path(__file__).parents[2]`，按「脚本在
#   mobile_app/scripts/」硬编码。workflow 把它复制到 `.trusted/` 后少一层，
#   指向 workspace 的父目录 → 对所有 PR 永远 exit 2（含完全合规的）。
#   **而自测完全抓不到**，因为自测里脚本一直在原位运行 —— 深度没变，bug 不显现。
#
# 三处必须一起改对，否则这条夹具本身就是假的（第一版三处都错）：
#
#  ① **不能联网**。第一版用真 PR 号 14 跑，于是走 gh api —— 而 workflow 第一步
#     没有 env: GH_TOKEN，干净环境下报 `No such file or directory: 'gh'` 或
#     `gh auth login`。第一步红 → job 红 → 这条 check 对所有 PR 永远红。
#     正是我们花两轮修掉的那类问题，又被自己引进来了。
#     → 改用 `--data` 本地夹具。探针照样要走 find_repo_root 读 roles.json，
#       所以仍然测得到路径逻辑，且零网络依赖。
#
#  ② **判据不能只看退出码 2**。新版「找不到根」走 SystemExit → exit **1**，
#     与「正常拒绝」同为 1。实测：把 find_repo_root 改成永远返回失败，
#     旧判据仍然报 PASS（`exit 1，不是 2`）—— 判别力为零。
#     → 改成断言输出里出现「第 1 条未通过」。那只可能在
#       「roles.json 读到了 + 判定真的跑了」时出现。
#       根找不到时输出是「✗ 找不到仓库根」，断言自然失败。
#
#  ③ **清理不能让目录残留**。第一版在 trash 不可用时（Linux runner 就没有 trash）
#     把 .selftest-depth-probe 留在仓库里，`git status` 会看到莫名其妙的未跟踪目录。
#     → trash 不可用时退化为 Python shutil.rmtree（这是脚本自己的临时目录，
#       不是用户资产；不用 rm 命令，遵守「别用 rm」的规矩）。
# ─────────────────────────────────────────────────────────
PROBE_DIR="$REPO_ROOT_FOR_PROBE/.selftest-depth-probe-$$"
PROBE_FIXTURE="$FIXTURES/12-depth-probe.json"

# 夹具内容：一个**没有任何 approve 标记**的 PR → 必然命中第 1 条。
# 用它而不是真 PR 号，是为了让这条探针不依赖网络与凭据。
cat > "$PROBE_FIXTURE" <<'JSON'
{
  "number": 999,
  "body": "## 身份信息\n\n| 项 | 值 |\n|---|---|\n| **职业 ID** | Lead 移动端开发 @ `bot_mxdg5ce1tmwxq` |",
  "head_sha": "ca57349ea341d66af2922a7378dbb2c9367e09b1",
  "comments": []
}
JSON

rm_probe_dir() {
  if command -v trash >/dev/null 2>&1; then
    trash "$PROBE_DIR" >/dev/null 2>&1 && return 0
  fi
  # 退路：脚本自己刚创建的空目录，用 Python 删（不用 rm 命令）
  python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1], ignore_errors=True)" "$PROBE_DIR" 2>/dev/null || true
}

if mkdir -p "$PROBE_DIR" 2>/dev/null && cp "$CHECK" "$PROBE_DIR/check-approval.py" 2>/dev/null; then
  # 关键：--data 走本地夹具，不联网
  probe_out=$(python3 "$PROBE_DIR/check-approval.py" --data "$PROBE_FIXTURE" 2>&1)
  probe_code=$?

  if printf '%s' "$probe_out" | grep -q "第 1 条未通过"; then
    echo "PASS: 拷到别的目录仍能找到 roles.json（读到 roles.json 并完成判定，第 1 条）"
    PASS=$((PASS + 1))
  else
    echo "FAIL: 拷到别的目录仍能找到 roles.json（没读到 roles.json 或判定没跑，exit ${probe_code}）"
    printf '%s\n' "$probe_out" | sed 's/^/      /'
    FAILN=$((FAILN + 1))
  fi
  rm_probe_dir
else
  echo "FAIL: 拷到别的目录仍能找到 roles.json（无法创建探针目录 $PROBE_DIR）"
  FAILN=$((FAILN + 1))
fi

# ── 清理：送进废纸篓，不用 rm。清理失败不影响测试结论 ──
if command -v trash >/dev/null 2>&1; then
  trash "$FIXTURES" >/dev/null 2>&1 || true
else
  echo "（提示：未找到 trash，夹具目录留在 ${FIXTURES}）"
fi

echo ""
echo "=== 结果：${PASS} 通过，${FAILN} 失败 ==="
if [ "$FAILN" -eq 0 ]; then
  echo "✓ 六条规则判定符合预期"
  exit 0
else
  echo "✗ 有 ${FAILN} 个用例失败 —— 判定逻辑已偏离预期"
  exit 1
fi
