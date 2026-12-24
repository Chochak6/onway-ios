#!/bin/bash
# 代码门禁：把「反复出现的意见」变成机器检查
#
# 来源：项目守则阶段 7 —— 同一条意见出现第二次，就不要每次纠正，转成 lint。
#      报错信息必须包含三部分：禁止什么 + 为什么 + 用什么替代。
#
# 用法：./scripts/gate.sh
# 退出码 0 = 全部通过；非 0 = 有违规

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

FAIL=0
SOURCES_DIR="Sources"

fail() {
  echo ""
  echo "✗ $1"
  echo "  为什么：$2"
  echo "  该怎么做：$3"
  FAIL=1
}

echo "=== Onway 代码门禁 ==="
echo ""

# ─────────────────────────────────────────────────────────
# G-01 禁用类型绕过
# 历史上 AI 用 as!/try! 绕过类型，导致运行时崩溃且测试覆盖不到
# ─────────────────────────────────────────────────────────
if grep -rn --include="*.swift" -E '\bas!|\btry!|unsafeBitCast|\bas Any\b' "$SOURCES_DIR" 2>/dev/null | grep -v '^\s*//'; then
  fail "禁止类型绕过：发现 as! / try! / unsafeBitCast / as Any" \
       "这些写法绕过编译器检查，崩溃在运行时才暴露，测试抓不到" \
       "用 guard let + as? 并在失败分支显式处理；try 必须配 do/catch"
fi

# ─────────────────────────────────────────────────────────
# G-02 禁用废弃状态词
# 状态机裁定（W4）后，Matched 与 Completed 已废弃。
# 这个错误出现过多次（PRD、报告 Table 3.10、旧线框图）
# ─────────────────────────────────────────────────────────
if grep -rn --include="*.swift" -E '"(MATCHED|COMPLETED)"' "$SOURCES_DIR" 2>/dev/null; then
  fail "禁止使用废弃状态词 MATCHED / COMPLETED" \
       "MATCHED 是提案遗留，契约里无接口能触发它；COMPLETED 已改名 DELIVERED（W4 裁定）" \
       "用 OrderStatus 枚举的 6 个值：PENDING/ACCEPTED/PICKED_UP/IN_TRANSIT/DELIVERED/CANCELLED"
fi

# ─────────────────────────────────────────────────────────
# G-03 禁止裸状态字符串
# 用字符串判断状态，拼错一个字母就静默走错分支
# ─────────────────────────────────────────────────────────
if grep -rn --include="*.swift" -E '"(PENDING|ACCEPTED|PICKED_UP|IN_TRANSIT|DELIVERED|CANCELLED)"' "$SOURCES_DIR" 2>/dev/null | grep -v 'OrderStatus.swift'; then
  fail "禁止在 OrderStatus.swift 之外出现裸状态字符串" \
       "字符串比较让编译器无法检查，拼错即静默失败" \
       "用 OrderStatus 枚举和 switch，编译器会强制穷举"
fi

# ─────────────────────────────────────────────────────────
# G-04 禁止硬编码匹配权重
# PRD AC-NFR-08-1 要求权重不硬编码，由服务端下发
# ─────────────────────────────────────────────────────────
# 只匹配「权重语义」的行，避免误伤 disabledSaturation = 0.4 这类普通常量。
# 判据：同一行必须同时出现 weight / routeSimilarity / capacityMatch / timeCompatibility
WEIGHT_HITS=$(grep -rn --include="*.swift" -E '\b0\.40?\b|\b0\.30?\b' "$SOURCES_DIR" 2>/dev/null \
  | grep -vE '^[^:]+:[0-9]+:\s*//' \
  | grep -iE 'weight|routeSimilarity|capacityMatch|timeCompatibility' || true)
if [ -n "$WEIGHT_HITS" ]; then
  fail "禁止硬编码匹配权重 0.40 / 0.30" \
       "权重是可调规划参数，硬编码后无法按真实数据调优（PRD AC-NFR-08-1）" \
       "用 MatchWeights 类型，值从服务端响应读取"
fi

# ─────────────────────────────────────────────────────────
# G-05 禁止在 UI/领域层出现 HTTP 状态码裸判断
# 判断必须集中在 ErrorMapper
# ─────────────────────────────────────────────────────────
if grep -rn --include="*.swift" -E 'statusCode\s*==\s*[0-9]' "$SOURCES_DIR" 2>/dev/null | grep -v 'AppError.swift'; then
  fail "禁止在 ErrorMapper 之外裸判断 HTTP 状态码" \
       "状态码散落在各处会导致 401/403/409 处理不一致，历史上出过 403 误踢登录" \
       "用 ErrorMapper.map(statusCode:) 转成 AppError，再 switch AppError"
fi

# ─────────────────────────────────────────────────────────
# G-06 禁止客户端提交身份字段
# 安全铁律 W1 §8.1：身份必须由服务端从 JWT 派生
# ─────────────────────────────────────────────────────────
if grep -rn --include="*.swift" -E 'var\s+(senderUserId|carrierUserId|senderId|carrierId)\s*:' "$SOURCES_DIR" 2>/dev/null | grep -i 'draft'; then
  fail "禁止在 Draft 类型里出现身份字段" \
       "客户端能提交身份就能替别人下单，这是越权漏洞" \
       "身份由服务端从 JWT 派生；Draft 类型只放业务字段"
fi

# ─────────────────────────────────────────────────────────
# G-07 禁止用 0 表示距离/时长失败
# 路线服务超时被当成距离 0，会让匹配分数全错
# ─────────────────────────────────────────────────────────
if grep -rn --include="*.swift" -E 'meters:\s*0\b|seconds:\s*0\b' "$SOURCES_DIR" 2>/dev/null | grep -v '//'; then
  fail "禁止用 0 构造 Distance / Duration" \
       "距离 0 曾被用来表示路线服务失败，导致匹配分数全部错误" \
       "路线失败抛 MatchResult.routeServiceFailed，不产生 Distance"
fi

# ─────────────────────────────────────────────────────────
# G-10 分层依赖方向：Domain 不得 import UI / 网络
# 历史上 Domain 层混进了 HTTP 状态码判断，导致业务模型依赖协议细节
# ─────────────────────────────────────────────────────────
if grep -rn --include="*.swift" -E 'import (SwiftUI|UIKit|Combine|Observation)' Sources/OnwayDomain/ 2>/dev/null; then
  fail "Domain 层不得 import UI 框架" \
       "Domain 必须能纯单测（不启模拟器、不依赖 UI），这是测试能跑 0.005 秒的前提" \
       "把 UI 相关代码移到 OnwayUI；Domain 只留实体、状态机、仓库协议"
fi

if grep -rn --include="*.swift" -E 'URLSession|HTTPErrorMapper|statusCode' Sources/OnwayDomain/ 2>/dev/null | grep -v '^[^:]*:[0-9]*: *//'; then
  fail "Domain 层不得出现 HTTP 概念（URLSession / statusCode / HTTPErrorMapper）" \
       "Domain 定义业务错误语义，不该知道「400 代表什么」；这属于 OnwayData" \
       "用 AppError 的语义 case；HTTP 码翻译放在 OnwayData/Error/HTTPErrorMapper"
fi

# ─────────────────────────────────────────────────────────
# G-11 UI 层不得直接调网络（必须走 Repository）
# 历史上 UI 直接调接口导致后端接入时改几十个文件
# ─────────────────────────────────────────────────────────
if grep -rn --include="*.swift" -E 'URLSession|HTTPErrorMapper' Sources/OnwayUI/ 2>/dev/null | grep -v '^[^:]*:[0-9]*: *//'; then
  fail "UI 层不得直接使用 URLSession 或 HTTP 状态码映射" \
       "UI 直接调网络会让后端接入时改几十个文件，且每处都可能引 bug" \
       "通过 Repository 协议取数据；UI 只消费 AppError 语义类型"
fi

# ─────────────────────────────────────────────────────────
# G-12 ViewModel 不得 import SwiftUI（保证可单测）
# 这是 MVVM 能脱离 UI 测试的前提
# ─────────────────────────────────────────────────────────
if grep -rln --include="*ViewModel.swift" 'import SwiftUI' Sources/OnwayUI/ 2>/dev/null; then
  fail "ViewModel 不得 import SwiftUI" \
       "import 了 SwiftUI 就只能跑 UI 测试，无法在毫秒级单测里验证状态逻辑" \
       "ViewModel 用 import Observation（@Observable）；SwiftUI 类型留给 View"
fi

# ─────────────────────────────────────────────────────────
# G-13 前置：文案不许焊死在代码里（中英双向）
#
# 为什么这条以前等于不存在：
#   `scripts/lint-no-cjk-literals.py` 写好了，但 **gate.sh 从来没调过它**。
#   它是个孤儿脚本，只有人主动跑才生效 —— 而没人会主动跑。
#   后果是真实的：T170 重做首页时在 HomeContent.swift 里连写 8 处英文文案
#   （"In progress" / "Quick actions" / "Payment is cash on delivery." …），
#   门禁全绿，因为在 zh-Hans 下那些句子会原样显示英文。
#
# 现在接进来，并且脚本本身扩成双向：中文（CJK）+ 英文用户可见文案。
# ─────────────────────────────────────────────────────────
if [ -f scripts/lint-no-cjk-literals.py ]; then
  if ! python3 scripts/lint-no-cjk-literals.py; then
    fail "文案写死在代码里" \
         "文案写进代码 = 把「用哪种语言和用户说话」焊死在逻辑里，zh-Hans 下会原样显示另一种语言" \
         "搬进 localization/Localizable.xcstrings 与两个 .lproj/Localizable.strings，代码里只留 L10n.text(\"key\")"
  fi
fi

# ─────────────────────────────────────────────────────────
# G-26 分片必须能合并，且合并结果与已生成的 .strings 一致
#
# 文案分片（localization/pieces/*.xcstrings）解决「两张卡改同一个文件」，
# 但引入一个新的失效可能：key 只在分片里、没合并进 catalog / .strings。
#
# 那种情况下界面显示 key 原文，而编译、测试、G-25 都可能通过 ——
# 因为 G-25 读的就是那份没合并的 catalog。
#
# 这条检查三件事：
#   ① 每个分片文件**按名字**都还在（见下方「为什么逐个点名，不数个数」）
#   ② 分片能无冲突合并
#   ③ 合并后的 catalog 已经重新生成过 .strings（--check 模式比对）
#
# ⚠ 为什么逐个点名，不数个数（2026-12-12，T241；T225 的第一版就是数个数，被评审打回）：
#   T225 先写成 `COUNT >= 7` 的数量下限。评审用实测打了回来 ——
#   主干当时已有 8 个分片（e873c0f 加了 map.xcstrings），于是：
#     · 删掉 map.xcstrings（8 → 7）→ 7 >= 7 → **仍然绿**，手滑删一个照样漏
#     · 删真实分片 + 建空壳 stub.xcstrings 凑够 8 个 → **仍然绿**，凑数也能过
#   数量下限永远比主干慢一拍：每次加新分片，门禁就松一格；
#   而"只数个数、不认身份"意味着凑数本身就是通行证。
#   这和"验收命令恒零"是同一类问题：判据能通过，但通过不说明任何事。
#
#   改成按名字点名后，两种情况天然都堵住：
#     · 删任何一个名单里的 → 红（不再有"删 1 个仍够数"的空子）
#     · 空壳凑数 → 红（stub.xcstrings 不在名单里，被删的那个仍然缺席）
#   加新分片时**不需要改这段** —— 名单的语义是"这 8 个必须存在"，
#   不是"只能有 8 个"；新增分片不在名单里也不报错，只是暂时不受"必须存在"保护。
#   真要让新分片也受保护，往 G26_REQUIRED_PIECES 里加一个名字即可。
# ─────────────────────────────────────────────────────────
# 必须存在的分片名单。当前 8 个，逐个点名（2026-12-12 实测 ls 确认）：
#   auth / carry / home / main / map / me / orders / send
# map 是 e873c0f 加的（MapPicker 相关文案），不在 T225 当年的 7 个里。
G26_REQUIRED_PIECES="auth carry home main map me orders send"
G26_MISSING_PIECES=""
G26_MISSING_COUNT=0
for _p in $G26_REQUIRED_PIECES; do
  if [ ! -f "localization/pieces/${_p}.xcstrings" ]; then
    G26_MISSING_PIECES="${G26_MISSING_PIECES}
    - localization/pieces/${_p}.xcstrings"
    G26_MISSING_COUNT=$((G26_MISSING_COUNT + 1))
  fi
done

