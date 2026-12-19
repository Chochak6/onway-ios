# Onway 现行组件规格 COMPONENTS

> **以主干 `bb4cbec`（2026-12-19）源码为准；旧版规格已随 T844 清理。**
> 本文件 2026-12-19 由 T850 重写：只登记当前 `OnwayUIKit` 存活组件与源码真值；被清理的旧版文档见 [`CLEANUP.md`](CLEANUP.md)。
> **真值顺序**：`mobile_app/Sources/OnwayUIKit/Tokens/*.swift` 与 `mobile_app/Sources/OnwayUIKit/{Primitives,Components}/*.swift` ＞ 本文件。源码与本文不一致时改本文，不改源码来「对文档」。

| 项 | 值 |
|---|---|
| 版本 | 现行版 **v2.1**（2026-12-19：T853 按 T852 复审逐条对源码更正 7 处；**T856 修 3 处残留 + 2 小项**；v2.0 为同日 T850 重写；旧 2026-12-08 v1.0 已随 T844 清理） |
| 基准 | 主干 `origin/onway-ios` = `bb4cbec` |
| 平台 | iOS 原生 SwiftUI（最低 iOS 16），组件库 `OnwayUIKit` |
| 当前界面 | 中文 UI；淡灰底 `#F2F2F7`、白卡 + 发丝描边（**CardContainer 默认 0.5pt `glassHairline`；`showsOutline` 时才叠 1pt `outline`**）、卡片圆角 24、胶囊主按钮、蓝色选中三 Tab；Sender 三步（包裹→时间→核对）、Carrier 三步（运力→时间→核对→发布后回首页 + 悬浮卡「正在匹配订单」）；T849 的 Carrier 4 步/联系信息**未合入 `bb4cbec`**，不计入本表真值 |
| 本文件负责 | 现行组件的用途、尺寸、圆角、颜色 token、关键态（正常 / disabled / error / loading / 深色） |

---

## 1. Token 真值（摘自 `OnwayUIKit/Tokens/`）

### 1.1 颜色 `AppColor`（浅 / 深）

| token | 浅色 | 深色 | 典型用途 |
|---|---|---|---|
| `primary` | `#0F766E` | `#5EEAD4` | 品牌青：链接、选中、强调图标 |
| `onPrimary` | `#FFFFFF` | `#04211D` | 品牌色上的字 |
| `primaryActionFill` | `#0F172A` | `#F8FAFC` | 主按钮底（深浅反相） |
| `primaryActionLabel` | `#FFFFFF` | `#0F172A` | 主按钮字 |
| `background` | `#F2F2F7` | `#000000` | 页面底 / 分组底 |
| `surface` | `#FFFFFF` | `#1C1C1E` | 卡片、面板、TabBar 底 |
| `border` | `#E2E8F0` | `#1F2937` | 通用描边色 token（**不是卡片默认描边**；卡片见下 `CardContainer` 默认 0.5pt `glassHairline`，`showsOutline` 叠 1pt `outline`） |
| `textPrimary` | `#0F172A` | `#F8FAFC` | 主文字 |
| `textSecondary` | `#4B5563` | `#9CA3AF` | 次文字、说明句 |
| `textDisabled` | `#AEAEB2` | `#636366` | 禁用字、占位、chevron |
| `textTertiary` | `#8E8E93` | `#8E8E93` | 三级文字 |
| `addressTileFill` | `#E9EBF1` | `#1C2128` | 首页地址 tile 底 |
| `primaryBorderSoft` | `#B7CFCB` | `#2E514C` | 品牌柔边 |
| `canvas` | `#F2F2F7` | `#000000` | 画布底 |
| `danger` | `#B91C1C` | `#F87171` | 错误、删除 |
| `success` / `progress` / `info` | `#15803D` / `#B45309` / `#1D4ED8` | `#4ADE80` / `#FBBF24` / `#60A5FA` | 成功 / 进行中 / 信息（含对应 `*Bg` 淡底） |

其余语义色（`tileFill`、`segmentTrack`、`primaryContainer`、`primaryContainerSoft`、`outline`、`hairline`、`glassHairline`、`*Bg`）直接读 `Tokens/AppColor.swift`；**不得在页面里写十六进制**。

### 1.2 圆角 `AppRadius`（T795 现行）

