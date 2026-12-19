# T862 · 玻璃重设计 ⑥ 匹配

`pages/10-send-matches` · `pages/11-send-candidate-detail` 玻璃化。
分支 `feat/T862`，基线 `96e99ed`。**additive**：不改旧 token 的既有值，不改旧组件默认外观，
不改业务逻辑 / 字段 / 文案 / 交互。

## 1. 改动摘要

| 文件 | 改动 |
|---|---|
| `mobile_app/Sources/OnwayUIKit/Components/CandidateCard.swift` | 新增 `glass: Bool = false` 构造参数（默认 `false` = 旧外观逐像素不变，旧 7 张基线 0 改动）。`glass: true` = `CardContainer(glass: .glass)` 毛玻璃卡 + `AppGlassColor`/`AppGlassType`（姓名 t22/ink、车型 t13/ink2、价格 t22/ink 等宽、ETA t13/ink2）+ teal 圆头像（`teal` 底 / `btnInk` 字）+ 软玻璃 match 胶囊（复用内部 `AppGlassChipBackground(isSelected: true)`：teal 柔底 + 1.5pt 描边）+ glass Retry（`AppButton(glass: true)`）+ 玻璃档警告图标走 `AppGlyphView(.warning)`。`glass: false` 分支所有 token/字阶/图标仍是原样。 |
| `mobile_app/Sources/OnwayUI/Send/MatchesView.swift` | 外壳：`AppScreen` → `ZStack { AppGlassCanvas(); ScrollView { VStack { AppGlassPageHeader(title: 匹配结果, subtitle: N 个匹配结果, backLabel: 返回, onBack: dismiss()); content } } }`；新增 `GlassNavBarHiddenModifier`（仅 iOS：`.toolbar(.hidden, for: .navigationBar)`）防止系统大标题/返回键与自绘页头叠两份。`.refreshable`（RefreshModifier）与 `.appToast` 原样挂在 ScrollView / 外层。内容层：`CandidateCard(glass: true)`；`EmptyStateView(style: .glass)`（无候选 / 路由失败）；`invalidInputView` 改 `CardContainer(glass: .glass)` + `AppGlyphView(.warning)`；摘要行图标 `AppGlyphView(.pickup / .forward)`；文字改 `AppGlassColor`/`appGlassType`；页底 waiting 居中 t13/ink2。文案键、分支、回调、RefreshModifier、toast 行为不改。 |
| `mobile_app/Sources/OnwayUI/Send/CandidateDetailView.swift` | 外壳同 MatchesView：`AppGlassCanvas` + `ScrollView` + `AppGlassPageHeader(title: 姓名, onBack: dismiss())` + `GlassNavBarHiddenModifier`，标题仍是 `displayName ?? vehicleModel ?? ""`。内容层：头部卡与三张明细卡 `CardContainer(glass: .glass)`；明细行 `AppKeyValueRow(glass: true)`（t15/ink2 标签 + t17/ink 值）；分数 t13 semibold teal；头像 teal 圆；主按钮 `AppButton(…, glass: true)`（`showsRequestButton == true` 时）；只读等待句改 `appGlassType(.t15)` + ink2，保留居中。三卡「有内容才渲染」、`showsRequestButton` 语义、行构造逻辑一概未动。 |
| `mobile_app/Tests/OnwayUITests/MatchesSnapshotTests.swift` | `stage()` 的底 `AppColor.background` → `ZStack(alignment: .top) { AppGlassCanvas(); view… }`（真实玻璃页底）。`lastContentRow` 的「纯底色=最后一行」假设在渐变画布上失效，改为渲染一张纯画布当参照、逐像素比对找最后内容行；`failedBottom > emptyBottom` 断言强度不变。 |
| `mobile_app/Tests/OnwayUITests/CandidateDetailSnapshotTests.swift` | `stage()` 同样换 `AppGlassCanvas`；断言/容差/文案条数（13）均未动。 |
| `mobile_app/Tests/OnwayUITests/T862GlassMatchesSnapshotTests.swift` | **新增**：CandidateCard 玻璃档 7 张基线（default / dark / lowMatch / loading / disabled / error / AX3）。 |
| `docs/evidence/T862/` | 本 README + 4 张模拟器实拍 + `baselines/` 13 张快照副本。 |

## 2. 设计对照（`docs/design/new design/redesign-2026-12-19/`）