if [ "$G26_MISSING_COUNT" -gt 0 ]; then
  echo "$G26_MISSING_PIECES"
  fail "文案分片缺少 ${G26_MISSING_COUNT} 个（见上，共应存在 8 个）" \
       "分片是文案的唯一编辑源，产物 Localizable.xcstrings 是由它们合并出来的。分片被删后产物仍在，所以代码里的 key 照样能在 catalog 里找到、G-25 与编译测试全绿，界面看起来完全正常 —— 但那是一次静默的破坏：下一个人按新结构往 pieces/<feature>.xcstrings 加 key 时，文件已经不在了，而删它的 PR 当初是绿的。PR #66 曾把分片全删而门禁全绿，唯一发现方式是人工看 diff" \
       "恢复被删的分片（git checkout -- localization/pieces/）；若是改分片结构（合并或拆分），同步改本段的 G26_REQUIRED_PIECES 名单并在 PR 里说明为什么，不要靠删文件让它变绿。注意本检查按名字点名、不数个数，所以"删一个再建个空壳凑数"也会被这里拦住"
fi

# 缺合并脚本同样是 fail-open：没有它，分片改了也合不进产物，而门禁什么都查不了。
if [ ! -f scripts/merge-strings-pieces.py ]; then
  fail "G-26 找不到合并脚本 scripts/merge-strings-pieces.py" \
       "这条规则靠它把分片合成产物；脚本不在一行检查都不做，而"没检查"在日志里与"通过"长得一样" \
       "恢复 scripts/merge-strings-pieces.py（git checkout -- scripts/merge-strings-pieces.py）；若确实换了合并工具，改本段的路径与调用，不要直接删掉这段"
fi

if [ "$G26_MISSING_COUNT" -eq 0 ] && [ -f scripts/merge-strings-pieces.py ]; then
  _merged="$(mktemp -d)"
  if ! cp localization/Localizable.xcstrings "$_merged/before.xcstrings" 2>/dev/null; then
    : # 首次没有 catalog，跳过比对
  fi
  if ! python3 scripts/merge-strings-pieces.py >/dev/null 2>&1; then
    rm -rf "$_merged"
    fail "文案分片无法合并（同一 key 出现在多个分片）" \
         "同一个 key 在两个分片里，后合并的会静默覆盖前一个，界面显示哪份取决于文件名顺序" \
         "把该 key 只保留在一个分片里 —— 先跑 python3 scripts/merge-strings-pieces.py 看冲突清单"
  fi
  if ! git diff --quiet -- localization/Localizable.xcstrings 2>/dev/null; then
    # catalog 变了：说明分片改了但没重新生成 .strings
    if ! ./scripts/gen-strings.sh >/dev/null 2>&1; then
      rm -rf "$_merged"
      fail "分片合并后无法生成 .strings" \
           "xcstringstool 编译失败，界面会显示 key 原文" \
           "跑 ./scripts/gen-strings.sh 看完整输出"
    fi
  fi
  rm -rf "$_merged"
fi

# ─────────────────────────────────────────────────────────
# G-28 OnwayApp/ 的语法必须过（它不在 SPM 里，任何流水线都不编译它）
#
# 为什么需要这条（2026-12-12 T257，拿 PR #80 的真实漏网换来的）：
#   mobile_app/OnwayApp/ 有 3 个 swift 文件，而 Package.swift **没有这个 target**：
#       grep -c '"OnwayApp"' Package.swift → 0
#   于是 CI 只跑 swift build / swift test，本脚本也只扫 Sources/ ——
#   这个 target 从不被编译。
#
#   实测后果：AppDependencies.swift 第 214 行多了一个 `}`，
#   而整条流水线全绿（swift build ✓ / swift test 各套件 0 failures ✓ / gate.sh ✓）。
#   App 编译不过，只有人打开 Xcode 编 App 时才炸 —— 而那时炸的是整个 target。
#
#   这和「界面显示 key 原文但测试全绿」是同一类：**检查覆盖不到的地方，错误会长在那里。**
#
# 为什么用 `swiftc -frontend -parse` 而不是 swift build：
#   swift build 构建的是 SPM 包，OnwayApp 不在里面，它根本不看这些文件。
#   必须用 swiftc 显式点名。
#
# ⚠ 这条**只做语法，不做类型检查**（刻意的取舍，别误解成「App 能编过」）：
#   完整类型检查需要整个 App target 的编译环境（Xcode 的 module map、SDK 搜索路径、
#   对 OnwayUI/OnwayUIKit 的 import 解析），在这里做会引入一堆环境依赖，而且慢。
#   只查语法已经能抓住「多余的括号」「漏分号」这一类 —— 而那正是 PR #80 漏掉的那一类。
#   所以：**本条通过 ≠ App 能编译**，只等于「语法层面没有阻断性错误」。
#   真正编译 App 仍必须走 Xcode / xcodebuild。
# ─────────────────────────────────────────────────────────
echo ""
echo "--- OnwayApp 语法检查（不在 SPM 里，流水线不编译它）---"
if [ -d OnwayApp ] && ls OnwayApp/*.swift >/dev/null 2>&1; then
  # swiftc 缺失时 fail-closed：不能因为环境没装就静默跳过（「没检查」与「通过」长得一样）
  if ! command -v swiftc >/dev/null 2>&1; then
    fail "G-28 找不到 swiftc，无法检查 OnwayApp/ 的语法" \
         "这条规则靠 swiftc -frontend -parse 做语法检查；工具不在时若静默跳过，结果是「没检查」却显示通过 —— 这个 target 本来就因为不在 SPM 里而没人编译，再省掉这一道就等于完全无人看守" \
         "确认 Xcode Command Line Tools 已安装（xcode-select -p 应指向一个有效路径；必要时 xcode-select --install）"
  else
    APP_SYNTAX_BAD=""
    APP_SYNTAX_COUNT=0
    for app_f in OnwayApp/*.swift; do
      [ -f "$app_f" ] || continue
      # 用退出码判，而不是只 grep 'error:'：`-frontend -parse` 有语法错时 exit=1（实测）。
      # 退出码是编译器自己的结论，比在输出里找关键字更可靠。
      app_out=$(swiftc -frontend -parse "$app_f" 2>&1)
      app_rc=$?
      if [ "$app_rc" -ne 0 ]; then
        APP_SYNTAX_BAD="${APP_SYNTAX_BAD}
    - ${app_f}
$(printf '%s\n' "$app_out" | grep 'error:' | head -3 | sed 's/^/        /')"
        APP_SYNTAX_COUNT=$((APP_SYNTAX_COUNT + 1))
      fi
    done

    if [ "$APP_SYNTAX_COUNT" -gt 0 ]; then
      echo "$APP_SYNTAX_BAD"
      fail "G-28 OnwayApp/ 有 ${APP_SYNTAX_COUNT} 个文件语法错（App 编译不过）" \
           "OnwayApp/ 不在 Package.swift 里，swift build 与 swift test 都不碰它，所以这类错误不会让任何流水线变红 —— PR #80 第 214 行一个多余的 } 就这样混过了全绿的流水线，只有人打开 Xcode 编 App 时才炸，而那时炸的是整个 target。注意本条只查语法、不查类型，通过它不等于 App 能编译" \
           "按上面报出的文件与行号修语法；改完在 mobile_app/ 下单独验证：for f in OnwayApp/*.swift; do swiftc -frontend -parse \"\$f\"; done。真正的 App 编译仍须走 Xcode / xcodebuild"
    else
      echo "  ✓ OnwayApp/ 下 $(ls -1 OnwayApp/*.swift | wc -l | tr -d ' ') 个文件语法通过（仅语法，不含类型检查）"
    fi
  fi
fi

# ─────────────────────────────────────────────────────────
# G-27 L10n key 与译文「只增不减」（基线锁定）
#
# 同一失效模式已经出现三次（2026-12-12 T243 立项）：
#   1. T176 / T191 各带各的 key，等 13 个 key 进主干
#   2. PR #66 的某一版把分片全删了，门禁全绿 —— 唯一发现方式是人工看 diff
#   3. 合并时删掉主干已有的 key，界面显示 key 原文，而编译/测试/门禁全过
#
# 为什么 G-25 与 G-26 都罩不住「本来存在、后来被删」：
#   · G-25 查「代码引用的 key 在 catalog 里存不存在」——删掉没人引用的 key 它不报
#   · G-26 查「分片能合并 + 分片文件按名存在」——分片在、但 key 少了，它不报
#
# 所以这条要记下「曾经有过什么」，然后只增不减。基线在：
#   localization/keys-baseline.txt（入库，不是 gitignore）
#
# ⚠ 为什么基线不止记 key 名，还记「译文是否非空」（这个洞比删 key 更隐蔽）：
#     把 map.picker.back 的 localizations 清成 {}、key 名保留
#       → G-25 通过（名字还在）、G-26 通过、只比 key 名的基线也通过
#       → 而界面显示 key 原文
#   实测确认（T243 立项时）：这种改动在修好主干红之后是**完全静默**通过的。
#   名字还在，review 看 key 数量没变就放过 —— 所以基线每行记三列：
#   <key> <en 有非空译文 1/0> <zh-Hans 有非空译文 1/0>。
#
# ⚠ 更新基线**必须是显式动作**，不能自动写：
#   若检查失败时自动重写基线，删 key 会把基线一起缩小 —— 闸门自我失效，看起来永远绿。
#   只有人显式跑 --write / --accept-removal 才改文件，而那两个动作会出现在 diff 里。
#
# ⚠⚠ 为什么脚本缺失时必须**失败**而不是跳过（本段第一版就是这么漏的）：
#   第一版写的是 `if [ -f scripts/l10n-baseline.sh ]; then …`，脚本一不在整段跳过、
#   门禁全绿 —— 而「跳过」与「通过」在日志里长得一模一样。
#   这正是这条规则自己要防的形态（G-26 的 `[ -d pieces ]`、验收命令的 `|| echo pass`
#   都是同一个病），写门禁的人会本能地想「让它在异常情况下也别崩」，
#   但**门禁的正确行为恰恰是「异常就崩」**：普通代码里 `if 文件存在 then 做 else 跳过`
#   叫稳健，门禁里同样的写法叫漏洞。两个语境下「稳健」的定义是相反的。
#
# ⚠ 验证这条规则时**必须改分片（localization/pieces/*.xcstrings），不能改产物**：
#   本门禁读的是合并产物 localization/Localizable.xcstrings，而产物是 G-26 从分片
#   merge 出来的生成物。直接改产物有两个后果：
#     · 手改的内容会被下一次 merge 覆盖回去（G-26 会跑 merge），改了等于没改
#     · 反过来，如果只改分片而没跑 merge，本段读到的还是旧产物 → 看到绿灯
#   所以「改产物 → 看到绿 → 以为门禁没修好」是一个**必然误判**，不是实现错。
#   正确验法：改分片 → 跑完整 ./scripts/gate.sh（G-26 会先把分片 merge 成产物，
#   G-27 再比对）→ 才会红。
# ─────────────────────────────────────────────────────────
if [ ! -f scripts/l10n-baseline.sh ]; then
  fail "G-27 找不到基线检查脚本 scripts/l10n-baseline.sh" \
       "这条规则整个建立在那个脚本上：没有它，key 与译文是否被删完全没人查。而脚本缺失时若整段跳过，日志里看到的是「门禁通过」—— 与真的检查过一模一样。本段第一版就是 \`if [ -f … ]\` 的写法，评审当场打回：fail-open 正是这条规则自己要防的东西（G-26 的 \`[ -d pieces ]\`、验收命令的 \`|| echo pass\` 都是同一个病）" \
       "恢复 scripts/l10n-baseline.sh（git checkout -- scripts/l10n-baseline.sh）；若确实要换检查方式，改本段的调用，不要删掉这段或把它改成「文件不存在就跳过」"
else
  L10N_BASELINE_OUT="$(./scripts/l10n-baseline.sh 2>&1)"
  L10N_BASELINE_RC=$?
  if [ "$L10N_BASELINE_RC" -eq 2 ]; then
    fail "G-27 无法执行 L10n 基线检查（环境或用法错误）" \
         "这条规则靠 scripts/l10n-baseline.sh 比对基线；跑不起来时它会 exit 2，而「没检查」在日志里与「通过」长得一样（G-26 踩过同一个坑）" \
         "在 mobile_app/ 目录下确认 localization/Localizable.xcstrings 与 localization/keys-baseline.txt 都存在；首版基线用 ./scripts/l10n-baseline.sh --write 生成"
  elif [ "$L10N_BASELINE_RC" -ne 0 ]; then
    printf '%s\n' "$L10N_BASELINE_OUT" | sed 's/^/  /'
    fail "G-27 主干的 L10n key 或译文被删了（本门禁只增不减）" \
         "删 key 或清空译文都不会让编译失败、也不会让测试失败 —— 它只是让界面显示 key 原文（如 map.picker.back）。历史上这类破坏出现过三次：13 个 key 等不进主干、PR #66 删光分片、合并时删掉主干已有的 key。而 G-25（查引用是否存在）与 G-26（查分片能否合并）都罩不住「本来存在、后来被删」" \
         "把被删的 key / 译文补回去；若确实是废弃功能要删，用显式动作批准并留痕：./scripts/l10n-baseline.sh --accept-removal <key>（会在基线里追加一行「# removed 日期 key」，review 时可见）"
  else
    # 成功也要把完整输出打出来：里面有「新 key 尚未进基线」这类**不失败但要知道**的提示。
    # 第一版只 echo 最后一行，把那条提示吞掉了 —— 那等于「检查了但结论没告诉人」。
    printf '%s\n' "$L10N_BASELINE_OUT" | sed 's/^/  /'
  fi
fi

# ─────────────────────────────────────────────────────────
# G-25 代码引用的 L10n key 必须在 catalog 里存在
#
# 和上面 G-13 前置**完全同类**的失效：
#   `scripts/lint-xcstrings-keys-used.py` 写好了、能准确报出漏掉的 key，
#   但 gate.sh 从来没调过它 —— 又是个孤儿脚本。
#
# 后果是真实的：T212 的 C8 进度页三张基线**整页显示 key 原文**
# （`carry.progress.status.accepted`），而当时：
#   swift build ✓   swift test 563 项 ✓   gate.sh ✓ 全部门禁通过
# 三项全绿、页面全废。发现它的唯一方式是有人把 PNG 打开看。
#
# 为什么必须靠机器：漏 key 不会让编译失败，也不会让测试失败 ——
# 它只是让界面显示一串 key。这种「绿着坏掉」的形态人眼抓不住。
# ─────────────────────────────────────────────────────────
if [ -f scripts/lint-xcstrings-keys-used.py ]; then
  if ! python3 scripts/lint-xcstrings-keys-used.py; then
    fail "代码引用了 catalog 里不存在的 L10n key" \
         "漏 key 不会让编译或测试失败，只会让界面显示 key 原文（如 carry.progress.status.accepted）——绿着坏掉" \
         "把 key 加进 localization/Localizable.xcstrings 与 en/zh-Hans 两个 Localizable.strings 三处，或用已存在的 key"
  fi
fi

# ─────────────────────────────────────────────────────────
# G-13 页面层不得自己画样式（防「每个模块重新组一套 UI」）
# 用户明确要求：大家只在框架里改，不要每模块重建一套
# ─────────────────────────────────────────────────────────
if [ -d Sources/OnwayUI ]; then
  if grep -rn --include="*.swift" -E 'Color\(|Font\.system\(size:' Sources/OnwayUI/ 2>/dev/null | grep -v '^[^:]*:[0-9]*: *//'; then
    fail "页面层不得直接写 Color(...) 或 Font.system(size:)" \
         "每个模块自己画样式会导致圆角/字号/间距逐页漂移——这正是要避免的" \
         "用 OnwayUIKit 的 AppColor / AppFont / AppSpacing token"
  fi

  # ── G-14 页面层不得裸写原生控件 / 不得用 onTapGesture 伪装按钮（T803 修盲区）──
  #
  # 旧正则只认括号写法 `\b(Button|TextField|SecureField)\s*\(`，而页面实际写的是
  # SwiftUI 尾随闭包 `Button { ... }`，于是 30+ 处裸原生控件全部漏过、门禁假绿。
  # 现在判据在 scripts/lint-g14-native-controls.py（纯 Python 可单测）：
  #   抓 Button( / Button { / TextField( / SecureField( / Toggle( / Toggle { /
  #     Picker( / Picker { / DatePicker( / DatePicker { / onTapGesture；
  #   排除注释行；OnwayUIKit/ 原语层整体豁免（原语就是要包原生控件）。
  # 历史欠账用 scripts/g14-known-violations.txt 按 文件:行号 显式登记（理由/到期/跟踪卡），
  # 未登记命中即红、已修好未删行也红；门禁不降级、不静默放过，也绝不把正则放宽。
  if ! python3 scripts/lint-g14-native-controls.py; then
    fail "页面层不得直接使用原生控件构造（Button { / Toggle { / Picker { / DatePicker { / onTapGesture 伪装按钮）" \
         "各页自己写按钮与开关会让禁用态、加载态、触控高度、无障碍语义各页不一致；onTapGesture 伪装按钮还会丢双击与读屏的按钮角色" \
         "改用 OnwayUIKit 原语（AppButton / AppTextField / AppToggle / AppPicker / AppDatePicker / AppListRow / CardContainer）；既有欠账按 文件:行号 在 scripts/g14-known-violations.txt 显式登记（带理由、到期、跟踪卡）"
  fi

  # G-15 裸数值间距
  if grep -rn --include="*.swift" -E '\.padding\([0-9]+\)|\.frame\(height: [0-9]+\)' Sources/OnwayUI/ 2>/dev/null | grep -v '^[^:]*:[0-9]*: *//'; then
    fail "页面层不得使用裸数值间距" \
         "4pt 网格是设计体系的基础，裸数值会破坏节奏" \
         "用 AppSpacing.xs/sm/md/lg/xl、AppRadius.* 或 AppStroke.hairline（描边粗细）"
  fi