| token | 值 | 用于 |
|---|---|---|
| `sm` | 8 | 小徽章、标签、图标托（28 档） |
| `md` | 10 | 图标托、chip、ChoiceGrid 选项 |
| `lg` | 14 | 中位阶 |
| `input` | 14 | 输入框语义别名（见 §2.4 的源码例外） |
| `button` | 14 | 按钮语义别名（实际 AppButton 已是 Capsule，见 §2.3） |
| `card` | **24** | 卡片 / 浮层卡 / Banner / 分组浮卡 |
| `sheet` | **36** | Sheet / 抽屉 `presentationCornerRadius` |
| `capsule` | 9999 | 胶囊按钮、分段、Toast、胶囊 chip |

全部 `.continuous` 曲率。

### 1.3 间距 `AppSpacing` / 字阶 `AppFont` / 描边 `AppStroke`

- `AppSpacing`：`xs 4 / sm 8 / md 12 / lg 16 / xl 24 / xxl 32`；`pageHorizontal 20`、`cardPadding 16`。
- `AppFont`（SwiftUI 语义样式，禁止 `Font.system(size:)`）：`display(.largeTitle) / titleLarge(.title2) / title(.title3) / headline(.headline) / body(.body) / callout(.callout) / subheadline(.subheadline) / caption(.caption) / captionSmall(.caption2) / monoDigits(.body.monospacedDigit())`。
- `AppStroke.hairline = 1pt`；**卡片默认描边是 `CardContainer` 的 0.5pt `AppColor.glassHairline`（不是 hairline 1pt；`showsOutline` 才叠 1pt `outline`）；分段选中描边用 `AppColor.hairline` 0.5pt**；`tileFill` 用于禁用底/未达步骤段/小图标托底。
- `AppIcon`：容器图标名与 `Media.xcassets` 同名（`cargo-*`、`vehicle-*` 等），见 `Tokens/AppIcon.swift`。

---

## 2. `OnwayUIKit/Primitives/` 现行原语（29 个源文件）

> 每个组件只列源码现状要点；精确参数见各 `.swift` 文件。所有组件支持浅/深双主题（颜色走动态 token）。

### 2.1 页面骨架

| 组件 | 用途 | 尺寸 / 圆角 / token | 关键态 |
|---|---|---|---|
| `AppScreen` | 页面根骨架：内容滚动槽 + 导航标题 + footer | 左右 `pageHorizontal 20`；页面底 `background`/`canvas`；**大标题用系统 `.navigationTitle(title)` + `.navigationBarTitleDisplayMode(.large/.inline)`（由系统导航栏渲染），不是 `AppFont.display`/`titleLarge`** | 可滚动内容 + 固定 footer（主按钮在底部安全区）；深色随 token 反相 |
| `AppBackdrop` | 页面全局画布底 | 纯色 `AppColor.canvas`（浅 `#F2F2F7` / 深 `#000000`） | 无旧版双层光斑/玻璃折射 |
| `AppInsetGrouped` | 分组列表容器（inset grouped 风） | 分组卡圆角 `AppRadius.card` 24；背景 `background`，卡面 `surface` | 浅/深同一结构 |
| `AppSheet` | 底部 Sheet 容器 | 顶部圆角 `AppRadius.sheet` 36（`presentationCornerRadius`）；header 标题 `AppFont.titleLarge`、副标 `callout`；内容左右 20 | 可拖动关闭；深色 `surface` 底 |
| `AppList` / `AppListRow` | 设置/菜单列表与行 | 行 `minHeight 56`；title `body`，副标题 `caption`；右侧值 `subheadline + textSecondary`；分隔线 `hairline` 1pt | 按压高亮；chevron `textDisabled`；禁用文字 `textDisabled` |

### 2.2 表单与输入

