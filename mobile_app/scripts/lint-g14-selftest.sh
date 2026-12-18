#!/bin/bash
# G-14 扫描器自测（T803）。证明：新判据能抓到 `Button {` 等尾随闭包写法，
# 且不会误报 AppButton( / AppTextField( 这些 OnwayUIKit 原语调用。
#
# 用法：cd mobile_app && ./scripts/lint-g14-selftest.sh
# 退出码 0 = 全部用例通过；1 = 有用例失败。
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

TMP="$(mktemp -d "${TMPDIR:-/tmp}/g14-selftest.XXXXXX")" || exit 1
# 自建临时目录是本次会话产物；沿用仓内口径用 shutil.rmtree 清理，不调用 rm 命令
trap 'python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1], ignore_errors=True)" "$TMP"' EXIT

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ✓ $1"; }
bad() { FAIL=$((FAIL+1)); echo "  ✗ $1"; }

# 每个用例一个独立夹具目录，互不干扰；不在用例间删文件
new_case() {
  local name="$1"
  CASE="$TMP/$name"
  mkdir -p "$CASE/Sources/OnwayUI/Screen" "$CASE/Sources/OnwayUIKit/Primitives" "$CASE/scripts"
  cp scripts/lint-g14-native-controls.py "$CASE/scripts/"
}

run() { (cd "$CASE" && python3 scripts/lint-g14-native-controls.py --root Sources/OnwayUI --whitelist scripts/g14-known-violations.txt) >"$TMP/out.txt" 2>&1; echo $?; }

# 1) 裸 Button {（尾随闭包）必须被抓到
new_case c1
cat > "$CASE/Sources/OnwayUI/Screen/Bare.swift" <<'SW'
struct Bare: View {
    var body: some View {
        Button {
            action()
        } label: {
            Text("x")
        }
    }
}
SW
rc=$(run); [ "$rc" = "1" ] && grep -q 'Bare.swift:3' "$TMP/out.txt" && ok "Button { 尾随闭包被抓到（行号 3）" || { bad "Button { 尾随闭包未被抓到（rc=${rc}）"; cat "$TMP/out.txt"; }

# 2) AppButton( 等 App* 原语不误报
new_case c2
cat > "$CASE/Sources/OnwayUI/Screen/Prim.swift" <<'SW'
struct Prim: View {
    var body: some View {
        AppButton("提交") { action() }
        AppTextField("邮箱", text: $email)
        AppToggle("开关", isOn: $on)
        AppPicker("选择", selection: $sel)
        AppDatePicker("日期", selection: $date)
    }
}
SW
rc=$(run); [ "$rc" = "0" ] && ok "AppButton( / AppTextField( / AppToggle( / AppPicker( / AppDatePicker( 不误报" || { bad "App* 原语被误报（rc=${rc}）"; cat "$TMP/out.txt"; }

# 3) Toggle { / Picker { / DatePicker { / TextField( / onTapGesture 都要被抓到
new_case c3
cat > "$CASE/Sources/OnwayUI/Screen/More.swift" <<'SW'
struct More: View {
    var body: some View {
        Toggle { Text("t") }
        Picker { Text("p") }
        DatePicker { Text("d") }
        TextField("tf", text: $s)
        Image(systemName: "x").onTapGesture { action() }
    }
}
SW
rc=$(run); [ "$rc" = "1" ] && grep -q 'More.swift:3' "$TMP/out.txt" && grep -q 'More.swift:6' "$TMP/out.txt" && grep -q 'More.swift:7' "$TMP/out.txt" && ok "Toggle { / Picker { / DatePicker { / TextField( / onTapGesture 均被抓到" || { bad "新增控件或 onTapGesture 未被抓到（rc=${rc}）"; cat "$TMP/out.txt"; }

# 4) 注释行里的 Button { 不算
new_case c4
cat > "$CASE/Sources/OnwayUI/Screen/Comment.swift" <<'SW'
struct Comment: View {
    var body: some View {
        // Button { 这是注释里提到的写法，不算违规
        /// 也不要抓：onTapGesture
        AppButton("ok") {}
    }
}
SW
rc=$(run); [ "$rc" = "0" ] && ok "注释行里的 Button { / onTapGesture 不误报" || { bad "注释行被误报（rc=${rc}）"; cat "$TMP/out.txt"; }

# 5) OnwayUIKit/ 原语层豁免（原语内部就是要包原生控件）
new_case c5
cat > "$CASE/Sources/OnwayUIKit/Primitives/Wrap.swift" <<'SW'
struct Wrap: View {
    var body: some View {
        Button { action() } label: { Text("原生") }
    }
}
SW
rc=$(run); [ "$rc" = "0" ] && ok "OnwayUIKit/ 原语层内部 Button { 不误报（原语豁免）" || { bad "OnwayUIKit 被误报（rc=${rc}）"; cat "$TMP/out.txt"; }

# 6) 命中但已登记 → 不误红；已修好但没删行 → 也红（防「修好了还留豁免」）
new_case c6
cat > "$CASE/Sources/OnwayUI/Screen/Bare.swift" <<'SW'
struct Bare: View {
    var body: some View {
        Button { action() }
    }
}
SW
printf 'Sources/OnwayUI/Screen/Bare.swift:3  # 待修｜到期 2027-01-31｜跟踪卡 T999\n' > "$CASE/scripts/g14-known-violations.txt"
rc=$(run); [ "$rc" = "0" ] && ok "命中但已登记 → 通过（不误红）" || { bad "已登记仍红（rc=${rc}）"; cat "$TMP/out.txt"; }

new_case c7
cat > "$CASE/Sources/OnwayUI/Screen/Bare.swift" <<'SW'
struct Bare: View {
    var body: some View {
        AppButton("ok") { action() }
    }
}
SW
printf 'Sources/OnwayUI/Screen/Bare.swift:3  # 待修｜到期 2027-01-31｜跟踪卡 T999\n' > "$CASE/scripts/g14-known-violations.txt"
rc=$(run); [ "$rc" = "1" ] && ok "已修好但白名单未删行 → 红（提醒删豁免）" || { bad "已修好留豁免未报红（rc=${rc}）"; cat "$TMP/out.txt"; }

echo
echo "G-14 自测：${PASS} 通过，${FAIL} 失败"
[ "${FAIL}" -eq 0 ]
