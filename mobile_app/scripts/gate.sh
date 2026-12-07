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

echo "=== GP08 代码门禁 ==="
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
if grep -rn --include="*.swift" -E '\b0\.40?\b|\b0\.30?\b' "$SOURCES_DIR" 2>/dev/null | grep -vE '^[^:]+:[0-9]+:\s*//' | grep -iv 'weight\|test'; then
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
if grep -rn --include="*.swift" -E 'import (SwiftUI|UIKit|Combine|Observation)' Sources/GP08Domain/ 2>/dev/null; then
  fail "Domain 层不得 import UI 框架" \
       "Domain 必须能纯单测（不启模拟器、不依赖 UI），这是测试能跑 0.005 秒的前提" \
       "把 UI 相关代码移到 GP08UI；Domain 只留实体、状态机、仓库协议"
fi

if grep -rn --include="*.swift" -E 'URLSession|HTTPErrorMapper|statusCode' Sources/GP08Domain/ 2>/dev/null | grep -v '^[^:]*:[0-9]*: *//'; then
  fail "Domain 层不得出现 HTTP 概念（URLSession / statusCode / HTTPErrorMapper）" \
       "Domain 定义业务错误语义，不该知道「400 代表什么」；这属于 GP08Core" \
       "用 AppError 的语义 case；HTTP 码翻译放在 GP08Core/Error/HTTPErrorMapper"
fi

# ─────────────────────────────────────────────────────────
# G-11 UI 层不得直接调网络（必须走 Repository）
# 历史上 UI 直接调接口导致后端接入时改几十个文件
# ─────────────────────────────────────────────────────────
if grep -rn --include="*.swift" -E 'URLSession|HTTPErrorMapper' Sources/GP08UI/ 2>/dev/null | grep -v '^[^:]*:[0-9]*: *//'; then
  fail "UI 层不得直接使用 URLSession 或 HTTP 状态码映射" \
       "UI 直接调网络会让后端接入时改几十个文件，且每处都可能引 bug" \
       "通过 Repository 协议取数据；UI 只消费 AppError 语义类型"
fi

# ─────────────────────────────────────────────────────────
# G-12 ViewModel 不得 import SwiftUI（保证可单测）
# 这是 MVVM 能脱离 UI 测试的前提
# ─────────────────────────────────────────────────────────
if grep -rln --include="*ViewModel.swift" 'import SwiftUI' Sources/GP08UI/ 2>/dev/null; then
  fail "ViewModel 不得 import SwiftUI" \
       "import 了 SwiftUI 就只能跑 UI 测试，无法在毫秒级单测里验证状态逻辑" \
       "ViewModel 用 import Observation（@Observable）；SwiftUI 类型留给 View"
fi

# ─────────────────────────────────────────────────────────
# G-13 页面层不得自己画样式（防「每个模块重新组一套 UI」）
# 用户明确要求：大家只在框架里改，不要每模块重建一套
# ─────────────────────────────────────────────────────────
if [ -d Sources/GP08UI ]; then
  if grep -rn --include="*.swift" -E 'Color\(|Font\.system\(size:' Sources/GP08UI/ 2>/dev/null | grep -v '^[^:]*:[0-9]*: *//'; then
    fail "页面层不得直接写 Color(...) 或 Font.system(size:)" \
         "每个模块自己画样式会导致圆角/字号/间距逐页漂移——这正是要避免的" \
         "用 GP08UIKit 的 AppColor / AppFont / AppSpacing token"
  fi

  # G-14 页面不得直接写 Button / TextField，必须用 AppButton / AppTextField
  if grep -rn --include="*.swift" -E '^[^/]*\b(Button|TextField|SecureField)\s*\(' Sources/GP08UI/ 2>/dev/null | grep -v '^[^:]*:[0-9]*: *//' | grep -v 'AppButton\|AppTextField'; then
    fail "页面层不得直接使用 Button / TextField 原生构造" \
         "各页自己写按钮会让禁用态、加载态、触控高度不一致" \
         "用 GP08UIKit 的 AppButton / AppTextField"
  fi

  # G-15 裸数值间距
  if grep -rn --include="*.swift" -E '\.padding\([0-9]+\)|\.frame\(height: [0-9]+\)' Sources/GP08UI/ 2>/dev/null | grep -v '^[^:]*:[0-9]*: *//'; then
    fail "页面层不得使用裸数值间距" \
         "4pt 网格是设计体系的基础，裸数值会破坏节奏" \
         "用 AppSpacing.xs/sm/md/lg/xl 或 AppRadius.*"
  fi
fi

# ─────────────────────────────────────────────────────────
# G-08 每个源文件必须有对应测试（测试是硬门禁）
# ─────────────────────────────────────────────────────────
echo ""
echo "--- 测试覆盖检查 ---"
for f in "$SOURCES_DIR"/GP08Domain/*.swift "$SOURCES_DIR"/GP08Core/Error/*.swift; do
  [ -e "$f" ] || continue
  base=$(basename "$f" .swift)
  # Repositories.swift 是纯协议定义，无逻辑可测
  if [ "$base" = "Repositories" ]; then continue; fi

  if ! ls Tests/GP08DomainTests/ 2>/dev/null | grep -qi "$base"; then
    # 退化检查：是否有任何测试文件引用该类型
    if ! grep -rq "$base" Tests/ 2>/dev/null; then
      fail "源文件 $base.swift 没有对应测试" \
           "用户明确要求任何功能必须带 unit test，缺测试的提交一律打回" \
           "在 Tests/GP08DomainTests/ 下创建 ${base}Tests.swift"
    fi
  fi
done

# ─────────────────────────────────────────────────────────
# G-09 测试必须是实质断言，不是「不崩溃」
# ─────────────────────────────────────────────────────────
echo ""
echo "--- 断言质量检查 ---"
TESTDIR="Tests/GP08DomainTests"
if [ -d "$TESTDIR" ]; then
  # 找只有 XCTAssertTrue(true) 或 XCTAssertNoThrow 没有具体值的测试
  if grep -rn --include="*.swift" 'XCTAssertTrue(true' "$TESTDIR" 2>/dev/null | grep -v 'fileprivate 保护'; then
    fail "禁止 XCTAssertTrue(true) 这种空断言" \
         "空断言让测试永远通过，等于没测（形式测试）" \
         "断言到具体的值、类型或错误，例如 XCTAssertEqual(result, .expected)"
  fi
fi

echo ""
if [ $FAIL -eq 0 ]; then
  echo "✓ 全部门禁通过"
  exit 0
else
  echo "✗ 门禁未通过，按上面每条的原因与替代做法修改"
  exit 1
fi