- 画布：`AppGlassCanvas`（浅：薄荷/淡蓝柔光；深：墨绿 + 青蓝微光）—— 与实拍、快照一致。
- 页头：返回圆钮 `AppGlassBackButton`（44×44 L2 玻璃圆）+ `t40` 大标题 + `t15/ink2` 副标题（`AppGlassPageHeader`）。
- 卡片：`CardContainer(glass: .glass)` → L1 玻璃（圆角 28、1pt `glassBorder`、内高光、浅青轻投影）。
- 头像：设计页 10/11 的 teal 圆头像（`AppGlassColor.teal` 底 + `btnInk` 字，深浅自动反相）。
- 匹配度：设计页 10 的 `最顺路`/`可拼单` 软玻璃胶囊形态，用在现有唯一字段 `96% match` 上（`AppGlassChipBackground` teal 柔底 + 1.5pt 描边 + teal 字）。
- 文字层级：`t22` 姓名/价格 → `t17` 键值 → `t15` 说明 → `t13` 辅助；全部 `AppGlassType` + `AppGlassColor`，无裸 hex / 一次性字阶。
- 主按钮：`AppButton(style: .primary, glass: true)` → 浅色深胶囊、深色反相浅薄荷胶囊，文字 17/600。
- 图标：新写/玻璃档全部 `AppGlyphView`（`.pickup` / `.forward` / `.warning`）；旧档 SF Symbol 保持原样。

**刻意没加的**：设计稿里出现但现有数据/文案没有的字段（评分、已完成单量、准时率、`最顺路`/`可拼单`、可承接类型 chips 等）均未新造——卡面硬约束「不改业务/字段/文案」；以后有数据时可直接复用 T858/T869 的玻璃 chip 原语。订单链详情 `showsRequestButton == false`（T424 只读）仍只显示等待句，不出现 Request 按钮（设计页 11 有主按钮，但本页该入口语义是只读，按「交互不改」保留现状）。

## 3. 快照基线

旧 `CandidateCard_*` 7 张（`ComplexBusinessCardTests`）**未动**（`glass` 默认 false → 逐像素不变）。
重录仅 6 张（`UPDATE_SNAPSHOTS=1`，tolerance 默认 0.02 未改），已逐张看图：

| 基线 | 变化说明 |
|---|---|
| `MatchesContent_default.png` | 纯色底 → 玻璃画布；摘要行换 AppGlass 字阶 + AppGlyphView；三张卡 → 玻璃卡（teal 圆头像、t22 姓名/价格、t13 车型/ETA、96%/88%/74% 软玻璃胶囊）；waiting 句居中 t13/ink2。布局/文案/卡片数不变。 |
| `MatchesContent_default_dark.png` | 同上深色：墨绿玻璃卡 + 亮青（teal）头像/胶囊字、ink 文案、亮青描边；无浅色投影。 |
| `MatchesContent_empty.png` | `EmptyStateView(style: .glass)` 玻璃空态卡（62pt soft 圆底 + AppGlyphView(.search)）+ 外侧 hint 行 t13/ink2；仍无 Retry 按钮。 |
| `MatchesContent_failed.png` | `EmptyStateView(style: .glass)` 玻璃故障卡 + 深色胶囊 Retry 按钮；仍比 empty 串更高（`testFailureHasRetryButtonButNoCandidateDoesNot` 通过）。 |
| `CandidateDetailContent_default.png` | 头部卡玻璃（teal 头像 + t22 姓名 + t13 徽章）；三张明细卡玻璃 + `AppKeyValueRow(glass:true)`（t15/ink2 标签、t17/ink 值、分数 t13 teal）；主按钮 glass 深色胶囊。行内容/顺序不变。 |
| `CandidateDetailContent_default_dark.png` | 同上深色（墨绿玻璃卡、亮青 teal 分数/头像字、浅薄荷主按钮）。 |

**新增 7 张**（`T862_CandidateCard_glass_*`，393 宽，AppGlassCanvas 舞台）：

| 基线 | 说明 |
|---|---|
| `T862_CandidateCard_glass_default.png` | 玻璃档默认：毛玻璃卡 + teal 圆头像 + 96% 胶囊 + 玻璃字阶/色。 |
| `T862_CandidateCard_glass_default_dark.png` | 玻璃档深色：墨绿玻璃 + 亮青头像/胶囊 + 薄荷白字。 |
| `T862_CandidateCard_glass_lowMatch.png` | 78% 匹配度胶囊，文案/形态与默认一致（仅数值变）。 |
| `T862_CandidateCard_glass_loading.png` | `isRequesting: true`：该状态仍只锁整卡点击（不画按钮/转圈，与旧档语义一致）；画面与默认等价。 |
| `T862_CandidateCard_glass_disabled.png` | `disabledReason` → 卡下理由行 t13/ink2；整卡原 `.saturation(0.45)` 保留，teal 头像随之降饱和。 |
| `T862_CandidateCard_glass_error.png` | 行内错误在卡下：`AppGlyphView(.warning)` + 文案 danger + 玻璃档 Retry（`AppButton(glass: true)`）。 |
| `T862_CandidateCard_glass_default_ax3.png` | AX3：走原 AX3 分支（价格块下移、match 胶囊与等待提示上下排）；布局不裁切。注：`AppGlassType` 是固定字号（T857 设计 token），不随 Dynamic Type 放大 —— 全站玻璃字阶统一取舍，此处登记。 |

## 4. 构建 / 测试 / 门禁

