# T861 · 玻璃重设计 ⑤ 寄件三步（B1 包裹 / B3 时间 / B4 核对）模拟器证据

- 分支 `feat/T861`（起点 `origin/onway-ios` @ `96e99ed`，已含 T857 基座 + T858/T869/T870 控件层）
- 设备：iPhone 17 Pro 模拟器（UDID `87B08E65-9BFB-444A-9671-FF0DFEEDB2F2`，iOS 26.0，已 booted）；语言 `-AppleLanguages '(zh-Hans)' -AppleLocale zh_CN`，`.mock` 数据
- 构建：`xcodebuild -project OnwayApp/OnwayApp.xcodeproj -scheme OnwayApp -configuration Debug -destination 'platform=iOS Simulator,id=87B08E65-9BFB-444A-9671-FF0DFEEDB2F2' -derivedDataPath /tmp/t861-dd build` → **BUILD SUCCEEDED**
- 截图：`xcrun simctl install` → `xcrun simctl ui <udid> appearance light|dark` → `xcrun simctl launch <udid> com.onway.app -uitest-autologin 1 -t861-verify-step <1|2|3> -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN` → `xcrun simctl io <udid> screenshot`（1206×2622）

## 截图（本目录，6 张 = 3 页 × 浅/深）

| 文件 | 页面 |
|---|---|
| `01-step1-parcel-light.png` | Step 1 of 3 包裹（浅）：玻璃 canvas / 单个毛玻璃返回圆钮 / 标题「包裹」/ 第 1 步，共 3 步 / teal step bar / 说明句 / 尺寸 4 圆 chip / 物品类型 5 胶囊（包裹选中 teal 描边）/ 重量胶囊 / 数量玻璃步进 / 虚线备注框 / 底部玻璃主按钮「下一步」 |
| `02-step1-parcel-dark.png` | 同上深色（墨绿 canvas + 光晕；chip/胶囊为深玻璃 + 亮青描边；主按钮浅玻璃 + 深字） |
| `03-step2-time-light.png` | Step 2 of 3 时间（浅）：玻璃页头「时间 / 第 2 步，共 3 步」/ 玻璃分段（取货预约时间 选中）/ 玻璃卡 + L2 玻璃日期槽（时钟 glyph + `12 Dec 2026, 15:00`）/ 底部玻璃「继续」 |
| `04-step2-time-dark.png` | 同上深色 |
| `05-step3-review-light.png` | Step 3 of 3 核对（浅）：毛玻璃返回圆钮 + **居中 inline 标题「核对」** / 细 Route Thread（包裹 · 时间 · 核对，当前步 teal 光环）/ 玻璃地址卡（P soft + D teal 圆徽章、点线连接、联系人）/ 玻璃订单详情卡（物品/备注/寄送方式/取件 行，AppKeyValueRow glass、chips）/ 玻璃推荐金额卡（teal 小标、RM 20 hero、玻璃 −/＋ 圆钮、现金结算说明）/ 底部玻璃「提交请求」 |
| `06-step3-review-dark.png` | 同上深色（玻璃卡深墨绿、teal 标签亮青、RM 白字、浅玻璃主按钮） |

### 截图用的临时 seed（仅本机，未提交、已完全还原）

为在模拟器里直达三页，截图构建期间曾在 `HomeView` 里临时加一个 `-t861-verify-step 1|2|3` 启动参数钩子（仅 `onAppear` 里 seed 状态并设 `path`）：
- `pickupAddress = HomeSendAddress.samplePickup`、`dropoffAddress = HomeSendAddress.sampleDropoff`
- `sendParcel = SendParcelDraft(kind: .parcel, dimensions: ParcelDimensions(length: "50", width: "40", height: "30"), weightText: "3", quantity: 1, note: "")`
- `sendTime = SendTimeDraft(mode: .exact)`（默认 2026-12-12 15:00）
- step 1 → `path = [.sendParcel]`；step 2 → `[.sendParcel, .sendTime]`；step 3 → `[.sendParcel, .sendTime, .sendReview]`