| 组件 | 用途 | 尺寸 / 圆角 / token | 关键态 |
|---|---|---|---|
| `AppTextField` | 单行输入框（原生 UITextField 包装） | **常态源码**：`minHeight 48`、水平 padding 14、垂直 11、**硬编码 `RoundedRectangle(cornerRadius: 12)`**、`segmentTrack` 灰底、无描边；文字 `body`/`textPrimary`，占位 `textDisabled` | 聚焦：`primary` 3pt 柔光环（opacity 0.25，不占布局）；禁用：`background` 底 + `textDisabled` 字；`kind` 支持数字/车牌等键盘；胶囊 `.capsule` 仅搜索显式选用（`AppRadius.capsule`） |
| `AppFormRow` | 表单行（标签 + 内容） | 标准档 `minHeight 56`，紧凑只读档 `minHeight 44`；分隔线 0.5pt；label `caption`，值 `body`/`subheadline` | 错误/必填提示 `danger`；禁用 `textDisabled`；AX3 大字号由内容撑开 |
| `AppPicker` | 选项选择器（菜单/滚轮入口） | 行高随内容；圆角 `AppRadius.input`；frame 由调用方定 | 选中 `primary`；禁用 `textDisabled` |
| `AppDatePicker` | 日期/时间选择 | 输入槽圆角 `AppRadius.input` 14；触发区与 TextField 同高风格 | 聚焦/展开系统 picker；禁用降透明度/`textDisabled` |
| `AppToggle` | 开关行（原生 `Toggle`） | 标签 `body`；行 padding `pageHorizontal`；tint **`AppColor.primary`** | on=`primary` 轨 + 白钮、off=`segmentTrack`/系统；禁用：label `textDisabled` + 关闭/灰显 |
| `AppSegmentedControl` | 胶囊分段（寄件/承运、预约/时间段、拼车/专车…） | 轨道 **Capsule**、padding 3、未选轨 `segmentTrack`（`segmentTrackFill`）；**选中项 = `AppColor.surface` 胶囊 + `.stroke(AppColor.hairline, lineWidth: 0.5)` 半 pt 发丝描边，无 shadow**；文字 `caption`（选中 `.medium`），选中字 `textPrimary` / 未选 `textSecondary` | 选中/未选；**源码无 disabled 分支**（要禁用由调用处自行处理）；**刻意不加隐式动画**：高亮瞬时切换（源码注释 174–186：为快照确定性，若将来要滑动用 `matchedGeometryEffect` 并固定动画进度） |

### 2.3 按钮

| 组件 | 用途 | 尺寸 / 圆角 / token | 关键态 |
|---|---|---|---|
| `AppButton` | 主/次/文字/淡底/危险按钮 | 高 **默认 50**（调用方可传 56/46 等），宽度随容器（常见全宽）；**`Capsule(style: .continuous)` 全胶囊**；文字 `AppFont.headline`；左右 padding ≥ 16 | `.primary` 底 `primaryActionFill` + 字 `primaryActionLabel`；`.secondary` / `.text` 无底 + 字 `primary`；`.tinted` 底 `primaryContainer` + 字 `primary`；`.danger` 底 `danger` + 字 `onPrimary`；`.destructive` 无底红字 `danger`。**disabled**：非文字样式禁用底 = **`AppColor.tileFill`**（文字-only 样式底 `.clear`），字/图标 `textDisabled`（源码 `backgroundColor` 188–190）；**loading**：`ProgressView` 同前景色、隐藏标题；带可选前置 SF Symbol（`headline` 字号） |
| `AppPlainButton` | 无底/无胶囊的轻量点按（图标或文字链接） | 由内容决定，最小触控 44×44；默认 `primary` 字 | 按压高亮；禁用 `textDisabled` |
| `AppIconButton` | 白色圆角图标钮（地图、导航动作等） | 常见 44×44 圆形/圆角；图标 SF Symbol `AppFont.title.weight(.medium)` | 常态 `surface` + 轻阴影；禁用降透明度（以源码为准） |
| `AppPriceDock` | 底部价格/结算停靠栏 | 由内容撑开；标题 `caption`，价格 `titleLarge`；底 `surface` | 用于核对/详情底部金额说明 |

### 2.4 选项、步进与业务输入原语