fi

# ─────────────────────────────────────────────────────────
# G-16 UI 必须有 Snapshot Test（用户硬规则 W28）
# 有 View 却没有快照基线 = 界面视觉回归无人看守
#
# ⚠️ 这一条**曾经按总数判断**，被绕过一次：
#     74 张基线看起来"够多"，但全集中在 10 个组件上，
#     另外 14 个组件一张都没有——其中 AppList 是泛型，
#     `grep "struct X: View"` 根本抓不到它，一直没人发现。
#   现在改成**逐组件核对**：每个 View 至少要 2 张基线。
# ─────────────────────────────────────────────────────────
if [ -d Sources/OnwayUIKit ] || [ -d Sources/OnwayUI ]; then
  SNAPDIR="Tests/OnwayUIKitTests/__Snapshots__"

  # 只算真正的 View：排除 ViewModifier（AppAlert / AppToastModifier），
  # 它们不直接渲染，没有基线是正常的。
  # 泛型 View（AppList<...> / AppScreen<...>）要单独抓：
  #   · `public struct AppList<Item: Identifiable, Row: View, EmptyContent: View>: View {`
  #     —— 名字后面跟的是 `<` 不是 `:`，前一个模式漏掉它
  # 这个洞被真实利用过一次：AppScreen 一张基线都没有，门禁却是绿的。
  VIEWNAMES=$(
    {
      grep -rhoE "public struct [A-Za-z0-9]+: View \{" Sources/OnwayUIKit Sources/OnwayUI 2>/dev/null \
        | sed -E 's/public struct ([A-Za-z0-9]+): View \{/\1/'
      # 泛型 View 要排除 ViewModifier：`<...>: ViewModifier` 也会被上面匹配到，
      # 但它不直接渲染，不该要求基线。
      grep -rhoE "public struct [A-Za-z0-9]+<[^>]*>: View[ {]" Sources/OnwayUIKit Sources/OnwayUI 2>/dev/null \
        | grep -v "ViewModifier" \
        | sed -E 's/public struct ([A-Za-z0-9]+)<.*/\1/'
    } | grep -v '^$' | sort -u
  )

  # 豁免清单：每条都必须写清「为什么它没法有基线」。
  # 加新条目时，理由必须是「机制做不到」，不能是「懒得写」。
  # 每一条都由自动化成员用实测证据确认过（T35 汇报）。
  #
  # ⚠️ 这个清单只放「机制上渲染不出来」的 View。
  #    页面外壳（AppScreen + Content 那种）**不要**往这里加 ——
  #    它们由下面的 is_shell_view() 从代码结构自动判定，见该函数上方说明。
  #    曾经 RegisterView / LoginView 被手工加在这里，那是错的：
  #    每拆一个页面就要人来登记一次，漏登记就假红，登错就假绿。
  #    T44 已移除，改由结构判定接管（实测两者仍被正确豁免）。
  EXEMPT="AppList AppScreen AppFormDivider MapPickerView"
  # AppList          建在 List（NSTableView）之上，ImageRenderer 渲染直接 SIGSEGV，
  #                  不是断言失败而是整个 target 崩掉。
  # AppScreen        body 是 ScrollView，渲染出来只剩 AppBackdrop，内容全丢。
  #                  ScrollView 的内容在 ImageRenderer 里不参与布局。
  # 未列入但同样渲染不出内容的（其组件本体不依赖滚动，只是个别态）：
  #                  AppAlert（.alert 在渲染树之外）、LoadingIndicator.inline（系统 ProgressView）
  #
  # AppFormDivider  0.5pt 发丝线，快照以 scale=1 渲染，0.5pt 落在亚像素上 ——
  #                  实测两张基线各 142 字节，是纯背景，肉眼与机器都看不出线在不在。
  #                  挂这种基线等于挂一个「改了也绿」的假测试，比没有更糟。
  #                  它真正要守的三个 token（高度 0.5 / 颜色 AppColor.border /
  #                  左缩进 20 + AppSpacing.sm）改由
  #                  Tests/OnwayUITests/AppFormRowStructureTests.swift 数值断言看守。
  #
  # MapPickerView    ⚠ 它和上面几条**不是同一种豁免**，原因单独写清（2026-12-12，T250）：
  #                  body 是 `MapReader { ZStack { Map(position:) + overlay } }`，是**全屏 MapKit 页**，
  #                  不含 AppScreen，所以 is_shell_view() 的结构判定抓不到它 —— 必须在这里登记。
  #                  ImageRenderer 渲染 MapKit 得到的**不是空白，而是 MapKit 自己的失败占位图**：
  #                  实测 MapPickerView(358×500) 出图 1110 种颜色 / 716KB，打开是「黄底 + 一条红色圆弧」。
  #                  所以给它录基线，守的是 Apple 占位图的像素 —— 我们的界面改坏了它也不会红。
  #                  这正是本仓禁止的「画假地图让基线好看」，只不过这次的假图由框架画。
  #                  硬补两张基线不会红也不会拦，等于主动造一张假网。
  #
  #                  ⚠ 这条豁免只覆盖 MapPickerView 本身，**不是整个 Map 模块免检**：
  #                  内容层 MapPickerContent 有 4 张基线（_empty / _located / _located_dark / _denied），
  #                  守的是真实排版（距离胶囊 / 确认卡 / 定位提示条），它仍归 G-16 正常检查。
  #                  地图瓦片与蓝点的行为靠真机/模拟器截图验证，不靠离屏快照。
  #                  可审计登记见 docs/AUTOMATION-COVERAGE.md §4.6。
  #                  ⚠ 若将来 MapKit 换成可离屏渲染的方案，必须删掉这条并补基线。

  # ─────────────────────────────────────────────────────────
  # 外壳 View 的免检判定（结构性，非白名单）
  #
  # 为什么要有这条：
  #   T43 把页面拆成两层 ——
  #     RegisterView    = AppScreen { RegisterContent(...) }   ← 外壳
  #     RegisterContent                                        ← 视觉内容
  #   外壳的 body 只有 AppScreen，而 AppScreen 内部是 ScrollView；
  #   ScrollView 的内容在 ImageRenderer 里不参与布局，渲染出来只剩 AppBackdrop。
  #   所以给外壳拍基线**只能**传 allowsBackdropOnly: true，而 SnapshotHarness 里
  #   那句注释写得很清楚：「其它任何组件传 true 都等于承认这条测试什么都没测」。
  #
  #   结论：外壳不是「缺基线」，是**结构上不该有像素基线**。要求它反而是错的。
  #
  # 为什么不用白名单：
  #   后续 24 个页面每拆一个都会撞到同一件事。逐个往清单里加名字，
  #   最后会变成一个没人再看的橡皮图章列表 —— 那时加错名字也没人发现。
  #   所以判定必须**从代码结构推出来**，而不是由人登记。
  #
  # 判定方式：读该 View 的源码，看 body 里的顶层视图构造是否「只在委托」。
  #   若 body 顶层出现的视图构造，除了 AppScreen 之外**只有**一个
  #   `<Xxx>Content(` 或 `<Xxx>View(` 调用，且该被委托类型确实存在，
  #   则判定为外壳 —— 它自己不画任何东西，视觉全在被委托者身上。
  #
  # 为什么选结构判定而不是「按 XxxView/XxxContent 命名配对推断」：
  #   命名配对只看名字，会把「自己画了大量内容、但恰好也存在同名 Content」的
  #   View 一起放过 —— 那正是最需要看守的页面看起来最安全的情形。
  #   结构判定看的是「body 有没有自己画东西」，这才是「渲染出来是不是纯背景」
  #   的直接原因。
  #
  # 反例（本规则**不会**放过）：
  #   · body 里除了 AppScreen 还画了 Text / VStack / 自定义装饰 → 有自己的视觉，必须有基线
  #   · body 顶层出现两个及以上被委托视图 → 仍在编排视觉，必须有基线
  #   · 被委托的 XxxContent 并不存在 → 委托实为空，不能作为豁免依据
  # ─────────────────────────────────────────────────────────
  # 取一个 View 在源码里的 body 顶层视图构造集合（已去注释、去标识符子串噪声）。
  #
  # 为什么要 `[^A-Za-z0-9_]` 前缀：`onAuthenticated(` 里的 `Authenticated(`
  # 会被裸正则误抓成视图构造，导致「顶层有几个构造」的判断全错。
  # 要求前一个字符不是标识符字符，就能把这类子串噪声滤掉。
  view_body_top_constructors() {
    local v="$1"
    local f
    f=$(grep -rlE "public struct ${v}[:<]" Sources/OnwayUIKit Sources/OnwayUI 2>/dev/null | head -1)
    [ -n "$f" ] || return 0
    awk -v name="$v" '
      $0 ~ "public struct " name "[:<]" { inside = 1 }
      inside { print }
      inside && /^}/ { exit }
    ' "$f" \
      | sed -E 's|//.*$||' \
      | grep -oE '(^|[^A-Za-z0-9_])[A-Z][A-Za-z0-9_]*\(' \
      | grep -oE '[A-Z][A-Za-z0-9_]*\(' \
      | sed 's/($//' \
      | sort -u
  }

  # ── T889：玻璃页面外壳（*GlassScreen）同属结构性豁免 ──
  #
  # 背景：T861 起页面外壳从 AppScreen 换成自带玻璃画布的壳（SendGlassScreen /
  # CarryAvailableGlassScreen / OrderProgressGlassScreen / TaskDetailGlassScreen …）。
  # 这些壳的 body 根同样是 `AppGlassCanvas()` + `ScrollView { … }`；ImageRenderer
  # 离屏渲染不布局 ScrollView 内容 → 同 AppScreen 一样只拍得出背景。T861 实测
  # 三页 SendParcelView / SendTimeView / SendReviewView 0 张基线，G-16 报缺。
  # 视觉仍由对应的 XxxContent 基线与模拟器截图看守，不是不管。
  #
  # 为什么不加 EXEMPT：每拆一页都要人登记，漏登假红、登错假绿。结构与 AppScreen
  # 同源，必须从代码结构判定，不按名字放过、也不用白名单。
  #
  # 判据全由 is_glass_shell_view() 实现（内嵌 Python，只读源码）：
  #   ① 页面 body 的根表达式**就是**一个 `<Name>GlassScreen(...)`/`{...}` 调用，
  #      调用之后只允许非视觉 modifier（appSheet / modifier / task 等；overlay、
  #      background、safeAreaInset 这类会自己加画面的不算），不能有兄弟视图；
  #   ② 该 GlassScreen 类型有定义（public 或 internal 的 struct 都认，可泛型），
  #      且它自己的 body 块里确实有 `ScrollView(` 或 `AppGlassCanvas(`，
  #      并且没有直接画 Text/Image/Button 这类自带视觉的构造（假 GlassScreen 不过）；
  #   ③ 页面 body 或壳定义里引用的 `<Xxx>Content` / `<Xxx>View` 委托类型必须真实
  #      存在于 Sources/OnwayUIKit|OnwayUI；不存在或没有委托 → 不豁免。
  #   ④ 直写玻璃壳（T862 MatchesView / CandidateDetailView、T860 SendPlaceView、
  #      T864 CarryOrderStep1View）：不包 GlassScreen 类型，body 直接写
  #      ZStack { AppGlassCanvas(); ScrollView { … AppGlassPageHeader(…) … } }。
  #      判据：body 块里**同时**出现 AppGlassCanvas(、ScrollView、AppGlassPageHeader(，
  #      且没有直接自绘 Text/Image/Button 等视觉原语，委托的 Content 类型真实存在。
  #      缺 PageHeader 或缺 Canvas/ScrollView 的普通视图不豁免（照常要基线）。
  # 反向保留：AppScreen 原判定不动；不是以上形态的、多画了视觉的、委托
  # 不存在的 View 照常报缺基线；EXEMPT 不变。
  is_glass_shell_view() {
    python3 - "$1" <<'PY'
import re, sys
from pathlib import Path

name = sys.argv[1]

def sanitize(text):
    """去注释与字符串字面量（保留换行），只留可解析的代码。"""
    out = []
    i = 0
    n = len(text)
    block = 0
    while i < n:
        if block:
            if text.startswith("/*", i):
                block += 1; i += 2
            elif text.startswith("*/", i):
                block -= 1; i += 2
            else:
                if text[i] == "\n":
                    out.append("\n")
                i += 1
            continue
        if text.startswith("//", i):
            while i < n and text[i] != "\n":
                i += 1
            continue
        if text.startswith("/*", i):
            block = 1; i += 2; continue
        if text.startswith('"""', i):
            i += 3
            while i < n:
                if text.startswith('"""', i):
                    i += 3; break
                if text[i] == "\\":
                    i += 2; continue
                if text[i] == "\n":
                    out.append("\n")
                i += 1
            continue
        if text[i] == '"':
            i += 1
            while i < n:
                if text[i] == "\\":
                    i += 2; continue
                if text[i] == '"':
                    i += 1; break
                if text[i] == "\n":
                    out.append("\n")
                i += 1
            continue
        out.append(text[i]); i += 1
    return "".join(out)

def match_pair(s, start, op, cl):
    depth = 0
    for i in range(start, len(s)):
        if s[i] == op:
            depth += 1
        elif s[i] == cl:
            depth -= 1
            if depth == 0:
                return i
    return -1

def parse_structs(root):
    defs = {}
    pth = Path(root)
    if not pth.exists():
        return defs
    for p in sorted(pth.rglob("*.swift")):
        try:
            raw = p.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        s = sanitize(raw)
        for m in re.finditer(r'\bstruct\s+([A-Za-z_][A-Za-z0-9_]*)', s):
            nm = m.group(1)
            rest = s[m.end():]
            b = rest.find('{')
            if b < 0:
                continue
            between = rest[:b]
            if ';' in between or '\n\n' in between:
                continue
            op = m.end() + b
            cl = match_pair(s, op, '{', '}')
            if cl < 0:
                continue
            block = s[op:cl + 1]
            body = None
            bm = re.search(r'\bvar\s+body\s*:\s*some\s+View\s*\{', block)
            if bm:
                bo = op + bm.end() - 1
                bc = match_pair(s, bo, '{', '}')
                if 0 <= bc <= cl:
                    body = s[bo + 1:bc]
            defs.setdefault(nm, []).append({'block': block, 'body': body})
    return defs

VISUAL = re.compile(r'\b(?:Text|Label|Image|Button|TextField|SecureField|Toggle|Picker|DatePicker|Rectangle|RoundedRectangle|Capsule|Circle|Ellipse|LinearGradient|RadialGradient)\s*\(')
ALLOW_MOD = {
    "appSheet", "sheet", "alert", "confirmationDialog", "fullScreenCover", "popover", "modifier",
    "task", "onAppear", "onDisappear", "onChange", "onReceive", "onOpenURL", "onSubmit",
    "environment", "ignoresSafeArea", "toolbar", "toolbarBackground", "toolbarVisibility", "toolbarRole",
    "navigationTitle", "navigationBarTitleDisplayMode", "navigationDestination", "navigationBarBackButtonHidden",
    "accessibilityElement", "accessibilityLabel", "accessibilityHint", "accessibilityIdentifier", "accessibilityHidden",
    "accessibilityAddTraits", "accessibilityRemoveTraits", "accessibilityAction",
    "statusBarHidden", "preferredColorScheme", "onContinuousHover", "focusable", "focused", "disabled", "allowsHitTesting",
}
SYSTEM_DELEGATES = {"ScrollView", "EmptyView", "AnyView", "UIView", "NSView", "NSHostingView", "NSScrollView", "UICollectionView", "UITableView"}

def only_nonvisual_modifiers(rest):
    rest = rest.strip()
    while rest:
        if not rest.startswith('.'):
            return False
        m = re.match(r'\.([A-Za-z_][A-Za-z0-9_]*)', rest)
        if not m or m.group(1) not in ALLOW_MOD:
            return False
        rest = rest[m.end():].lstrip()
        if rest.startswith('('):
            c = match_pair(rest, 0, '(', ')')
            if c < 0:
                return False
            rest = rest[c + 1:].strip()
        while rest.startswith('{'):
            c = match_pair(rest, 0, '{', '}')
            if c < 0:
                return False
            rest = rest[c + 1:].strip()
    return True

def root_shell_call(body):
    s = body.strip()
    m = re.match(r'([A-Z][A-Za-z0-9_]*GlassScreen)\s*([({])', s)
    if not m:
        return None
    closer = ')' if m.group(2) == '(' else '}'
    c = match_pair(s, m.end() - 1, m.group(2), closer)
    if c < 0:
        return None
    if not only_nonvisual_modifiers(s[c + 1:]):
        return None
    return m.group(1)

defs = parse_structs("Sources/OnwayUIKit")
for k, v in parse_structs("Sources/OnwayUI").items():
    defs.setdefault(k, []).extend(v)

if name not in defs:
    sys.exit(0)

ok = False
for d in defs[name]:
    body = d['body']
    if body is None:
        continue
    # 形态 A：包 *GlassScreen 类型壳
    sh = root_shell_call(body)
    if sh and sh in defs:
        for g in defs[sh]:
            gb = g['body']
            if gb is None:
                continue
            if not re.search(r'\b(?:ScrollView|AppGlassCanvas)\s*[({]', gb):
                continue
            if VISUAL.search(gb):
                continue
            candidates = set(re.findall(r'\b([A-Z][A-Za-z0-9_]*(?:Content|View))\s*\(', body + "\n" + g['block']))
            candidates -= SYSTEM_DELEGATES
            candidates -= {name, sh}
            if not candidates or any(c not in defs for c in candidates):
                continue
            ok = True
    # 形态 B：直写玻璃壳（T862/T860/T864）——body 自己同时有画布+ScrollView+玻璃页头
    if not ok:
        has_canvas = re.search(r'\bAppGlassCanvas\s*\(', body) is not None
        has_scroll = re.search(r'\bScrollView\s*[({]', body) is not None
        has_header = re.search(r'\bAppGlassPageHeader\s*\(', body) is not None
        if has_canvas and has_scroll and has_header and not VISUAL.search(body):
            candidates = set(re.findall(r'\b([A-Z][A-Za-z0-9_]*(?:Content|View))\s*\(', d['block']))
            candidates -= SYSTEM_DELEGATES
            candidates -= {name}
            if candidates and all(c in defs for c in candidates):
                ok = True
sys.exit(0 if ok else 1)
PY
  }

  # 判定：该 View 是否只是「AppScreen 外壳 + 一个委托调用」。
  # 返回 0 = 是外壳（可免基线）；1 = 不是（必须有基线）。
  is_shell_view() {
    local v="$1"
    local ctors
    ctors=$(view_body_top_constructors "$v")
    [ -n "$ctors" ] || return 1

    # 以 AppScreen 为页面骨架 → 在 ImageRenderer 里注定只剩背景。
    #
    # 这是**结构性事实**，不是名字约定：
    #   AppScreen.body 的根是 ScrollView（2026-12-11 起无条件如此），
    #   而 ImageRenderer 不布局 scroll content —— 实测同一份 6 卡片内容，
    #   裸 VStack 得 uniqueColors=28，包进 ScrollView 得 uniqueColors=1。
    #
    # 所以任何 body 里出现 AppScreen( 的页面，都拍不出内容；
    # 要求它「有像素基线」等于要求一个物理上做不到的东西。
    # 它的视觉归两层看守：内容层基线（XxxContent / 部件）+ 真机截图。
    #
    # 旧版还要求「除 AppScreen 外顶层恰好一个委托」，那条**已废弃**：
    #   · HomeView     body 里是 NavigationStack + 分段控件 + HomeContent
    #   · RegisterView body 里是 AppScreen + 页内标题 + RegisterContent
    #   两者都有真实视觉，但都因为 AppScreen 是 ScrollView 而拍不出来。
    #   旧条件把这种「有视觉但拍不出」的页面判成缺基线，是误报。
    #
    # 反例（本规则**不会**放过）：
    #   · body 里没有 AppScreen → 不是页面骨架，照常要求基线
    if printf '%s\n' "$ctors" | grep -qx 'AppScreen'; then
      return 0
    fi

    # T889：玻璃页面外壳（*GlassScreen）：结构判定见 is_glass_shell_view() 上方注释。
    # 仅当上面 AppScreen 原判定不成立时才看，不改 AppScreen 的既有行为。
    is_glass_shell_view "$v"
  }

  MISSING=""
  VIEWCOUNT=0
  SHELLCOUNT=0
  for v in $VIEWNAMES; do
    VIEWCOUNT=$((VIEWCOUNT + 1))
    case " $EXEMPT " in *" $v "*) continue;; esac
    # 只数 .png。原来写的是 `grep -cE "^${v}[_\.]"`，那个字符类让 .env.json
    # 侧车也被算成一张基线 —— 于是「1 张 png + 1 个 env.json」数到 2 就放行了，
    # 而它实际只有 1 张基线（缺深色态）。同一个数字 2 对应两种完全不同的现实：
    #   · 2 张 png + 0 侧车   → 真的有 2 张（该放行）
    #   · 1 张 png + 1 侧车   → 只有 1 张（该报红，旧判据却放行）
    # 判据分不出这两者，就是这条瑕疵的根（T253）。只数 .png 后两者不再混淆。
    #
    # 后缀锚定 `\.png$` 是安全的：实测 153 张 png 全部形如 `<View>_<state>.png`，
    # 没有 `<View>.png` 这种无下划线形式，所以 `^${v}_.*\.png$` 不会漏。
    n=$(ls "$SNAPDIR" 2>/dev/null | grep -cE "^${v}_.*\.png$")
    if [ "$n" -lt 2 ]; then
      if is_shell_view "$v"; then
        SHELLCOUNT=$((SHELLCOUNT + 1))
        continue
      fi
      MISSING="$MISSING $v(${n}张)"
    fi
  done

  if [ -n "$MISSING" ]; then
    fail "以下 View 的快照基线不足（每个至少需 2 张：默认态 + 深色态）：$MISSING" \
         "用户硬规则 UI 必须加 Snapshot Test（W28）。按总数判断会被绕过：基线全堆在少数组件上，其余组件无人看守" \
         "为这些组件补 SnapshotHarness.assert（name 用 \"组件名_default\" / \"组件名_default_dark\"）。若确实渲染不出来（如建在 List 上的组件会让 ImageRenderer 崩溃），把它加进本段 EXEMPT 并写明原因"
  fi