**该钩子已从 `HomeView.swift` 整段删除**（`git status` 无 HomeView 改动）；最终提交的 App 代码不含任何 `-t861-verify-*` 参数/后门（`grep t861-verify` 在 Sources 为空，仅本 README 提及）。截图即最终提交的玻璃页面代码。

**截图初始态说明（seed 产物，非缺陷）**：
- Step1 截图里尺寸 M / 重量 3 kg 未高亮：`sizePreset`、`selectedWeightPreset` 是页面本地 `@State`（需用户点选），不来自草稿；`SendParcelView(initial:)` 无预选尺寸/重量预设入口（既有交互，文案/字段/校验不改）。
- Step1 说明句中文是既有 `send.parcel.caption` 文案「这些信息有助于…合适的车辆。」（设计帧中文为另一句；本卡**文案不改**）。
- Step2 分段中文是既有 `send.time.mode.*`（取货预约时间 / 取货时间段）；设计帧写「出发预约时间/时间段」；本卡**文案不改**（承运侧走自己的文案）。
- Step3 的 P/D 行带联系人副行、Item 行 chips 显示 `Custom / 3 kg`、备注行「—」（seed 备注为空、dimensions 50×40×30 未命中预设）—— 都是 `reviewDraft()`/`parcelCargoItems()` 对 seed 数据的既有回显，不是本次视觉改动的产物。

## 代码改动（只改 allowed 内 3 个 Send 视图 + Tests）