| 组件 | 用途 | 尺寸 / 圆角 / token | 关键态 |
|---|---|---|---|
| `AppChoiceGrid` | 选项网格（Size、车型、weight 等；`LazyVGrid` + `GridItem(.flexible())` 等分列） | 选项圆角 `AppRadius.md` 10；**列宽由 `LazyVGrid` 弹性等分，源码无固定 76×76 常量**；主字 `titleLarge`、说明 `caption`（`AppRadius.md` 见 176–180 行） | 选中/未选走 `primaryContainer`/`tileFill` 等 token；**全文件无 `disabled`/`textDisabled` 实现，不要声称支持禁用** |
| `AppParcelOptions` | 包裹选项面板（物品类型/尺寸/重量等胶囊 chip + 备注 + 数量） | 胶囊 chip 用 `AppRadius.capsule`；输入槽 `input` 14。**`AppStepper` 本体（`AppParcelOptions.swift:810–879`）是裸 `HStack(spacing:0)`，无外框**：`minus` 圆钮 + `Spacer(minLength: sm)` + `Text(valueText).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)` + `Spacer` + `plus` 圆钮；圆钮 `Image(systemName:)` 为 `AppFont.body.weight(.semibold)`、命中框 `AppTouchTarget.minimum`（44×44）、`Circle().fill(AppColor.segmentTrack)`；组件不收边界/禁用参数（边界=调用处 `ClosedRange`，整组禁用用调用处 `.disabled(...)`）。**外部胶囊在 `quantitySection`（≈285–322）**：`.font(AppFont.body.weight(.bold))`、`.fixedSize(horizontal:true)`、`.padding(AppSpacing.xs)`，背景 `Capsule().fill(AppColor.surface)` + `.overlay(Capsule().stroke(AppColor.outline, lineWidth: AppStroke.hairline))`（1pt） | 选中 chip：`soft` 底 + `primary` 描边/字；未选 **`segmentTrack`** 底 + `textSecondary`（源码 `AppParcelOptions.swift:637`）；禁用 `textDisabled`（数量整组由调用处 `.disabled(!isEnabled)` 自动灰化） |
| `AppSearchPanel` | 地址/地点搜索面板（含 `AppSearchField`） | 搜索框圆角 `AppRadius.md` 10 / 胶囊，高约 44；面板 `surface`；结果行 `minHeight 56` | 聚焦 `primary` 边；空结果空态；加载 LoadingIndicator |
| `AppPartyPairRow` | **复核页专用：寄件人 / 承运方「双方紧凑同行」**（`PartyBrief(displayName, avatarSymbol, ratingText, metaText)`；与地址/地图无关）。单人态（`carrier == nil`）承运方整块不渲染、不留空位 | 头像 **32×32 SF Symbol**（`title`、`textSecondary`）；姓名 `subheadline.medium`、`textPrimary`；星级/车型评分辅助行 `caption`、`textSecondary`；双人格间 `Divider()`，整体 `HStack(spacing: AppSpacing.md)`、格内 `spacing: sm`；总高约 76pt（双格同高）；外壳卡片由页面给 | `carrier == nil` 时只渲染 Sender 单格（无「待分配」占位）；`ratingText` / `metaText` 为 nil 对应行不渲染；**与取/送地址 tile、P/D 圆徽章、地图钮无关** |
| `AppContactSheet` | 联系人选择底部 Sheet | 继承 `AppSheet`（`sheet` 36）；行 `minHeight 56`；搜索用 `AppSearchPanel` | 选中回填；空态；禁用 |
| `AppNoteSheet` | 备注输入 Sheet（可选备注编辑） | 继承 `AppSheet`（36）；多行 TextField 圆角 `AppRadius.input` 14；标题 `titleLarge`、说明 `callout` | 字数上限错误 `danger`；取消/保存 |
| `AppBanner` | 页内提示条（路线摘要、通知） | 圆角 `AppRadius.card` 24；内边距 16；说明 `caption`；常用 `tileFill`/`primaryContainerSoft` 底 | 信息/成功/警告/错误色走 `info/success/progress/danger` 与其 `*Bg`；可带图标与尾部动作 |
| `AppToast` | 轻提示 | 胶囊 `Capsule`；padding `AppSpacing.md` 12；文字 `subheadline` | 浮层自动消失；深色 `surface` 反相 |

### 2.5 进度、反馈与可选标签

| 组件 | 用途 | 尺寸 / 圆角 / token | 关键态 |
|---|---|---|---|
| `AppStepBar` | 分步进度条（Sender 3 步 / Carrier 3 步；T849 将扩为 4 步，未合入 `bb4cbec`） | `HStack(spacing: 6)` 等分 `total` 段（默认 total=4）；每段 `Capsule()` 高 **4**（外 `padding(.vertical, AppSpacing.xs)`）；**已达段（index ≤ current）= `AppColor.primary`，未达段 = `AppColor.tileFill`**（源码 25–27 行；无 `line` token） | `current/total` 驱动；全部完成即全 `primary`；越界夹到 1...total；`accessibilityHidden(true)` |
| `LoadingIndicator` | 加载指示（卡片/行内） | 圆角 `AppRadius.card` / `sm` 容器按场景；指示器 tint `primary` | 进行中；骨架/占位（`surface`/`tileFill`）；深色随 token |
| `AppAlert` | 系统 alert 封装 | 系统样式 | 标题/正文/确认/取消；破坏性动作 `danger` |
| `AppPicker`（同上） | — | — | — |