- `swift build --scratch-path /tmp/onway-T862b`：**BUILD SUCCEEDED**（exit 0）。
- `swift test --scratch-path /tmp/onway-T862b`：`OnwayUITests` 全绿、`OnwayIntegrationTests` / `OnwayDomainTests` / `OnwayDataTests` 全绿；
  `OnwayUIKitTests` 1 failed = **既有 T870 flake** `T870GlassFeedbackSearchSnapshotTests.testBannerGlass`
  （`AppBanner_glass_default` 像素差超限；单跑该测试通过，与本次改动无关；Lead 已登记 T890 跟进）。
- `bash mobile_app/scripts/gate.sh`：**当前红 1 条 G-16** —— 去掉 `AppScreen` 后 `is_shell_view()`（只认 body 顶层出现 `AppScreen(`）
  把 `MatchesView` / `CandidateDetailView` 判成无基线。实测 `SnapshotHarness.render(MatchesView(…), 393×852)` 与
  `render(CandidateDetailView(…))` 都只产出 2444 字节纯画布（ScrollView 内容不参与 ImageRenderer 布局，与旧 AppScreen 同因），
  硬录 `MatchesView_default` 类基线是假网，未这么做。已 `req new` blocker `R-20261220-0335`；裁决走 ①：T889 改 gate.sh
  `is_shell_view()` 认直写玻璃外壳。`gate.sh` 不在本卡 allowed_files，未改；等 T889 合入后 rebase 再跑 gate。

## 5. 模拟器实测（真机路径 = 模拟器，非离屏）

设备：iPhone 17 Pro 模拟器（`F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8`，iOS 26.0，1206×2622）。
App 从本 worktree 源码构建（`xcodebuild -project mobile_app/OnwayApp/OnwayApp.xcodeproj -scheme OnwayApp -sdk iphonesimulator -configuration Debug -destination … -derivedDataPath /tmp/onway-T862app build` → BUILD SUCCEEDED），
`simctl install` + `simctl launch com.onway.app -uitest-autologin 1` 进入首页。

导航路径（真 UI 点击，AX 树 ref 驱动，`mcp__mobile__mobile_*`）：首页（寄件）→ 底部 Tab「订单」→ 点订单 **GP-2603**
（Pending、「已找到 2 个匹配」）→ 订单详情点「查看匹配」→ 匹配结果页 → 点第一张卡 **Amir Rahman**（AX Button 362×111）
→ 承运人详情页 → 点玻璃返回圆钮（AX label「返回」）实测回到匹配结果页。

深色：`xcrun simctl ui <udid> appearance dark`（切后导航栈保留，直接重截当前页）。

| 截图 | 页面 / 模式 | 核对要点 |
|---|---|---|
| `01-send-matches-light.png` | 匹配结果 · 浅 | 玻璃画布；返回圆钮 44×44；「匹配结果」t40 + 「3 个匹配结果」+ 路线摘要（pin + chevron，玻璃 token）；3 张玻璃卡（AR/SN/DT teal 头像、t22 姓名/价格、t13 车型/ETA、96/88/74% 胶囊、等待提示）；页底居中等候句；底部 TabBar 未动。 |
| `02-send-matches-dark.png` | 匹配结果 · 深 | 墨绿玻璃画布 + 深墨玻璃卡 + 亮青 teal 头像/胶囊字/描边；文字薄荷白；无浅色投影。 |
| `03-send-candidate-detail-light.png` | 承运人详情 · 深/浅（浅） | 页头 = 姓名大标题（Amir Rahman）+ 返回圆钮；头部卡 teal 圆头像 A + t22 姓名 + 匹配度/距离徽章；路线卡（90%）、车辆容量卡（80%）玻璃卡 + t15/ink2→t17/ink 键值行；只读等待句居中。 |
| `04-send-candidate-detail-dark.png` | 承运人详情 · 深 | 深色玻璃卡/墨绿画布/亮青分数/青绿头像；文本 ink。 |

> 说明：订单链详情 `showsRequestButton: false`（T424），故实拍只读态没有主按钮；`glass: true` 的 `AppButton` 形态由离屏基线
> `CandidateDetailContent_default(_dark)` 覆盖（`showsRequestButton` 默认 true 的预览/基线）。以上 4 张均为模拟器 `simctl io screenshot` 原始输出（未裁切/未重绘）。

## 6. 边界 / 后续

- **T889**（gate.sh `is_shell_view()` 认玻璃外壳）：本卡 push 前必须先等它合入，`git fetch` → rebase → 重跑 gate → `wf submit --task T862` → `done`。
- **T890**：既有 T870 `AppBanner_glass_default` flake 跟进（非本卡改动造成；单跑通过）。
- `AppGlassType` 固定字号 vs Dynamic Type：与 T857/T858/T869/T870 全站玻璃字阶一致；AX3 仅保留原布局分支，字号不放大（设计 token 级取舍，非本卡可单方面改）。
- 设计稿中本卡不能造的字段（评分/单量/可承接类型等）未添加；待后端字段与文案键到位后可在现有 `AppGlassChipBackground`/`AppGlassChip` 语义上补。
