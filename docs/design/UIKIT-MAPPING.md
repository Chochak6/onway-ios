# OnwayUIKit 组件对照表

> 2026-12-08。定稿。用户已在完整 UI 预览上确认这套视觉。
> 本文是「预览稿 ↔ 生产组件」的映射表，实现新页面时照这张表取组件，不要自己拼。

---

## 1. 为什么要有这张表

预览工程（`mobile_app/DesignPreview/`）里有一套 `DK*` 组件，那是**画图用的**，
不是产品代码。生产组件在 `mobile_app/Sources/OnwayUIKit/`。

两边如果没有对照表，下一个人会做两件错事之一：

- 照着预览图在页面里手搓 `HStack + .background + RoundedRectangle` —— 视觉会逐页漂移
- 把 `DK*` 整个复制进 UIKit —— 会出现两套卡片、两套胶囊，谁也不知道该用哪个

**规则：页面只能从 OnwayUIKit 取组件。预览工程不参与构建，也不被依赖。**

---

## 2. 颜色：5 个色相，只有 1 个品牌色

| Token | 用途 | 浅色 | 深色 |
|---|---|---|---|
| `textPrimary` / `textSecondary` / `textDisabled` | 全部文字 | — | — |
| `canvas` | 页面底 | `#F2F7F6` | `#0A1210` |
| `surface` | 卡片不透底（玻璃下的兜底） | `#FFFFFF` | `#111827` |
| `primary` | **唯一品牌色**，只给可点文字与选中态 | `#0F766E` | `#5EEAD4` |
| `success` | 只给「已送达」「校验通过」 | `#15803D` | `#4ADE80` |
| `danger` | 只给「取消」「错误」「破坏性操作」 | `#B91C1C` | `#F87171` |
| `tileFill` | 图标托 / 胶囊底 / 选中格底 | 4.5% 黑 | 8% 白 |
| `outline` / `border` | 描边、分割线 | — | — |

**已删除**：`statusPending` / `statusActive` / `statusSuccess` / `statusDanger`。
它们让颜色承担了「区分状态」的职责，这是「AI 味」的来源。状态改由图标形状区分。

**主按钮不用品牌色**：`AppButton.Style.primary` 用的是 `textPrimary` 填充。
品牌色一旦铺满按钮，屏幕上到处都是青，界面开始像模板。

---

## 3. 图标：`AppIcon`

**所有符号名只能从 `AppIcon` 取，页面里不许写裸字符串。**

```swift
Image(systemName: AppIcon.symbol(for: order.status))
Image(systemName: AppIcon.Field.pickup)
```

原因：`Image(systemName: "documents")` 编译通过、运行不崩、没有日志，只渲染成空白。
本项目已踩过两次（`documents` / `suv` / `van` / `lorry` 都不存在）。

`AppIcon.allSymbolNames` 供测试逐个核对系统符号库——这是唯一能自动发现这类错误的机制。

**六状态，六个不同轮廓：**

| 状态 | 符号 | 轮廓 |
|---|---|---|
| PENDING | `clock` | 圆 + 指针 |
| ACCEPTED | `checkmark.circle` | 圆 + 空心勾 |
| PICKED_UP | `shippingbox` | 等轴测六边形 |
| IN_TRANSIT | `box.truck` | 横向长方形 + 两轮 |
| DELIVERED | `checkmark.seal.fill` | 实心八角星（全目录唯一 `.fill`，功能性例外） |
| CANCELLED | `xmark.octagon` | 八角 |

**线宽只有两档**：`AppIcon.weightSmall`（`.medium`，10–20pt）、
`AppIcon.weightLarge`（`.light`，30pt 以上）。不留中间态，留了就会漂移。

---

## 4. 组件对照

| 预览稿 | 生产组件 | 状态 |
|---|---|---|
| `DKBackdrop` | `AppBackdrop` / `.appBackdrop()` | 新增 |
| `DKPage` | `AppScreen` | 新增 |
| `DKCard` | `CardContainer` | 改为玻璃（三张业务卡经它自动继承，无需逐个改） |
| `DKRow` | `AppListRow` | 新增 |
| `DKKeyValue` | `AppKeyValueRow` | 新增 |
| `DKStatusPill` | `StatusChip` | 改为图标版 |
| `DKServiceTag` | `ServiceTypeBadge` | 加图标 |
| `DKStepBar` | `AppStepBar` | 新增 |
| `DKPrimaryButton` | `AppButton(.primary)` | 填充改文字色 |
| `DKSectionHeader` | `SectionHeader` | 沿用 |
| `DKStateView` | `EmptyStateView` | 沿用（错误/离线态待补） |
| `DKIcon` | `AppIcon` | 新增 |

**预览稿里不存在、但生产要用的**：`AppTextField` / `AppToggle` / `AppPicker` /
`AppDatePicker` / `AppAlert` / `AppSheet` / `AppToast` / `AppList` / `LoadingIndicator` /
`AddressInputRow` / `CandidateCard` / `OrderCard` / `VehicleSpecCard`。
预览稿是静态图，没有输入态与加载态。

---

## 5. 三条硬约束

### 5.1 每页必须铺 `AppBackdrop`

`glassEffect` 是**折射**，不是半透明。纯白底上放一块玻璃，渲染出来就是白色圆角矩形，
看起来和普通卡片一样。`AppScreen` 已经内置了这层，走 `AppScreen` 就不会漏。

### 5.2 玻璃只能作用在背景层

```swift
// 对：只让背景是玻璃
.background { RoundedRectangle(...).fill(.clear).glassEffect(...) }

// 错：直接对整块内容用，会把里面的黑色主按钮冲淡成灰色，看起来像禁用
.glassEffect(.regular, in: .rect(cornerRadius: 16))
```

### 5.3 只用系统语义字号

不写 `Font.system(size:)`。写死字号会断开 Dynamic Type，用户放大字号后界面不变——
这是无障碍硬伤，不是风格选择。`AppFont` 已经封好了 9 档。

---

## 6. 字号与间距

**字号**：`AppFont` 9 档（display / titleLarge / title / headline / body / callout /
subheadline / caption / captionSmall）。不新增第 10 档。

**间距**：`AppSpacing` 的 `xs(4) / sm(8) / md(12) / lg(16) / xl(24) / xxl(32)`，
页面左右边距统一 `pageHorizontal = 20`。

**图标托**：`AppTile.size(28)` / `AppTile.radius(8)`。单独成组，因为它是「尺寸」不是「间距」——
混进 AppSpacing，下一个人会拿 28 当 padding 用。

**圆角**：`AppRadius.input(8) / button(12) / card(12)`，统一 `.continuous`。

---

## 7. 待办

| 项 | 说明 |
|---|---|
| `EmptyStateView` 补「离线」态 | 现有 noData / noMatch / routeFailure 三态，预览稿还有离线态 |
| `EmptyStateView` 图标改用 `AppIcon` | 目前是本地字符串，违反「符号名只从 AppIcon 取」 |
| `DESIGN-SYSTEM.md` §1 / §6.1 重写 | 现行文本仍写 13 token 与六色胶囊，与定稿冲突 |
