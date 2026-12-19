# Onway 设计系统 COMPONENTS

> 基准：`origin/onway-ios` @ `cebf708`（2026-12-20）。`OnwayUIKit` 现为 **Tokens 8 / Primitives 33 / Components 11** 个源文件；`OnwayUI` 30 个文件引用玻璃体系。
>
> **真值顺序**：`mobile_app/Sources/OnwayUIKit/Tokens/*.swift` 与 `OnwayUIKit/{Primitives,Components}/*.swift` ＞ 本文件。源码与本文不一致时改本文，不改源码来「对文档」。旧版规格、评审截图已删（查 git 历史）。

## 1. Token

### 1.1 颜色 `AppColor`（浅 / 深）

| token | 浅色 | 深色 | 用途 |
|---|---|---|---|
| `primary` | `#0F766E` | `#5EEAD4` | 品牌青：链接、选中、强调图标 |
| `onPrimary` | `#FFFFFF` | `#04211D` | 品牌色上的字 |
| `primaryActionFill` | `#0F172A` | `#F8FAFC` | 主按钮底（深浅反相） |
| `primaryActionLabel` | `#FFFFFF` | `#0F172A` | 主按钮字 |
| `background` / `canvas` | `#F2F2F7` | `#000000` | 页面底 / 画布 |
| `surface` | `#FFFFFF` | `#1C1C1E` | 卡片、面板、TabBar |
| `border` | `#E2E8F0` | `#1F2937` | 通用描边 token（不是卡片默认描边） |
| `textPrimary` | `#0F172A` | `#F8FAFC` | 主文字 |
| `textSecondary` | `#4B5563` | `#9CA3AF` | 次文字、说明句 |
| `textDisabled` | `#AEAEB2` | `#636366` | 禁用、占位、chevron |
| `textTertiary` | `#8E8E93` | `#8E8E93` | 三级文字 |
| `danger` | `#B91C1C` | `#F87171` | 错误、删除 |
| `success / progress / info` | `#15803D / #B45309 / #1D4ED8` | `#4ADE80 / #FBBF24 / #60A5FA` | 成功 / 进行中 / 信息（各有 `*Bg` 淡底） |

其余语义色（`tileFill`、`segmentTrack`、`primaryContainer`、`primaryContainerSoft`、`outline`、`hairline`、`glassHairline`、`addressTileFill`、`*Bg`）读 `Tokens/AppColor.swift`。**页面里不得写十六进制。**

### 1.2 圆角 `AppRadius`（`.continuous`）

`sm 8`（小徽章/标签/图标托）· `md 10`（图标托/chip/ChoiceGrid）· `lg 14`（中位阶）· `input 14` · `button 14`（别名，AppButton 已是 Capsule）· **`card 24`**（卡片/浮层/Banner/分组浮卡）· **`sheet 36`**（Sheet 圆角）· `capsule 9999`（胶囊按钮、分段、Toast、chip）。

### 1.3 间距 / 字阶 / 描边

- `AppSpacing`：`xs 4 / sm 8 / md 12 / lg 16 / xl 24 / xxl 32`；`pageHorizontal 20`、`cardPadding 16`。
- `AppFont`（全部 SwiftUI 语义样式，禁止 `Font.system(size:)`）：`display(.largeTitle) / titleLarge(.title2) / title(.title3) / headline(.headline) / body(.body) / callout(.callout) / subheadline(.subheadline) / caption(.caption) / captionSmall(.caption2) / monoDigits(.body.monospacedDigit())`。
- 描边：`AppStroke.hairline = 1pt`；**卡片默认描边是 `CardContainer` 的 0.5pt `AppColor.glassHairline`**（`showsOutline` 才叠 1pt `outline`）；分段选中描边 `AppColor.hairline` 0.5pt。


### 1.4 玻璃体系（`AppGlass`，T858 起）—— 现行页面的主力视觉

`Tokens/AppGlass.swift` 定义玻璃 token；`Primitives/AppGlass*.swift` 4 个文件 + `Components/AppGlassTabBar.swift` 组成视觉层。很多原语/业务组件接受 `glass: Bool = false`，`glass: true` 即切玻璃档（不传时仍是旧的实色档）。当前带 `glass:` 参数的组件：`AppBackdrop/AppButton/AppChoiceGrid/AppContactSheet/AppDatePicker/AppFormRow/AppIconButton/AppInsetGrouped/AppKeyValueRow/AppList/AppListRow/AppNoteSheet/AppParcelOptions/AppPartyPairRow/AppPicker/AppSegmentedControl/AppSheet/AppStepBar/AppTextField/AppToggle` 与 `AddressInputRow/AppValueRow/CandidateCard/SectionHeader/ServiceTypeBadge/StatusChip`。