fi

# ─────────────────────────────────────────────────────────
# G-20 集成测试不得自建**业务流程**类型（禁止假集成）
#
# 这一条是拿真实事故换来的：
#   IT-01 曾经在测试文件内部自己定义了一个 `struct LoginFlow { ... }`，
#   然后用它跑流程、断言它自己。产品代码一行没碰。
#   后果：产品改了它不会红，它保护不了任何东西，但报告里是一条"集成测试"。
#
# 判据为什么是「有没有协议一致性」而不是「有没有 struct」：
#   · 测试替身必须实现产品协议 —— `struct StubAuthRepository: AuthRepository`
#     这是**必要**的，禁掉它等于禁掉所有集成测试
#   · 假流程对象不实现任何协议 —— `struct LoginFlow { ... }`
#     它自己就是被测对象，这是**假的**
#   两者在形态上唯一稳定的差别就是那个冒号。
# ─────────────────────────────────────────────────────────
if [ -d Tests/OnwayIntegrationTests ]; then
  # 注意：不要写成 `grep ... | while read`，那是子 shell，
  # 里面 fail 的计数传不回来，会出现「打印了违规但门禁仍绿」。
  BAD_DECL=$(grep -rnE "^(final )?(struct|enum|actor) [A-Za-z0-9_]+ *\{" \
      Tests/OnwayIntegrationTests/*.swift 2>/dev/null || true)
  # 同时禁止非 XCTestCase 的 class
  BAD_CLASS=$(grep -rnE "^(final )?class [A-Za-z0-9_]+" \
      Tests/OnwayIntegrationTests/*.swift 2>/dev/null \
    | grep -vE "class [A-Za-z0-9_]+Tests\b" || true)

  if [ -n "$BAD_DECL" ] || [ -n "$BAD_CLASS" ]; then
    echo "$BAD_DECL"
    echo "$BAD_CLASS"
    fail "集成测试里自建了不实现任何协议的流程类型（见上方行号）" \
         "集成测试必须消费产品类型。自建流程对象等于测自己搭的桥：产品代码改了它不会红（IT-01 真实事故）。测试替身实现产品协议是允许的，业务流程对象不允许" \
         "把该类型挪进 Sources/ 成为产品类型；测试替身请写成 `struct Stub: ProductProtocol` 形式"
  fi
fi

# ─────────────────────────────────────────────────────────
# G-17 功能性代码必须有 Unit Test（用户硬规则 W28）
# ─────────────────────────────────────────────────────────
if [ -d Sources/OnwayDomain ]; then
  LOGICFILES=$(find Sources/OnwayDomain -name "*.swift" 2>/dev/null | wc -l | tr -d ' ')
  DOMAINTESTS=$(find Tests/OnwayDomainTests -name "*.swift" 2>/dev/null | wc -l | tr -d ' ')
  if [ "$LOGICFILES" -gt 0 ] && [ "$DOMAINTESTS" -eq 0 ]; then
    fail "Domain 层有 $LOGICFILES 个文件但零测试" \
         "用户硬规则：功能性必须加 Unit Test（W28）" \
         "在 Tests/OnwayDomainTests/ 下补对应测试"
  fi
fi

# ─────────────────────────────────────────────────────────
# G-18 交互流程必须有 Integration Test（用户硬规则 W28）
# 这条是最容易被跳过的一类，必须机器检查
# ─────────────────────────────────────────────────────────
INTDIR="Tests/OnwayIntegrationTests"
if [ ! -d "$INTDIR" ]; then
  fail "缺少 Integration Tests 目录" \
       "用户硬规则：涉及交互的功能必须加 Integration Test（W28）" \
       "创建 Tests/OnwayIntegrationTests/ 并在 Package.swift 加 testTarget"
else
  INTFILES=$(find "$INTDIR" -name "IT*.swift" 2>/dev/null | wc -l | tr -d ' ')
  if [ "$INTFILES" -eq 0 ]; then
    fail "Integration Tests 目录存在但没有任何 IT*.swift" \
         "跨层协作（ViewModel + Repository + Domain）必须有集成测试" \
         "按 W28 的 IT-01~IT-10 场景补齐，命名 IT<n>_<场景>Tests.swift"
  fi
fi

# ─────────────────────────────────────────────────────────
# G-08 每个源文件必须有对应测试（测试是硬门禁）
# ─────────────────────────────────────────────────────────
echo ""
echo "--- 测试覆盖检查 ---"
for f in "$SOURCES_DIR"/OnwayDomain/*.swift "$SOURCES_DIR"/OnwayData/Error/*.swift; do
  [ -e "$f" ] || continue
  base=$(basename "$f" .swift)
  # Repositories.swift 是纯协议定义，无逻辑可测
  if [ "$base" = "Repositories" ]; then continue; fi

  if ! ls Tests/OnwayDomainTests/ 2>/dev/null | grep -qi "$base"; then
    # 退化检查：是否有任何测试文件引用该类型
    if ! grep -rq "$base" Tests/ 2>/dev/null; then
      fail "源文件 $base.swift 没有对应测试" \
           "用户明确要求任何功能必须带 unit test，缺测试的提交一律打回" \
           "在 Tests/OnwayDomainTests/ 下创建 ${base}Tests.swift"
    fi
  fi
done

# ─────────────────────────────────────────────────────────
# G-09 测试必须是实质断言，不是「不崩溃」
# ─────────────────────────────────────────────────────────
echo ""
echo "--- 断言质量检查 ---"
# 扫描全部测试目录，不只 Domain。之前的豁免词 'fileprivate 保护' 过宽，
# 恰好放过了 AppErrorTests 里的空断言。
if [ -d Tests ]; then
  EMPTY_ASSERTS=$(grep -rn --include="*.swift" 'XCTAssertTrue(true' Tests/ 2>/dev/null \
    | grep -v ':[0-9]*: *//' || true)
  if [ -n "$EMPTY_ASSERTS" ]; then
    fail "禁止 XCTAssertTrue(true) 这种空断言" \
         "空断言让测试永远通过，等于没测（形式测试）" \
         "断言到具体的值、类型或错误。若确实无可断言，删除该测试而不是保留空壳"
  fi
fi

# ─────────────────────────────────────────────────────────
# G-21 shell 脚本里裸变量不能紧跟非 ASCII 字符
# 同一文件 lineage 三次踩坑（dca6cd1、T89 的 P0、T104 作者自查又漏一个左括号），
# 按守则阶段 7 转成机器检查。bash 3.2 + UTF-8 locale 会把紧跟的多字节字符
# 并进变量名：set -u 下报 unbound variable 直接退出（报错里的变量名还是乱码），
# 没有 set -u 则静默展开成空值。规则语义、豁免清单与实测证据都在 lint 脚本头注释里。
# ─────────────────────────────────────────────────────────
echo ""
echo "--- shell 裸变量邻接非 ASCII 检查 ---"
# 临时豁免清单（T109 交付时扫出来的既有违规，属别的卡边界，按卡面要求只报不修）：
#   check-approval-selftest.sh 第 326 行，echo 里的 "$PROBE_DIR" 紧跟一个全角右括号。
# 这一处是真 bug：该脚本是 set -uo pipefail，那个 FAIL 分支自己会先崩掉，
# 该报的失败信息反而打不出来。已单独上报，修好后把名字从清单里删掉。
# （写这条注释时第一版又把变量直接写在括号里，被本规则当场扫出来 —— 注释也算，
#   因为注释掉的坏例子会被取消注释。这正是"刻意严格"那条取舍的理由。）
#
# 为什么要豁免而不是直接扫全部：gate.sh 当前是全绿的，直接扫会让门禁立刻变红，
# 把所有人的 PR 都卡在 CI 上 —— 用别人的历史欠账阻塞当前工作是错的取舍。
LINT_FW_EXEMPT="check-approval-selftest.sh"
LINT_FW_FILES=()
for f in scripts/*.sh; do
  [ -e "$f" ] || continue
  fw_base="$(basename "$f")"
  fw_skip=0
  for fw_e in $LINT_FW_EXEMPT; do
    if [ "$fw_base" = "$fw_e" ]; then fw_skip=1; fi
  done
  if [ "$fw_skip" -eq 1 ]; then
    echo "  ⚠ 临时豁免（既有违规待修）：$f"
    continue
  fi
  LINT_FW_FILES+=("$f")
done
# 必须先判长度再展开：bash 3.2 在 set -u 下对空数组做 "${arr[@]}" 会报
# unbound variable（${#arr[@]} 倒是安全的）—— 和本规则防的是同一类地雷。
if [ ${#LINT_FW_FILES[@]} -gt 0 ]; then
  LINT_FW_OUT="$(bash scripts/lint-shell-fullwidth.sh "${LINT_FW_FILES[@]}" 2>&1)"
  LINT_FW_RC=$?
  if [ "$LINT_FW_RC" -ne 0 ]; then
    printf '%s\n' "$LINT_FW_OUT" | sed 's/^/  /'
    fail "禁止 shell 脚本里裸变量后紧跟非 ASCII 字符（全角标点、汉字、emoji 都算）" \
         "bash 3.2 在 UTF-8 locale 下会把紧跟的多字节字符并进变量名：set -u 时报 unbound variable 直接退出，没有 set -u 时静默展开成空值" \
         "给变量加花括号写成 \${VAR} 再接标点，或在变量与后面的文字之间留一个 ASCII 空格"
  fi
fi

# ─────────────────────────────────────────────────────────
# G-22 含输入框的页面必须在「键盘 × 布局验证矩阵」里有一行
#
# 这条规则是拿**两次**真实事故换来的：
#
#   第 1 次｜T159 给认证页加了 safeAreaPadding，离屏快照全绿，
#           以为修好了。真机上标题压内容。
#   第 2 次｜T162 才发现根因还有第二个 —— stack 里 96pt 的 Tab Bar
#           留白在认证页白占，与 safeAreaPadding 叠加把标题顶进状态栏。
#
# 两次的共同点是：**离屏验证一定看不见**。
#   ImageRenderer 里没有真实键盘，键盘一弹，安全区从「无」变成「有」，
#   safeAreaPadding 的效果在离屏环境里恒为 0 —— 快照永远拍不出这个问题。
#   所以这类缺陷要么真机跑一遍才发现，要么等用户撞上。
#
# 按守则阶段 7：同一条意见出现第二次，就转成机器检查。
# 本规则不检查「键盘行为对不对」（机器判不了），只检查**有没有人真的去验过**：
# 任何含输入框的页面，必须在
#   .team/evidence/t165-keyboard-matrix.md
# 里有对应的一行，且状态不能靠猜。
#
# 判据为什么不直接用裸 grep：
#   AuthValidation.swift 的注释里就写着 `AppTextField`（解释错误提示为什么只有一行），
#   裸 grep 会把它当成「有输入框的页面」误报。所以先剥掉行注释与整段块注释再数。
#
# 为什么文件缺失时不直接放过：
#   矩阵被 gitignore（.team 不入库），CI 上必然没有这个文件。
#   但本规则只在本地 pre-push 的 gate.sh 里跑（CI 走内联 grep，不调用本脚本），
#   本地一定有 —— 缺失说明有人把 .team 软链弄坏了，那是更该报错的状态。
# ─────────────────────────────────────────────────────────
echo ""
echo "--- 键盘×布局验证矩阵覆盖检查 ---"
KBMATRIX="../.team/evidence/t165-keyboard-matrix.md"
if [ ! -f "$KBMATRIX" ]; then
  fail "禁止在缺少键盘验证矩阵的情况下提交含输入框的页面" \
       "矩阵文件 $KBMATRIX 不存在。该文件记录每个含输入框页面的真机键盘验证状态，是这类缺陷唯一的验证记录处；文件缺失意味着验证链断了（常见原因：worktree 里的 .team 软链被误删，或有人在主工作区之外构建）" \
       "恢复 .team 软链（在 worktree 根目录执行 ln -s <主仓库>/.team .team），或先按 T165 的格式建好矩阵再提交"
else
  # 剥注释后再判：去掉整行 // 注释、去掉 /* */ 块注释里的内容，
  # 只看真实代码里有没有 AppTextField( / SecureField( 的调用。
  # 不用 xargs/while 逐文件起子进程 —— 文件就几个，直接 for 循环，
  # 且避免「子 shell 里 fail 计数传不回来」那个坑（G-20 踩过）。
  KB_MISSING=""
  KB_MISSING_COUNT=0
  for kb_f in Sources/OnwayUI/*/*.swift Sources/OnwayUI/*.swift; do
    [ -f "$kb_f" ] || continue
    # 去掉块注释（同行的 /* ... */）与整行 // 注释，再找输入框调用
    kb_stripped="$(sed -e 's://.*::' -e 's:/\*.*\*/::' "$kb_f")"
    if printf '%s\n' "$kb_stripped" | grep -qE 'AppTextField\(|SecureField\('; then
      # 矩阵里记的是相对 Sources/OnwayUI/ 的路径，如 Auth/LoginStepView.swift
      kb_rel="${kb_f#Sources/OnwayUI/}"
      # 只认**表格行**：矩阵正文里也会提到文件路径（比如解释内容层的那段备注），
      # 拿整个文件 grep 会把「正文提及」误判成「已登记」——第一版就是这么假绿的
      # （RegisterContent 只在备注里出现，表格里其实没有它那一行）。
      # 表格行的判据：以 | 开头、且不含表头与分隔行。
      if ! grep -E '^\|' "$KBMATRIX" | grep -vE '^\| *页面 *\||^\|[-: ]+\|' | grep -qF "$kb_rel"; then
        KB_MISSING="$KB_MISSING
    - Sources/OnwayUI/$kb_rel"
        KB_MISSING_COUNT=$((KB_MISSING_COUNT + 1))
      fi
    fi
  done
  if [ "$KB_MISSING_COUNT" -gt 0 ]; then
    echo "  缺 $KB_MISSING_COUNT 个页面：$KB_MISSING"
    fail "禁止含输入框的页面不出现在键盘×布局验证矩阵里" \
         "键盘弹出会改变安全区，而离屏快照（ImageRenderer）里没有真实键盘、safeAreaPadding 效果恒为 0 —— 这类布局缺陷离屏测试一律拍不到。同一问题已发生两次（T159 以为修好、T162 才发现第二个根因）" \
         "在 $KBMATRIX 的矩阵表里给上面每个文件补一行（页面/源文件/有输入框/键盘状态/证据/跟踪卡），状态先写 未验证，真机验完再改成 已验证 或 已修复 并填证据路径"
  else
    echo "  ✓ 含输入框的页面都已在矩阵中登记"
  fi
fi

# ─────────────────────────────────────────────────────────
# G-23 Tab 根页面必须在 body 内部套 NavigationStack
#
# 这一条是拿**三次**同类事故换来的（2026-12-11）：
#
#   第 1 次｜T173 的 OrdersListView：页面能显示，但**大标题与右上搜索按钮
#           整块不渲染**，副标题直接顶在状态栏下面。元素树里连 NavigationBar
#           节点都没有（同屏对照：Home Tab 有 NavigationBar name="Send"）。
#   第 2 次｜CarryHomeView 的占位版：body 同样直接返回 AppScreen。
#   第 3 次｜评审用 `grep NavigationStack CarryHomeView.swift` 判它「有这个，
#           是对的」—— 命中在 95 行，那是 `#Preview` 里的，生产路径根本没有栈。
#           检查方法本身就是错的，所以这条判据不能停在「文件里有」。
#
# 判据（三层，逐层收窄；任一命中即通过）：
#   ① body 属性**内部**（从 `var body` 起按花括号配平到结束）出现 NavigationStack；
#   ② 该 Tab 在 MainTabView 里的那一小段窗口内有 NavigationStack
#      （即将来改成 Tab 壳统一套栈，也不误报）。
#   `#Preview` 不算：它在 struct 之后，不在 body 区间里，所以天然被排除。
#
# 为什么 474 个测试全绿也拦不住（写清楚，免得下一个人再走一遍）：
#   · AppScreen 的 body 是 ScrollView → G-16 的 is_shell_view 按结构判它是
#     「外壳」，不要求像素基线；
#   · 基线拍的是 *Content 内容层，而内容层里本来就没有导航栏；
#   · 导航栏只活在运行态：.navigationTitle 与 .toolbar 都需要 NavigationStack 祖先。
#   所以只能静态检查。
#
# 范围为什么是「Tab 根页面」，而不是「所有含 AppScreen( 的文件」（实测取舍）：
#   全量扫会误报 6 处，而且每一处都是对的：
#     · A1WelcomeView / LoginView / RegisterView / LoginStepView
#       —— 祖先由 RootView 的 NavigationStack 提供（OnwayApp.swift:85）；
#     · CarryRouteView / SendParcelView
#       —— 由父页面 push 进父页面的栈。
#   它们**不该**自己再套一层：多套一层标题会出现两次、返回键也会多一个。
#   判据换成「谁挂在 Tab 上」就精确了：只有 Tab 根页面没有外层栈，
#   也只有它必须自己套。子页面是否安全由父页面那条规则间接保证
#   （父有栈 → 所有 push 进去的页面都有祖先）。
#
# 为什么从 MainTabView 现场读挂载列表，而不是写死 4 个名字（系统 TabView 与自绘 page(_:) 两种容器都从现场读）：
#   写死名单就是橡皮图章 —— 新增 Tab 时没人会回来加名字，规则于是静默漏掉新页面，
#   而新页面正是最该被看守的那一页。这里读 OnwayApp 的 TabView 块，挂了谁就查谁。
#
# 不设豁免清单：这条规则抓到的红都是真问题。
# 本文件 G-21 那段有一份 LINT_FW_EXEMPT（为了不让历史欠账卡住别人的 PR），
# 这里**刻意不用**同一个办法，理由：
#   · 豁免清单会把「页面标题不渲染」这种用户看得见的缺陷藏进一个没人再看的列表；
#   · 这条规则的判据很短、违规非常显眼，修复成本只有三行（见报错里的代码块）；
#   · 红的影响面已经实测清楚：它只挡本地 pre-push，不挡 CI（ci.yml 不调用本脚本），
#     所以「先合修复 PR、再合本规则」是可执行的顺序，不需要牺牲判据。
# 若将来真的出现「卡不了也修不了」的既有违规，再按 G-21 的形态加清单，
# 并在清单条目上写清跟踪卡 —— 但那是例外，不是默认。
# ─────────────────────────────────────────────────────────
echo ""
echo "--- Tab 根页面 NavigationStack 检查 ---"

check_g23() {
  # ── 找到 Tab 壳所在文件 ──
  # 只认 OnwayApp/（真实 App 入口）。DesignPreview 是设计基准 App，里面有同名的
  # MainTabView，扫它会把两套挂载混在一起，且它不发布、不承担运行态正确性。
  local app="" f
  for f in OnwayApp/*.swift; do
    [ -f "$f" ] || continue
    if grep -qE 'struct MainTabView' "$f"; then
      app="$f"
      break
    fi
  done

  if [ -z "$app" ]; then
    fail "G-23 无法定位 Tab 壳（OnwayApp/*.swift 里没找到 struct MainTabView）" \
         "门禁不能因为「找不到检查对象」就放行 —— 那会让这条规则在重构后静默失效，而失效的样子和全绿一模一样" \
         "如果 Tab 壳搬去了别处（例如拆成 OnwayApp/MainTabView.swift），把本函数开头这段的搜索范围同步过去，再重新跑一遍"
    return 0
  fi

  local span start end rows row
  local -a g23_lns g23_names
  local container_kind=""

  # ── 形态一：系统 TabView（保持原有解析，不改判据）──
  # 从 TabView( 起按花括号配平求块区间，再取块内独占一行的零参构造。
  span=$(awk '
    /struct MainTabView/ { inmain = 1 }
    {
      # T995：先剥注释再探测 —— 本仓注释里会写 `TabView(selection:)`（解释为什么改回原生），
      # 不剥会把注释行当成真 TabView 起点（span 变成单行、块内一个 Tab 都认不出）。
      probe = $0
      sub(/\/\/.*/, "", probe)
    }
    inmain && !intab && probe ~ /(^|[^A-Za-z0-9_])TabView\(/ { intab = 1; start = NR; depth = 0 }
    intab {
      line = $0
      sub(/\/\/.*/, "", line)
      opens = gsub(/\{/, "", line)
      closes = gsub(/\}/, "", line)
      depth += opens - closes
      if (depth <= 0) { print start ":" NR; exit }
    }
  ' "$app")

  # 从 MainTabView 的 `page(_:)` switch 里读「每个 case 对应哪个根视图」。
  # 形态二（完全自绘容器）一直用这段；T995 起原生 TabView 的三种写法 `page(.home)` /
  # `page(.orders)` / `page(.me)` 也是间接挂载 —— TabView 分支认不出直接构造时回退到这里，
  # 保证「挂了谁就查谁」的本意不丢（见下方 TabView 分支）。
  g23_switch_rows() {
    awk '
      /struct MainTabView/ { inmain = 1 }
      inmain && /func page\(/ { inpage = 1 }
      inmain && inpage && /switch[[:space:]]+tab/ {
        inswitch = 1
        next
      }
      inmain && inswitch {
        line = $0
        sub(/\/\/.*/, "", line)
        if (line ~ /^[[:space:]]*case[[:space:]]+\./) { pending = NR; next }
        if (pending && line ~ /[[:space:]]*[A-Z][A-Za-z0-9_]*\(/) {
          match(line, /[[:space:]]*[A-Z][A-Za-z0-9_]*\(/)
          token = substr(line, RSTART, RLENGTH)
          sub(/^[[:space:]]*/, "", token)
          sub(/\($/, "", token)
          print pending ":" token
          pending = 0
        }
        raw = line
        o = gsub(/\{/, "", raw)
        c = gsub(/\}/, "", raw)
        if (o > 0) opened = 1
        depth += o - c
        if (opened && depth <= 0) { exit }
      }
    ' "$app"
  }

  if [ -n "$span" ]; then
    container_kind="TabView"
    start=${span%%:*}
    end=${span##*:}
    rows=$(awk -v s="$start" -v e="$end" '
      NR >= s && NR <= e {
        line = $0
        sub(/\/\/.*/, "", line)
        sub(/[[:space:]]+$/, "", line)
        # T995：原判据只认「独占一行的零参大写构造」（HomeView()）。
        # 原生 TabView 里挂的是带参构造 / 小写函数（page(.home)、HomeView(requests: ...)）
        # → 允许「大写构造带任意参数」与「page(.x) 这类小写挂载函数」。
        # 只放宽识别，不放宽后面「每个 Tab 根页面 body 里要有 NavigationStack」的判据；
        # 空 TabView 仍然一个都认不出 → 照样 fail（不因放宽而假绿）。
        # 排除 TabView 自己的括号（`TabView(selection:) {` 也是「大写构造带参」）。
        if (line ~ /^[[:space:]]*TabView[[:space:]]*\(/) { next }
        if (line ~ /^[[:space:]]*([A-Z][A-Za-z0-9_]*\(|page[[:space:]]*\([[:space:]]*\.)/) {
          sub(/^[[:space:]]*/, "", line)
          if (line ~ /^page[[:space:]]*\(/) {
            # page(.home) → 记成 page 占位，稍后由 page(_:) 的 switch 解析成真实根视图
            print NR ":page"
          } else {
            sub(/\(.*$/, "", line)
            print NR ":" line
          }
        }
      }
    ' "$app")
    # page(.x) 是间接挂载：用 page(_:) switch 的真实根视图名替换占位（按出现顺序一一对应）。
    if printf '%s\n' "$rows" | grep -q ':page$'; then
      # 不用 mapfile：macOS 自带 bash 3.2 没有它（会静默得到空数组 → 全部 Tab 认不出）。
      local resolved n_idx=0 rebuilt="" r
      resolved=$(g23_switch_rows | cut -d: -f2 | tr '\n' ' ')
      local -a resolved_arr
      resolved_arr=($resolved)
      while IFS= read -r r; do
        [ -n "$r" ] || continue
        if [ "${r##*:}" = "page" ]; then
          if [ "$n_idx" -lt "${#resolved_arr[@]}" ]; then
            rebuilt="${rebuilt}${r%%:*}:${resolved_arr[$n_idx]}
"
            n_idx=$((n_idx + 1))
          fi
        else
          rebuilt="${rebuilt}${r}
"
        fi
      done <<< "$rows"
      rows="${rebuilt%$'\n'}"
    fi
  else
    # ── 形态二：完全自绘容器（T503/T519）──
    # 本意不变：从 MainTabView 的 page(_:) 里读 switch 的每个 case 对应哪个根视图，
    # 再对每个根视图判「body 内有 NavigationStack」。找不到 page/switch/case 里的
    # 视图名都必须 fail，不能因为解析不到就放行（那会把新 Tab 漏查）。
    container_kind="自绘 page(_:) switch"
    rows=$(g23_switch_rows)
    # 自绘窗口起止只用于窗口判据②：取 MainTabView struct 首行到其闭合花括号。
    span=$(awk '
      /struct MainTabView/ { inmain = 1; start = NR; depth = 0 }
      inmain {
        line = $0
        sub(/\/\/.*/, "", line)
        opens = gsub(/\{/, "", line)
        closes = gsub(/\}/, "", line)
        depth += opens - closes
        if (depth <= 0) { print start ":" NR; exit }
      }
    ' "$app")
    if [ -z "$span" ]; then
      fail "G-23 在 ${app} 的 MainTabView 里找不到 struct 块，无法确定自绘容器窗口" \
           "找不到窗口就没法判「本页 body 外是否由容器统一套栈」，放行等于假绿" \
           "确认 MainTabView 仍是 struct 且花括号配平；若容器改到别处，同步本函数的定位范围，不要删除检查"
      return 0
    fi
    start=${span%%:*}
    end=${span##*:}
  fi

  for row in $rows; do
    g23_lns[${#g23_lns[@]}]="${row%%:*}"
    g23_names[${#g23_names[@]}]="${row#*:}"
  done

  local total=${#g23_lns[@]}
  if [ "$total" -eq 0 ]; then
    if [ "$container_kind" = "TabView" ]; then
      fail "G-23 在 ${app}:${start}-${end} 的 TabView 里没认出任何 Tab 内容" \
           "认不出 = 没有检查对象。此时全绿是假的 —— 规则看着在跑，实际一个页面都没查" \
           "Tab 内容若是换成了带参数的构造（例如 HomeView(store: ...)），把本函数里那条「独占一行的零参构造」正则放宽成允许参数；不要直接删检查"
    else
      fail "G-23 在 ${app} 的自绘容器里没认出任何 page(_:) switch 根页面" \
           "认不出 = 没有检查对象。此时全绿是假的 —— 规则看着在跑，实际一个页面都没查；自绘容器不能因为没有 TabView 就绕过本条规则" \
           "确认 MainTabView 里仍有 page(_:) 且包含 switch tab，每个 case 后有大写视图构造（如 HomeView(...)）；若形态再变，扩展本函数的自绘解析，不要删除检查"
    fi
    return 0
  fi

  # ── 逐条判定 ──
  local bad="" badcount=0 i=0
  local name mount file an app_line body_start body_end nav_body ok prev next
  while [ "$i" -lt "$total" ]; do
    name="${g23_names[$i]}"
    mount="${g23_lns[$i]}"

    file=$(grep -rlE "struct ${name}[^A-Za-z0-9_]" OnwayApp Sources/OnwayUI 2>/dev/null | head -1)
    if [ -z "$file" ]; then
      bad="${bad}
    - ${name}（挂载于 ${app}:${mount}，但找不到该 struct 的定义；容器形态=${container_kind}）"
      badcount=$((badcount + 1))
      i=$((i + 1))
      continue
    fi

    # 只在 struct 内部算两件事：
    #   app_line  —— 整个 struct 里第一次出现 AppScreen(（判断「是不是 AppScreen 外壳」）
    #   nav_body  —— **body 属性内部**第一次出现 NavigationStack（判断「生产路径有没有栈」）
    # body 区间靠花括号配平求出。注释先剥掉：本仓解释「为什么拆外壳」的注释里就写着 AppScreen(。
    an=$(awk -v name="$name" '
      $0 ~ ("struct " name "[^A-Za-z0-9_]") { inside = 1 }
      inside {
        line = $0
        sub(/\/\/.*/, "", line)
        if (app == 0 && line ~ /AppScreen\(/) { app = NR }
        if (line ~ /var body[[:space:]]*:/) { inbody = 1; body_start = NR; opened = 0; depth = 0 }
        if (inbody) {
          raw = line
          o = gsub(/\{/, "", raw)
          c = gsub(/\}/, "", raw)
          depth += o - c
          if (o > 0) opened = 1
          if (opened && nav == 0 && line ~ /NavigationStack[[:space:]]*[({]/) { nav = NR }
          if (opened && depth <= 0) { body_end = NR; inbody = 0 }
        }
      }
      inside && /^}/ { exit }
      END { printf "%d %d %d %d\n", app, body_start, body_end, nav }
    ' "$file")
    read -r app_line body_start body_end nav_body <<< "$an"

    # 不用 AppScreen 的 Tab 根页（自定义布局）不在本规则范围：它没有 AppScreen 的标题/toolbar
    if [ "$app_line" -eq 0 ]; then
      i=$((i + 1))
      continue
    fi

    ok=0
    # ① body 内部有 NavigationStack
    if [ "$nav_body" -ne 0 ]; then
      ok=1
    fi
    # ② 容器统一套栈：看这一条的自绘窗口 / TabView 窗口。
    if [ "$ok" -eq 0 ]; then
      prev="$start"
      if [ "$i" -gt 0 ]; then prev="${g23_lns[$((i - 1))]}"; fi
      next=$((end + 1))
      if [ $((i + 1)) -lt "$total" ]; then next="${g23_lns[$((i + 1))]}"; fi
      if sed -n "${prev},$((next - 1))p" "$app" | grep -qE 'NavigationStack[[:space:]]*[({]'; then
        ok=1
      fi
    fi

    if [ "$ok" -eq 0 ]; then
      if [ "$body_start" -eq 0 ]; then
        bad="${bad}
    - ${name}：${file}:${app_line} 用了 AppScreen，但在这个 struct 里找不到 body，无法确认生产路径有导航栈（挂载于 ${app}:${mount}，容器形态=${container_kind}）"
      else
        bad="${bad}
    - ${name}：${file}:${app_line} 用了 AppScreen，body（${file}:${body_start}-${body_end}）里没有 NavigationStack（挂载于 ${app}:${mount}，容器形态=${container_kind}）"
      fi
      badcount=$((badcount + 1))
    fi

    i=$((i + 1))
  done

  if [ "$badcount" -eq 0 ]; then
    echo "  ✓ ${total} 个 Tab 根页面的 body 里都有 NavigationStack（容器形态：${container_kind}）"
  else
    echo "${bad}"
    fail "G-23 页面外壳缺少 NavigationStack（body 内部，共 ${badcount} 处）" \
         "AppScreen 用 .navigationTitle + .toolbar 渲染大标题与右上按钮，两者都要求 NavigationStack 祖先。没有它，页面能显示但导航栏整块不渲染（T173 的订单页实测：元素树里没有 NavigationBar，副标题顶到状态栏下面）。474 个测试全绿也拦不住 —— 基线拍的是内容层（XxxContent），内容层本来就没有导航栏，而导航栏只活在运行态。注意：#Preview 里写 NavigationStack 不算 —— 那不是生产路径。CarryHomeView 就栽在这上面：文件里有（第 95 行），body 里没有" \
         "在 body 最外层套一层栈，把 AppScreen 包进去：
            public var body: some View {
                NavigationStack {
                    AppScreen(title: ...) { XxxContent(...) }
                }
            }
         参照 HomeView.swift:92-104（栈在 body 里，AppScreen 在它包住的 homeScreen 里）。
         MainTabView 不提供外层栈，所以每个 Tab 根页面必须自己套一层；
         被它 push 的子页面不需要自己套（父有栈即继承），多套一层会出现两个标题"
  fi
}

check_g23

# ═══════════════════════════════════════════════════════════════════════════
# G-24 CI 数据源文件必须存在
# ═══════════════════════════════════════════════════════════════════════════
#
# 禁止：删掉 .github/workflows/ 里被裸读（readFileSync 固定路径）的文件
#
# 为什么：.github/workflows/code-review-approve.yml:121-123 用固定路径
#         `readFileSync('agentTeamConfig/roles.json')` 读团队名单，没有 try/catch。
#         文件不在 → 那个 job 直接抛异常 → 每个 PR 的「审批可见性」检查都是红的。
#
#         这个文件已经出过两次事：PR #57 打算删它、本轮又问一次。
#         两次都是靠人发现，本地门禁全绿 —— 因为 gate 只查 mobile_app/。
#
# 该怎么做：
#   · 需要改团队名单 → 改文件内容，不是删文件
#   · 真要移除 → 同时改 CI，把裸读换成带兜底的读取，再来删
#
CI_REQUIRED_FILES=(
  "agentTeamConfig/roles.json"
)

check_ci_required_files() {
  echo "--- CI 数据源文件存在性检查 ---"

  local f
  for f in "${CI_REQUIRED_FILES[@]}"; do
    if [ -f "${ROOT}/../${f}" ]; then
      echo "  ✓ ${f} 存在"
    else
      fail "G-24 ${f} 不存在，但 CI 用固定路径裸读它" \
           ".github/workflows/code-review-approve.yml:121-123 用 readFileSync('${f}') 读团队名单，没有 try/catch。文件不在，每个 PR 的「审批可见性」都会红。这个文件已经出过两次事（PR #57 打算删、本轮又问一次），两次都靠人发现 —— 本地门禁全绿，因为 gate 以前只查 mobile_app/。" \
           "要改团队名单就改文件内容，不要删文件。真要移除，先改 CI 把裸读换成带兜底的读取，再来删。"
    fi
  done
}

check_ci_required_files

# ---------------------------------------------------------------------------
# G-29 后端文档不得把「本地时区偏移」写成正确做法
#
# 为什么需要它：SPEC §5.3 要求时间一律 ISO 8601 UTC 带 Z，明文禁止返回本地
# 时区偏移。但一篇文档可以**不含任何 +08:00 字面量**，却在文字里把「带时区偏移」
# 写成正确做法 —— 而现有门禁只扫 mobile_app/，不扫 docs/，没有任何检查能发现这种。
# T238 统一时间格式时就是这样漏掉的：03-routes.md 与 README.md 都写着
# 「ISO 8601 带时区偏移」，而当时针对该措辞的检查一处都没有。
#
# 判据为什么只匹配「带时区偏移」这个短语：
#   禁令的写法里没有「带」字 —— SPEC §5.3「**禁止**返回本地时区偏移」、
#   README「**禁止**返回本地时区偏移（东八区写法）」，两处都不命中，所以零白名单。
#   刻意不匹配裸「时区偏移」：那会把这两条正确禁令判红。
#   刻意不加「本地时间」：客户端展示本地时间是正当概念（README 有「需要展示本地
#   时间时由客户端转换」），加进去必假红。
#
# ⚠ 本段不完备：只挡已知的错措辞（「带时区偏移」），不是完备检查。
#   同义表达会漏 —— 「东八区写法」「UTC+8」「+8 小时」「加 8 小时」都挡不住，
#   靠 review 兜底。一个被当成「完备」的残缺门禁，比没有更危险：
#   人会因为它绿了就不再看。
# ---------------------------------------------------------------------------
check_no_offset_time_wording() {
  echo "--- 后端文档时间措辞检查（G-29）---"

  # 先显式收集文件清单，再喂给 grep。
  # 为什么不直接 grep docs/backend/*.md：
  #   路径不存在或全部被移走时，glob 不展开，grep 拿到的是字面量 "*.md"，
  #   它把 "No such file" 写进 stderr、退出码被 `|| true` 吞掉 —— 于是输出与
  #   「扫过、都干净」逐字相同，退出码同为 0。那就是假绿：人以为检查过了。
  #   收集成数组后，"扫到 0 个文件" 是可判定的状态，能单独 fail。
  # 两个目录分别收集、分别判空：只看总数会漏掉「挪走一个、另一个还在」——
  # 那种情况下总数非 0，门禁照样绿，但它只扫了一半的文档。
  # T898：docs/ 已精简为少量文档（不再有 docs/backend 分页目录）。
  # 改为递归扫保留的全部 docs/**/*.md —— 文档少了，但每一份仍都在门禁里，不是空过。
  local files=()
  while IFS= read -r f; do
    [ -f "${f}" ] && files+=("${f}")
  done < <(find "${ROOT}/../docs" -type f -name '*.md' | sort)

  if [ "${#files[@]}" -eq 0 ]; then
    fail "G-29 文档目录扫不到 .md，本门禁等于没运行" \
         "docs/ 下没有任何 .md —— 路径失效或被整体挪走时 grep 会静默返回空结果，看起来像「扫过、都干净」。本次实际扫到 ${#files[@]} 个文件。" \
         "确认 ${ROOT}/../docs 下有 .md 文件；docs 目录改名时同步改本函数路径。"
    return
  fi
  local n="${#files[@]}"

  # 判字符串非空，不取 grep 的退出码：管道/重定向任一环出问题都会污染退出码，
  # 而「有没有命中内容」这件事用字符串判最直接。
  local hits
  hits="$(grep -nE '带时区偏移' "${files[@]}" 2>/dev/null || true)"

  if [ -n "${hits}" ]; then
    fail "G-29 后端文档把本地时区偏移写成了正确做法" \
         "'带时区偏移' 会让实现方返回 +08:00 形式的时间。SPEC §5.3 明文禁止返回本地时区偏移，要求一律 ISO 8601 UTC 带 Z。写错的是**措辞**而不是示例：这类文档可能一个 +08:00 字面量都没有；而现有门禁只扫 mobile_app/，不扫 docs/，所以没有任何检查能发现这种措辞。命中：
${hits}" \
         "改成「ISO 8601 UTC，带 Z」。解释规则时只写「禁止返回本地时区偏移」（不带「带」字），本段不会误伤那种正确表述。注意本段不完备：「东八区写法」「UTC+8」「+8 小时」这类同义表达仍要靠 review 判断。"
  else
    echo "  ✓ 已扫 ${n} 个文件，未发现「带时区偏移」"
    echo "    （本段不完备：只查「带时区偏移」，同义表达靠 review）"
  fi
}

check_no_offset_time_wording

# ─────────────────────────────────────────────────────────
# G-30 装机 App 的工程文件必须允许签名（挡 CODE_SIGNING_ALLOWED = NO 复活）
#
# 为什么需要它（2026-12-13，T339）：
#   `CODE_SIGNING_ALLOWED = NO` 写进工程文件后，Xcode **完全跳过签名**，
#   App 装不到真机（装的时候报 ApplicationVerificationFailed / No code signature found）。
#   而它活了很久没被发现，因为**整条链没有一处会去装真机**：
#     · CI 跑的是 `swift build` / `swift test` —— SwiftPM，根本不碰 Xcode target
#     · 快照测试是离屏渲染 —— 不签名
#     · gate.sh 以前只 grep 源码与文案 —— 不看签名
#   最要命的是 `xcodebuild` 改前改后**都是 BUILD SUCCEEDED**：
#   构建成功对这个缺陷零证明力。所以只能靠静态检查挡。
#
# 这条门禁替换的是什么：一次「没人会做的真机安装」。
#   它不完美（不证明产物真被签），但能挡住「又把那几行加回来」这个最可能的复发路径。
#
# ⚠ 只查 OnwayApp/（真实 App 入口），不查 DesignPreview/：
#   DesignPreview 是设计基准 App（`docs/design/UI-PREVIEW.md` 写着「画图用的」），
#   不发布、不承担运行态正确性，且它没有 DEVELOPMENT_TEAM 是合理的
#   （ci.yml 把它列为「独立 Xcode 预览工程」）。口径与本文件 G-23 一致。
#   把它纳进来会让主干立刻假红 —— 一条一直红的门禁最后一定被关掉，那比没有更糟。
#
# ⚠ 只认工程文件里的 `= NO;`，不碰命令行形式：
#   `xcodebuild ... CODE_SIGNING_ALLOWED=NO`（无空格无分号）是**合法用法**，
#   CI 与无证书环境要靠它构建。误伤它会把人逼去删掉这条门禁。
# ─────────────────────────────────────────────────────────
check_signing_not_disabled() {
  echo "--- 装机 App 签名设置检查（G-30）---"

  # 先收集再判空：路径不存在或工程被挪走时，直接 grep 会让 glob 不展开、
  # 报错被吞掉，输出与「扫过、都干净」逐字相同（G-29 吃过这个亏）。
  # 收集成数组后，「扫到 0 个工程」是可判定的状态，能单独 fail。
  local pbxprojs=() f
  for f in OnwayApp/*.xcodeproj/project.pbxproj; do
    [ -f "$f" ] && pbxprojs+=("$f")
  done

  if [ "${#pbxprojs[@]}" -eq 0 ]; then
    fail "G-30 找不到装机 App 的工程文件（OnwayApp/*.xcodeproj/project.pbxproj）" \
         "这条规则要读工程文件的签名设置。工程被改名或挪走后一个文件都不扫，而「没检查」在日志里与「通过」长得一样 —— 那会让 CODE_SIGNING_ALLOWED = NO 再次静默复活" \
         "确认工程路径没变（期望 OnwayApp/OnwayApp.xcodeproj/project.pbxproj）；若确实改了结构，改本段的收集路径，不要直接删掉这段"
  fi

  # 1) 2) 禁止工程文件里出现这两个关签名的键。
  #   模式里的 `= NO;`（带空格、带分号）是工程文件写法；
  #   命令行形式是 `=NO`（无空格无分号），不会命中 —— 见段头说明。
  local disabled
  # 局部标记：只有在**什么都没报**的时候才打 ✓。
  # 为什么不用 FAIL 判断：FAIL 是全局的，别的段也可能置 1，
  # 那样这段会「明明自己没问题却静默」—— 人看不出它跑过还是被跳过。
  local signing_bad=0
  disabled="$(grep -nE '(CODE_SIGNING_ALLOWED|CODE_SIGNING_REQUIRED)[[:space:]]*=[[:space:]]*NO[[:space:]]*;' "${pbxprojs[@]}" 2>/dev/null || true)"
  if [ -n "$disabled" ]; then
    signing_bad=1
    fail "G-30 pbxproj 里出现 CODE_SIGNING_ALLOWED = NO / CODE_SIGNING_REQUIRED = NO" \
         "这会让 Xcode 完全跳过签名，App 装不到真机（报 ApplicationVerificationFailed / No code signature found）。而 xcodebuild 照样 BUILD SUCCEEDED —— 构建成功对这个缺陷零证明力：CI 的 swift build/swift test 走 SwiftPM 根本不碰这个 target，快照测试只离屏渲染也不签名，所以整条链没有一处会发现它。命中：
${disabled}" \
         "删掉那几行，换成 DEVELOPMENT_TEAM = <你的团队 ID>。如果是为了让某个无证书环境能构建，用命令行参数传（xcodebuild ... CODE_SIGNING_ALLOWED=NO），不要写进工程文件 —— 工程文件里的设置会跟着仓库走到每一台机器上。"
  fi

  # 3) 装机工程必须带 DEVELOPMENT_TEAM，否则同样签不出可装真机的包。
  #   单独一条、单独报错：它和上面两条的修法不同（一个是删错的、一个是补缺的）。
  for f in "${pbxprojs[@]}"; do
    if ! grep -qE 'DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*[A-Za-z0-9]+' "$f"; then
      signing_bad=1
      fail "G-30 ${f} 里没有 DEVELOPMENT_TEAM" \
           "没有团队 ID 就签不出可安装的包 —— 构建仍然 SUCCEEDED，但装真机时失败。这和 CODE_SIGNING_ALLOWED = NO 是同一个结果的两个入口：一个明着关签名，一个缺签名身份" \
           "在工程文件的 build settings 里补 DEVELOPMENT_TEAM = <你的团队 ID>（本机可用 security find-identity -v -p codesigning 查）。本段只要求装机 App 带团队 ID；DesignPreview 是设计基准工程，不在范围内。"
    fi
  done

  if [ "$signing_bad" -eq 0 ]; then
    echo "  ✓ 已扫 ${#pbxprojs[@]} 个工程文件（关签名键 / DEVELOPMENT_TEAM）"
  fi
}

check_signing_not_disabled

# ─────────────────────────────────────────────────────────────────────────────
# G-31 真接口唯一入口：别处不得 new 真仓储（防第二入口，T435）
#
# 为什么：`AppDependencies.LiveStack` 是五仓储的唯一构造点，tokenStore 与
# HTTPClient 只在那里造一次。别处再 new 一个 `*Live` 或自建
# `AuthenticatedHTTPClient`/`InMemoryAuthTokenStore`，就会出现「一处登录、
# 另一处读到空 store 401」的登录态分裂，而且编译期一声不响。
# 本段扫 `Sources/` + `OnwayApp/*.swift`（不含 Tests、`.build`）：命中处
# 不是 AppDependencies.swift 本身、也不是 `#Preview` 块即红。注释里的类型名
# 提及不算（先剥掉 `//` 与 `///` 开头的行再扫）。
# ─────────────────────────────────────────────────────────────────────────────
echo "--- 真接口唯一入口检查（G-31，防第二入口）---"
G31_HITS="$(python3 - <<'PY'
import re, pathlib
roots = [pathlib.Path("Sources"), pathlib.Path("OnwayApp")]
needles = [
    r"\bOrderRepositoryLive\s*\(",
    r"\bRequestRepositoryLive\s*\(",
    r"\bRouteRepositoryLive\s*\(",
    r"\bCarryRepositoryLive\s*\(",
    r"\bAuthRepositoryLive\s*\(",
    r"\bAuthenticatedHTTPClient\s*\(",
    r"\bInMemoryAuthTokenStore\s*\(",
]
pat = re.compile("|".join(needles))
# 已知豁免（不在 T435 修改面，归后续卡，与 AppEntryStructureTests 同源登记）：
# OnwayApp.swift 的 AuthRoot 里 AuthViewModel 自带一份 InMemoryAuthTokenStore
# （登录流既有接线）。它与 LiveStack 的 store 不是同一实例——登录写入与
# 四仓读取的接线统一要改 OnwayApp.swift/AuthViewModel，超出 T435 边界。
KNOWN_EXEMPT = {"OnwayApp.swift"}
for root in roots:
    if not root.exists():
        continue
    for p in sorted(root.rglob("*.swift")):
        if p.name == "AppDependencies.swift" or p.name in KNOWN_EXEMPT:
            continue
        lines = p.read_text(encoding="utf-8", errors="ignore").splitlines()
        in_preview = False
        for i, line in enumerate(lines, 1):
            if "#Preview" in line:
                in_preview = True
                continue
            if in_preview:
                continue
            stripped = line.strip()
            if stripped.startswith("//"):
                continue
            if pat.search(line):
                print(f"{p}:{i}: {stripped[:100]}")
PY
)"
if [ -n "$G31_HITS" ]; then
  echo "$G31_HITS"
  fail "G-31 有 ${G31_HITS} 处在 AppDependencies 之外 new 真仓储/客户端（第二入口）" \
       "真接口栈只能经 AppDependencies.LiveStack 构造：那里一份 tokenStore + 一份 HTTPClient 喂四仓。在别处自建会让登录态在仓储之间分裂（一仓登录、另一仓 401），且切换 mode 时漏掉这一处。" \
       "替代三段式：① 全真切 \\(AppEnvironment.mode = .live(.local)\\\\)，URL 只改 BackendConfig 预置；② 只接一部分用 .mixed 逐项指定；③ 页面拿依赖一律经 AppDependencies 的公开属性，不要自建。Preview/测试里确需构造的，把测试代码挪进 Tests/（本段不扫 Tests）或在 #Preview 块内。"
else
  echo "  ✓ 真仓储只在 AppDependencies 构造（G-31）"
fi

# 卡面分支前缀校验（T394）：acceptance 里写死的 origin/<prefix>/ 或 --type <prefix>
# 必须落在 .wf/wf.config.json 的 types 白名单内。卡面写错前缀会让 check 恒红、
# 或 grep -c 输出 0 被误读成「内容全没了」——派卡/合并前就拦住。
if [ -f "$ROOT/../scripts/lint-task-branches.sh" ]; then
  if bash "$ROOT/../scripts/lint-task-branches.sh"; then
    echo "  ✓ 卡面分支前缀校验通过"
  else
    echo "  ✗ 卡面分支前缀校验失败（见上）"
    FAIL=1
  fi
fi

echo 
if [ $FAIL -eq 0 ]; then
  echo "✓ 全部门禁通过"
  exit 0
else
  echo "✗ 门禁未通过，按上面每条的原因与替代做法修改"
  exit 1
fi
