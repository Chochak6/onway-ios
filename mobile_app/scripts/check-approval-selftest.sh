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

assert_case() {
  local name="$1" fixture="$2" expect="$3" actual
  python3 "$CHECK" --data "$fixture" >/dev/null 2>&1
  actual=$?

  if [ "$actual" -eq "$expect" ]; then
    echo "PASS: ${name}（退出码 ${actual}）"
    PASS=$((PASS + 1))
  else
    echo "FAIL: ${name}（期望退出码 ${expect}，实际 ${actual}）"
    echo "      ── 实际输出 ──"
    python3 "$CHECK" --data "$fixture" 2>&1 | sed 's/^/      /'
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
FAKE = "bot_fakefakefake"            # 不存在

AUTHOR_MOBILE = """## 身份信息

| 项 | 值 |
|---|---|
| **职业 ID** | Lead 移动端开发 @ `bot_mxdg5ce1tmwxq` |"""

def identity_header(name, bot):
    """身份头三行（与 post-review.py 生成的格式一致）。

    规则 7 要求评论带这个头，所以**除了专门测规则 7 的那个夹具**，
    其余夹具都必须带上 —— 否则它们会被规则 7 先挡掉，
    导致「看起来 PASS、其实是因为别的原因被拒」的假通过。
    """
    return (
        "| 项 | 值 |\n"
        "|---|---|\n"
        f"| **职业 ID** | {name} @ `{bot}` |\n"
        "| **主 Agent ID** | `lead` @ `session-28d6a169-c0bb-46d1-99e2-b7e534b37255` |\n"
        "| **类型** | review |"
    )

def block(approver_name, bot, commit, verdict, with_identity=True):
    head = identity_header(approver_name, bot) + "\n\n---\n\n" if with_identity else ""
    return (
        head
        + "<!-- ONWAY-APPROVE -->\n"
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
    # 9. 有 ONWAY-APPROVE 标记，但评论缺身份头 → 拒绝（规则 7）
    #
    # 这是 T54 新增的一条。它要挡的是最容易的伪造路径：
    # 贴一个标记 + 一个名字就走。没有身份头，就无法确认发言者身份，
    # 而 APPROVER 那行的 bot_id 本来就是自证的。
    "09-no-identity.json": {
        "body": AUTHOR_MOBILE,
        "comments": [block("Senior 移动端开发 1", SENIOR_MOBILE, HEAD, "approve",
                           with_identity=False)],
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

assert_case "无 approve 标记 → 拒绝（规则1）"            "$FIXTURES/01-no-marker.json"        1
assert_case "自审（作者=批准人）→ 拒绝（规则3）"          "$FIXTURES/02-self-review.json"      1
assert_case "跨组（移动端作者+质量批准）→ 拒绝（规则4）"  "$FIXTURES/03-cross-group.json"      1
assert_case "批准后又有新提交 → 拒绝（规则5）"            "$FIXTURES/04-stale-commit.json"     1
assert_case "合法（同组+非作者+commit匹配）→ 通过"        "$FIXTURES/05-valid.json"            0
assert_case "未知角色（不在 roles.json）→ 拒绝（规则2）"  "$FIXTURES/06-unknown-role.json"     1
assert_case "VERDICT=request-changes → 拒绝（规则6）"     "$FIXTURES/07-request-changes.json"  1
assert_case "PR 未填身份信息 → 拒绝"                      "$FIXTURES/08-no-author.json"        1
assert_case "有标记但缺身份头 → 拒绝（规则7）"            "$FIXTURES/09-no-identity.json"      1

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