| 组 | 内容 |
|---|---|
| `AppGlassColor` | `canvas` 浅 `#EEF4F4` / 深 `#07110F`；`ink / ink2 / ink3`；品牌 `teal`（`#0F766E`/`#5EEAD4`）、`teal2`（`#14B8A6`/`#2DD4BF`）；`soft / soft2 / btnBg / btnInk / disabled / disabledInk / danger / ok / prog / blue`；`glassBorder / innerHighlight / strip / field` |
| `AppGlassLevel`（5 档） | `.glass`（L1 通用玻璃卡/地址 tile/列表组）· `.glassStrong`（L2 浮卡/表单槽/选中片）· `.floating`（L3 TabBar/底部 Sheet）· `.soft`（L4 chip/圆 chip/搜索条）· `.solid`（L5 实底槽：禁用/内嵌小槽）→ `fill` 为线性渐变 |
| `AppGlassRadius` | `card 28`（玻璃卡/地址 tile/列表组/浮卡）· `sheet 36` · `field 16`（输入/日期槽）· `iconButton 14` · `iconTile 12` |
| `AppGlassType` | 7 档固定字号：`t40 / t34 / t22 / t17 / t15 / t13 / t11`（各自行高 46/41/28/22/21/18/14；粗字重 40·34·22、17 semibold、其余 regular；Token 层集中定义） |
| `.glassSurface(_ level: AppGlassLevel = .glass, radius: CGFloat = AppGlassRadius.card, showsOutline: Bool = true)` | `View` 扩展（`Primitives/AppGlassSurface.swift`）：给任意视图加玻璃底 + 描边 |
| `AppGlassCanvas` | 玻璃页面画布（`canvas` 底 + 浅/深两套光斑） |
| `AppGlassPageHeader` / `AppGlassPageStep` | 在 `Primitives/AppScreen.swift`：玻璃页头（大标题、返回、`Step x of N`）与步号模型 |
| `AppGlassBackButton` | 玻璃返回钮 |
| `AppGlassControls`（`AppGlassControlMetrics`） | 玻璃控件统一尺寸：controlHeight 48 · focusRingWidth 3 · errorBorderWidth 1.5 · stepperButton 42 · fieldHorizontalPadding 14 · switch 51×31… |
| `AppGlassTabBar`（Components） | 玻璃 TabBar（`AppGlassTab<ID>`） |
| `AppSegmentedControl(glass: true)` | 走 `glassBody`：`.glassSurface(.glass, radius: AppRadius.capsule)` + 选中片 `glassStrong` + 描边/阴影（见 §2 该行） |

## 2. `OnwayUIKit/Primitives/` 原语（33 个源文件）

| 组件 | 用途 | 要点 |
|---|---|---|
| `AppScreen` | 页面根骨架：滚动槽 + 导航标题 + footer | 左右 20；大标题 `.navigationTitle` + 系统栏；子页可显式 `.inline` |
| `AppBackdrop` | 页面画布底 | 纯色 `AppColor.canvas`（无光斑/玻璃） |
| `AppInsetGrouped` | 分组列表容器 | 组卡圆角 24，卡面 `surface` |
| `AppSheet` | 底部 Sheet | 圆角 36；header `titleLarge` / `callout`；内容左右 20；可拖动关闭 |
| `AppList` / `AppListRow` | 设置/菜单列表 | 行 `minHeight 56`；title `body`；右值 `subheadline+textSecondary`；分隔线 1pt |
| `AppTextField` | 单行输入 | `minHeight 48`，padding h14 v11，当前硬编码圆角 12（见 §5 例外） |
| `AppFormRow` | 表单行 | 标准 `minHeight 56`，紧凑只读 44；label `caption`；分隔 0.5pt |
| `AppPicker` / `AppDatePicker` | 选项 / 日期选择 | 圆角 `input 14`；选中 `primary`；禁用 `textDisabled` |
| `AppToggle` | 开关行 | 标签 `body`；on = `primary` 轨 + 白钮 |
| `AppSegmentedControl` | 胶囊分段（寄件/承运等） | 默认档：Capsule 轨、padding 3、选中项 = `surface` 胶囊（无阴影无动画）。**`glass: Bool = false` 分支**：true 时走 `glassBody`（`.glassSurface(.glass, radius: capsule)` + 选中片 `glassStrong` 填充 + `glassBorder` 描边 + 阴影） |
| `AppButton` | 主/次/文字/淡底/危险按钮 | 高默认 **50**（可传 56/46）；**Capsule 全胶囊**；文字 `AppFont.headline`；左右 padding ≥16 |
| `AppPlainButton` / `AppIconButton` | 轻量点按 / 图标钮 | 最小触控 44×44；图标钮 `surface` + 轻阴影 |
| `AppPriceDock` | 底部价格停靠栏 | 标题 `caption`，价格 `titleLarge`；底 `surface` |
| `AppChoiceGrid` | 选项网格 | 选项圆角 10；弹性等分列 |
| `AppParcelOptions` | 包裹选项面板（类型/尺寸/重量 chip + 备注 + 数量） | 胶囊 chip；输入槽 `input`；含 `AppStepper` 本体 |
| `AppSearchPanel` | 地址/地点搜索面板（含 `AppSearchField`） | 圆角 10/胶囊约 44 高；结果行 `minHeight 56`；空/加载态 |
| `AppPartyPairRow` | 复核页「寄件人/承运方」双人同行 | 头像 32；单人态隐藏承运方块 |
| `AppContactSheet` / `AppNoteSheet` | 联系人选择 / 备注输入 Sheet | 继承 `AppSheet`；后者的多行输入 `input 14`；字数错误 `danger` |
| `AppBanner` / `AppToast` | 页内提示条 / 轻提示 | Banner 圆角 24 padding 16；Toast 胶囊、`subheadline`、自动消失 |
| `AppStepBar` | 分步进度条 | 等分 `total` 段，每段 Capsule 高 4 |
| `LoadingIndicator` / `AppAlert` | 加载指示 / 系统 alert | tint `primary`；破坏性动作用 `danger` |