---

## 3. `OnwayUIKit/Components/` 业务组件（10 个源文件）

> 仍存在于当前源码；用于当前页面的复用层。页面里优先 `CardContainer` + 这些组件；不要手拼新卡片。

| 组件 | 用途 | 关键规格 |
|---|---|---|
| `CardContainer` | 所有卡片/浮卡的统一容器 | 圆角 `AppRadius.card` **24**；底 `AppColor.surface`；**默认描边 = `RoundedRectangle(cornerRadius: 24).strokeBorder(AppColor.glassHairline, lineWidth: 0.5)`（0.5pt 发丝，源码 65–74 行；原 1pt 已按规格收细），默认不用 `border`**；`showsOutline == true` 时**额外**叠 1pt `AppColor.outline`（`.stroke(AppColor.outline, lineWidth: 1)`，源码 `CardContainer.swift:78`）；padding 16（紧凑 12）；深色不加阴影；禁止写死 `frame(height:)` |
| `SectionHeader` | 分组标题 | 文字 `AppFont.headline`（或 semibold 对应），`textPrimary`/`textSecondary`，下间距 6–8 |
| `StatusChip` | 订单状态小徽章 | 胶囊/`sm 8` 圆角；`caption`；中性 `tileFill` + `textSecondary`；语义色走 `success/progress/info/danger` 及 `*Bg`（不靠颜色单独表达，配文字） |
| `ServiceTypeBadge` | 服务类型徽章（拼单/独享等） | 小号胶囊；`caption`；`tileFill`/`primaryContainerSoft` 底 |
| `AppValueRow` | 只读 label/value 行 | 左 label `body` `textPrimary`/`textSecondary`，右 value 右对齐 `body`/`headline`；`monoDigits` 用于金额/时间 |
| `AddressInputRow` | 取件/送达地址输入行 | 输入槽圆角 `AppRadius.input` 14 / 高 46–48；tile 底 `addressTileFill`；地图钮 `surface` 44×44 |
| `AppSearchField` | 搜索输入（搜索面板内） | 圆角 `AppRadius.md` 10 / 胶囊；高约 44；放大镜 `textDisabled` |
| `EmptyStateView` | 空态（图标/标题/说明/可选动作） | 图标托 `primaryContainerSoft`/`soft` + `primary`；标题 `titleLarge`/`headline`；说明 `subheadline` `textSecondary` |
| `CandidateCard` / `OrderCard` / `VehicleSpecCard` | 既有候选/订单/车辆规格卡片 | 统一走 `CardContainer`（24 圆角 + 默认 0.5pt `glassHairline` 描边，`showsOutline` 可加 1pt outline），内部字号走 `AppFont`，文案走中文 L10n |

---

## 4. `OnwayUI/Carry/` 页面级组件（**`bb4cbec` 时点为 Carrier 三步版**；T849 实施后的 4 步/联系信息/步行无车牌以新源码为准）

| 组件 | 用途 | 要点 |
|---|---|---|
| `CarryOrderHomeContent` | 承运主页内容 | 顶部「寄件/承运」胶囊分段（`AppSegmentedControl`）；起/终地址 tile（`addressTileFill`、P/D 圆徽章、白圆角地图钮 44、互换圆钮）+「发车方式」分段 + 内容流里的主按钮「下一步」（`AppButton.primary`，胶囊，高 50 默认）；底部三 Tab |
| `CarryOrderStep1View` | Step 1 of 3「运力」 | 返回圆钮 + 大标题 `display` + `第 1 步，共 3 步` + `AppStepBar(total 3)`；圆 chip（`AppChoiceGrid`）/胶囊 chip（`AppParcelOptions`）/容量/件数 stepper/虚线备注；底部主按钮 |
| `CarryOrderStep2View` | Step 2 of 3「时间」 | 分段「出发预约时间 / 出发时间段」；`.exact` 仅渲染日期时间；`继续` |
| `CarryOrderStep3View` | Step 3 of 3「核对」 | Route thread 三节点（车型·时间·核对，前两 done + 当前 halo）；地址卡；路线详情；推荐收益 + −/+；`发布路线`（`AppButton.primary`） |
| `CarryMatchingCard` | 发布后回首页的**悬浮匹配卡**（Tab bar 上方） | `surface` 底 + 1pt `border` + 阴影（`textPrimary.opacity`）；圆角 `AppRadius.card` 24；标题 `AppFont.body.weight(.semibold)` **「正在匹配订单」**；副文案 `subheadline` `textSecondary`（路线摘要两行）；右 chevron `body.weight(.medium)` `textDisabled`；图标托 `primaryContainerSoft` + `primary` 循环箭头；bottom 96 左右 20 |
| `CarryOrderDraft` / `CarryLegacyTypes` | 草稿/类型（非视觉） | 仅数据模型，无 UI 规范 |