| 文件 | 改动 |
|---|---|
| `Sources/OnwayUI/Send/SendParcelView.swift` | 新增 internal `SendGlassScreen<Content, Footer>`：`ZStack{AppGlassCanvas(); ScrollView{ AppGlassPageHeader + content }.safeAreaInset(edge:.bottom){ AppFooterBar{footer}.offset(y: footerKeyboardOffset) }}` + `.toolbar(.hidden, for: .navigationBar)`（iOS）+ `.scrollDismissesKeyboard(.interactively)` / `.scrollBounceBehavior(.basedOnSize)`；**复刻 T840 的键盘通知→纯函数 offset→footer 钉回物理屏底**（`.keyboardWillShow/.keyboardWillChangeFrame` 更新、`.keyboardWillHide` 归 0；macOS/iOS 条件编译，macOS offset 恒 0）。`SendParcelView` 外壳 AppScreen→SendGlassScreen（`AppGlassPageHeader(title: subtitle: step: AppGlassPageStep(current:1,total:3), backLabel: L10n map.picker.back, onBack dismiss)`），footer `AppButton(SendParcelCopy.nextTitle, isEnabled: isNextEnabled, glass: true)`；`SendParcelContent` 去掉内嵌 AppStepBar（页头已画 glass step bar）、caption→`.appGlassType(.15)/AppGlassColor.ink2`、`AppParcelOptions(… glass: true)`、blockerHint 图标→`AppGlyphView(.info,13)` + t13/ink2。逻辑/绑定/校验/回调原文未改。 |
| `Sources/OnwayUI/Send/SendTimeView.swift` | `TimeModeContent`：去掉内嵌 AppStepBar；`AppSegmentedControl(glass: true)`；`CardContainer(glass: .glass)`；`AppDatePicker(… glass: true)` ×3；`nextButton` / footer `AppButton(… glass: true)`；blocker→t13/danger。`SendTimeView` 外壳→SendGlassScreen(step 2/3)。 |
| `Sources/OnwayUI/Send/SendReviewView.swift` | 外壳 AppScreen→`SendGlassScreen(showsHeader:false)` + `reviewInlineHeader`（`AppGlassBackButton` + 居中「核对」t17 semibold）+ footer `AppButton(… isLoading:isSubmitting, glass: true)`；`titleDisplayMode` 参数保留兼容（玻璃页恒 inline）。内容层：routeThread/dots/halo/标签→AppGlassColor.teal/soft/ink/ink2；地址 P/D 徽章→soft+teal / teal+btnInk、点线→teal2；主卡/金额卡→`.glassSurface(.glass, radius: AppGlassRadius.card)`（仍各自 `.padding(Self.cardPadding)`）；分隔线→AppGlassColor.strip；`AppKeyValueRow(… glass: true)`；note 行图标→`AppGlyphView(.note/.documents,20)`、More/Less chevron→`AppGlyphView(.chevronUp/.chevronDown,11)`；金额 ± → `AppIconButton(… glass: true)`；字色全部 AppGlassColor；金额 hero 保留 `AppFont.amountHero`；逻辑/回调/文案/行结构未改。 |
| `Tests/OnwayUITests/SendParcelStructureTests.swift` | 4 个钉旧实现的结构断言跟实现更新（未放宽）：①步骤条→`AppGlassPageHeader(` + `step: AppGlassPageStep(current: 1, total: 3)`（仍禁 total:4）；②骨架→`SendGlassScreen(` + `AppGlassCanvas()` + `ScrollView {`（仍禁 scrolls:/titleDisplayMode:/keyboardPadding:）；③UIKit 原语组件列表 `AppScreen(`→`SendGlassScreen(`；④Review inline→`showsHeader: false`+`private var reviewInlineHeader: some View`+`titleDisplayMode` 参数仍在（HomeView 仍传 `.inline` 的断言未改）。 |
| `Tests/OnwayUITests/T861SendGlassTests.swift`（新） | 5 个测试：玻璃脚手架/页头（SendGlassScreen、AppGlassCanvas、ScrollView、safeAreaInset+offset、scrollDismissesKeyboard、无 ignoresSafeArea(.keyboard)、无旧 AppScreen、step 1/3 与 2/3、Review inline）；B1/B3/B4 的 glass 传参（AppParcelOptions glass、3 个 AppDatePicker 的 glass 传参计数≥6、AppButton glass、两张 glassSurface(.glass, AppGlassRadius.card)、AppIconButton ×2 glass、AppGlyphView、amountHero、无推荐值 opacity 等）；三页非注释代码 **0 个 AppColor. / Image(systemName:**。 |

## 快照基线（G-16）：11 张重录，全部为玻璃换肤；尺寸未变、0% 黄

用 `UPDATE_SNAPSHOTS=1 swift test --filter …` 精确重录（SendParcelSnapshotTests 整类；OrderFlowSnapshotTests 仅 9 个失败方法），`git status` 只出现下列 11 张 PNG 的 `M`，env 未动、其它基线 0 改动：

| 基线 | 尺寸 | vs 旧版差异（>2 通道） | 黄条 |
|---|---|---|---|
| SendParcelContent_default / _dark | 358×620 | 28.49% / 27.85% | 0.00% |
| SendTimeContent_default / _dark | 358×400 | 55.95% / 54.56% | 0.00% |
| TimeModeContent_default / _dark | 358×400 | 55.95% / 54.56% | 0.00% |
| SendReviewContent_default / _dark | 358×600 | 78.91% / 70.16% | 0.00% |
| SendReviewContent_longText | 358×720 | 68.58% | 0.00% |
| SendReviewContent_longText_ax1 | 358×1180 | 41.84% | 0.00% |
| SendReviewContent_noAmount | 358×560 | 74.96% | 0.00% |

原因逐张：三页内容层全部从旧 AppColor/实心 surface 换成 AppGlassColor/AppGlassCanvas 系 token + 玻璃 chip/胶囊/卡片/日期槽/玻璃主按钮（`SendParcelContent` 是 AppParcelOptions(glass:true)+caption/提示；`SendTimeContent`/`TimeModeContent` 是 glass 分段+玻璃卡+玻璃日期槽+玻璃按钮；`SendReviewContent` 全部换色 + 两张 glassSurface + 玻璃圆钮）。`SendReviewContent_longText*`/`noAmount` 是同一内容层的长文本/无推荐值变体，随同一套视觉变化。旧 `TimeModeContent_dark`（role .carry）也随共享 `TimeModeContent` 一起变（源码中它现仅被 SendTimeView 使用；App 无 carry 调用）。**未放宽任何断言/容差**（SnapshotHarness 默认 0.005 未动；只重录了因本次改版必然变化的 11 张；其余 900+ 快照与 24 张 T858 新玻璃基线未动）。

## 边界 / 未做（如实说明）

- **不新增/不修改 L10n**（不在 T861 allowed）：`AppGlassPageHeader(backLabel:)` 与 `AppGlassBackButton` 的读屏文案复用已入库的 `map.picker.back`（返回 / Back）；页面其它文案全部沿用既有 `SendParcelCopy` / `SendTimeCopy` / `SendReviewCopy`。
- **B1 内嵌输入段**：`AppParcelOptions(glass: true)` 的 glass 分支由 T858 提供；其中「自定义重量」`bareInput`、XL 的自定义长宽高输入、「Note 内嵌输入」等仍沿用 T858 README §六 的边界（T858 未玻璃化，仍 AppTextField 旧样式），本卡不改 UIKit。
- **Step1 的 `sizePreset` / `selectedWeightPreset`** 是 `AppParcelOptions` 内部 @State，页面只传 `dimensions/weightText` Binding；截图初始态不预选（既有交互）。
- **失败/禁用态**：`AppButton(glass:true, isEnabled:false)` 由 T858 的 disabled token 画灰（B1 空草稿时按钮即此态；截图 seed 已把步骤一填齐所以为可点）；B3 `AppDatePicker(glass:true)` 的日期选择弹窗是 T858 的 T841 修复（点槽整行 → 系统 graphical/wheel popover），本卡未改其逻辑。
- **键盘**：`SendGlassScreen` 复刻 AppScreen T840 的 footer offset（键盘可见时 footer 被盖在物理屏底、不上浮；键盘收起归 0），SwiftUI 根尊重键盘 → ScrollView 自动缩/滚聚焦框。本卡只做编译 + 离屏/截图验证，未额外录键盘弹起态截图（T840 同源逻辑已由 `AppScreenKeyboardOffsetTests` + 本页实现照搬）。
## 验证

- `swift build`：exit 0。
- `swift test`（已 rebase 到主干 `04a7ef7`，含 T864/T889）：**UITests 487 tests / 0 failures**（470 旧 + T864 新增 12 + 5 新 `T861SendGlassTests`；含 4 个改后的结构断言、11 张重录基线比对、T804/T770/T774/T745 等既有断言全绿）；UIKit 305 / Integration 9 / Domain 118 / Data 77 除 `testBannerGlass` 外全绿。`testBannerGlass`（T870 的 `AppBanner_glass_default`）在「跑整个 OnwayUIKitTests 模块」时顺序相关失败，单跑 `T870GlassFeedbackSearchSnapshotTests` 全过，且在干净 `96e99ed` 检出同样复现 → **主干既有 flake（已开 T890），与 T861 无关**。
- `bash scripts/gate.sh`：**T889 合入主干（`04a7ef7`）并 rebase 后复跑 → exit 0（全部门禁通过）**。T889 前本卡页面壳已不再是 `AppScreen`，旧 G-16 的 `is_shell_view()` 只认 `AppScreen` 会报三页 0 基线；由 T889 集中把 `*GlassScreen` 壳按结构判为 shell 免像素基线，**本卡未改 gate.sh/EXEMPT**（仅用 T889 的版本在临时树预演过，已删）。
- 最终提交不含临时截图钩子（`grep -rn "t861-verify" Sources` → 0 命中；仅本 README 的说明文字）。