## 3. `OnwayUIKit/Components/` 业务组件（11 个源文件，含 `AppGlassTabBar`）

`CardContainer`（所有卡片统一容器：圆角 24、`surface`、默认 0.5pt `glassHairline` 描边）· `SectionHeader`（分组标题 headline）· `StatusChip`（状态徽章：中性底 + 文字 + 图标，不靠颜色单独表意）· `ServiceTypeBadge` · `AppValueRow` · `AddressInputRow`（tile 底，地图钮 44×44）· `AppSearchField` · `EmptyStateView`（图标+标题+说明+可选动作）· `CandidateCard` / `OrderCard` / `VehicleSpecCard` · `AppGlassTabBar`（玻璃 TabBar，见 §1.4）。

## 4. 页面级组件（`OnwayUI/`）

- **寄件三步**：`SendParcelView`（`AppGlassPageStep(current: 1, total: 3)` 包裹）→ `SendTimeView`（2 of 3 时间）→ `SendReviewView`（3 of 3 核对）。走 `SendGlassScreen`。
- **承运四步**（T864，「Carrier 4 步下单」）：`CarryOrderStep1View`（Step 1 of 4 · Capacity 运力）→ `CarryOrderStep2View`（Step 2 of 4 · Time）→ `CarryOrderContactView`（`AppGlassPageStep(current: 3, total: 4)` · Contact details 联系信息）→ `CarryOrderStep3View`（Step 4 of 4 · Review 核对，发布路线）。前三步走 `SendGlassScreen`，其页头（`AppGlassPageHeader`）渲染 `AppStepBar(glass: true)` 四段；第 4 步 Review `showsHeader: false`，用 `CarryOrderReviewInlineHeader`（无步条）。其他：`CarryOrderHomeContent`（承运主页：寄件/承运胶囊分段、起终地址 tile、互换圆钮）· `CarryOrderDraft`（草稿）· `CarryMatchingCard`（发布后回首页的悬浮匹配卡）· `CarryOrderCopy`（文案枚举，含 step1–4 / contact）。
- 页面共性：`AppStepBar(total:)` + 大标题 + 返回键；地址行来自 `AddressInputRow`。

## 5. 关键态（所有组件统一）

| 态 | 规则 |
|---|---|
| 默认 | 浅/深由动态 token 反相；卡片 `surface` + 0.5pt `glassHairline` |
| disabled | 字/图标 `textDisabled`；非文字按钮底 `tileFill`；整组 `.disabled(...)` |
| error | 行内错误在字段下，`danger` + `caption`；不弹窗打断 |
| loading | `ProgressView` tint `primary` 或按钮内加载；主按钮加载中保持原高 |
| pressed | 系统高亮或轻微缩放 0.98 |
| dark | 纯 token 切换（`background #000`、`surface #1C1C1E`）；不硬编码、不加浅色阴影 |
| AX3 大字号 | 由内容撑开，不写死高度 |

## 6. 已知源码例外（以源码为准，待收敛）

1. `AppButton` 默认高 **50**（曾写 52，当前代码是 50）。
2. `AppTextField` 写死圆角 **12** + `minHeight 48`，`AppRadius.input=14` 只是语义别名（部分其它输入用 14）。
3. `CardContainer` 圆角 **24**、Sheet **36**（T795 后现行值，旧稿 20 作废）。
4. `AppStepper` 定义在 `Primitives/AppParcelOptions.swift`；本体裸 HStack，外部胶囊只在 `quantitySection`。
5. `AppPartyPairRow` 是复核区双方同行（不是地址行）。`AppSegmentedControl` 默认档无阴影/无动画；`glass: true` 档才有描边与阴影（见 §2 该行）。
6. **玻璃档是单独的参数分支**（`glass: Bool = false`），不是把旧值改掉：两套并存，传 `glass: true` 的页面走 `AppGlass*` token；旧 token（§1.1–1.3）与玻璃 token（§1.4）并存，各自按其自己的取值。