> Sender 同构：`OnwayUI/Send/` 的 `SendParcelView`（Step 1 包裹）/`SendTimeView`（Step 2 时间）/`SendReviewView`（Step 3 核对，Route thread）与上面 chrome 一致；`OnwayUI/Home/HomeContent.swift` 为寄件主页（P/D 地址 + 寄送方式 + 下一步）。

---

## 5. 关键态口径（所有组件统一）

| 态 | 规则 |
|---|---|
| 默认 | 浅/深由 `AppColor` 动态 token 自动反相；卡片 `surface` + **`CardContainer` 默认 0.5pt `glassHairline` 描边**（`showsOutline` 时才叠 1pt `outline`；**不写 `surface` + `border` 1pt**）；阴影只在浅色 |
| disabled | 字/图标 `textDisabled`；非文字按钮禁用底 **`AppColor.tileFill`**（文字按钮底 clear）；占位 `textDisabled`；数量整组由调用处 `.disabled(...)` 自动灰化 |
| error | 行内错误放字段下，文字 `danger`（`caption`）；边框/聚焦柔光环 `danger` 变体；不弹窗打断（提交失败除外，行内提示） |
| loading | `ProgressView` tint `primary` 或按钮内同前景色；`LoadingIndicator` 占位；主按钮 loading 隐藏标题、保持原高 |
| pressed | 按钮/行系统高亮或轻微缩放 0.98；不新增颜色 |
| dark | 纯 token 切换；不硬编码颜色、不加浅色阴影；`background #000`、`surface #1C1C1E` |
| 大字号 AX3 | 由内容撑开，不写死高度；圆角/内边距不变 |

---

## 6. 已知源码例外（以源码为准，记录待收敛）

1. **`AppButton` 默认高 50**（源码 `height: CGFloat = 50`，调用方可传 56/46）；设计沟通里曾写「胶囊主按钮 52」——**当前代码是 50**，本文件按源码记录。
2. **`AppTextField` 当前写死 `RoundedRectangle(cornerRadius: 12)` + `minHeight 48`**，而 `AppRadius.input = 14` 是语义别名（部分其它输入用 14）。两者不一致，待后续设计/开发卡统一；本文件按源码记录 12/48。
3. **`CardContainer` 圆角 24**（T795 `AppRadius.card`）而非旧稿 20；Sheet 36（`AppRadius.sheet`）；这两个是 T795 后现行值。
4. `AppStepper` 定义在 `Primitives/AppParcelOptions.swift`（非独立原语文件）；**本体是裸 HStack，外部胶囊只在 `quantitySection`（surface + outline 1pt 描边，圆钮 segmentTrack 底，数字 bold）**。
5. **T853 勘误（按 T852 复审 + 逐条源码核对）**：`AppPartyPairRow` 是复核区双方同行（头像 32），不是地址行；`AppSegmentedControl` 选中 `surface + hairline 0.5pt`、无阴影、无 disabled 分支、刻意无动画；`AppButton` 禁用底 `tileFill`（非 hairline）；`AppStepBar` 未达段 `tileFill`；`CardContainer` 默认 0.5pt `glassHairline`（`showsOutline` 才叠 1pt `outline`）；`AppChoiceGrid` 无固定 76 常量、无 disabled；`AppScreen` 标题走系统 `.navigationTitle`。**本文件凡与源码不一致处，一律以源码为准。**

---

## 7. 相关

- 清理记录、旧稿为何删除、保留的风格参考目录：[`CLEANUP.md`](CLEANUP.md)
- 现行真机对照与视觉规范：`docs/design/glass-shots-v2/`（仅风格参考，旧版英文界面，非现行）；现行 UI 以源码与真机截图为准
