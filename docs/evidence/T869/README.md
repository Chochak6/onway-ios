# T869 · 玻璃重设计 ②b 控件·容器与导航

分支 `feat/T869`，基于主干 `6b2735e`（T857 基座 + T840 键盘避让均在）。
**additive**：所有旧 API 默认值不变 → 旧页面 / 旧快照 0 改动；玻璃外观一律走 T857 的
`AppGlassColor / AppGlassRadius / AppGlassType / AppGlassLevel / glassSurface / AppGlassCanvas`，
图标走 `AppGlyphView`。不引第三方库，不写 CSS/WebView。

## 1. 新增能力一览

| 组件 | 新参数（additive，默认=旧） | 玻璃档做了什么 |
|---|---|---|
| `CardContainer` | `glass: AppGlassLevel? = nil` | `.glass` → `glassSurface(.glass)` 圆角 28（`AppGlassRadius.card`）+ 1pt 白玻璃描边 + 内高光 + 浅青轻投影；`.glassStrong` → 浮层强调卡（推荐收益面板） |
| `AppBackdrop` | `init(glass: Bool = false)` / `.appBackdrop(glass:)` | `true` → `AppGlassCanvas()`（薄荷/淡蓝柔光底），默认仍 `AppColor.canvas` 纯色 |
| `AppStepBar` | `glass: Bool = false` | 每段高 4 / 间隙 6；已达 `teal` + `teal2` 青调柔光，未达 `strip` |
| `AppListRow` | `glass: Bool = false`；**新 `glyph: AppGlyph` 构造** | 40×40 `soft` 图标托（radius `iconTile` 12）+ `AppGlyphView` 青色图标；`t17/ink` 标题、`t13/ink2` 副标、`t15/ink2` 值、`AppGlyphView(.chevronRight)` |
| `AppInsetGroupedSection` / `…Row` | `glass: Bool = false` | 分组 `glassSurface(.glass)` 圆角 28；行分隔线 `strip` |
| `AppKeyValueRow` | `glass: Bool = false`；`valueTint` 改 `Color? = nil` | 标签 `t15/ink2`、值 `t17/ink`、副行 `t13/ink2`、chips `soft` 胶囊 + ink；**旧档默认色仍 AppColor.textPrimary** |
| `AppFormRow` / `AppFormDivider` | `glass: Bool = false` | 标签 `t13/ink2`、值 `t15/ink`、错误 `t13/danger`；分割线 `strip` |
| `AppPartyPairRow` | `glass: Bool = false` | 头像 `soft` 圆托 + `teal` 图标；姓名 `t15/medium/ink`（`minimumScaleFactor 0.85` 窄屏不硬截）、星级/车型 `t13/ink2` |
| `SectionHeader` | `glass: Bool = false` | 标题 `t22/ink`；右侧 `t15`：有动作 `teal` / 纯文字 `ink2` |
| `AppValueRow` | `glass: Bool = false` | `t13/ink2` 标签 + `t15/ink`（未选 `ink3`）+ `AppGlyphView(.chevronRight)`；**玻璃档点击改原生 `Button` + `.buttonStyle(.plain)`**，并补默认无障碍动作 |
| `AddressInputRow` | `glass: Bool = false` | standalone → `glassSurface(.glass)` 圆角 28（地址 tile）；标题 `t17/ink`、副标 `t15/ink2`；P = `soft` 柔底青字 / D = `teal` 实底 `btnInk` 字（设计页 05/25）；chevron 走 `AppGlyphView`；玻璃档补默认无障碍动作 |
| `AppSheet`（`AppSheetConfig` / `AppSheetBody`） | `glass: Bool = false` | 抽屉底铺 `AppGlassCanvas`、圆角 `AppGlassRadius.sheet` 36、标题 `t22/ink`、关闭 `ink2`；默认仍旧 surface/旧字阶 |
| `AppNoteSheet` / `AppContactSheet` | `glass: Bool = false` | 副标题 `t15/ink2`、超限提示 `t13/danger`；结构/控件/校验/文案注入全部不变（单 body，不复制逻辑） |
| `AppList` | `glass: Bool = false` | 底 `AppGlassCanvas`；错误态 token 走 `AppGlass*`（`List` 离屏不可拍，与既有口径一致） |
| **新建** `AppGlassTabBar` | `AppGlassTab<ID>/items/selection/onSelect` | 悬浮胶囊：左右 20 / 底 18 / 高 68；L3 `floating` 胶囊玻璃；图标 22、文字 `t11`；选中 `soft2` 胶囊 + `teal`；**原生 `Button` + `.buttonStyle(.plain)`**；`AppGlyphView`；读屏 `.isSelected` |
| **新建** `AppGlassBackButton` | `accessibilityLabel / glyph / action` | 44×44 毛玻璃圆钮（`glassStrong` + 半径 22）；`AppGlyphView(.back)`；**原生 `Button`**；`topInset = 54` 常量 |
| **新建** `AppGlassPageHeader`（在 `AppScreen.swift`） | `title/subtitle/step/backLabel/onBack` | 玻璃页头：返回圆钮 + `t34`（步骤页）/`t40`（普通页）大标题 + `t15/ink2` 副标 + `AppStepBar(glass: true)`；配 `AppGlassPageStep(current:total:)` |

> `AppScreen` 全局底 / 既有系统导航栏行为**未动**（T840 键盘避让 `footerKeyboardOffset` 等一字未改）。

## 2. 典型用法

```swift
// 新玻璃页面
ZStack {
    AppGlassCanvas()
    ScrollView {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            AppGlassPageHeader(
                title: "时间",
                subtitle: "第 2 步，共 4 步",
                step: AppGlassPageStep(current: 2, total: 4),
                backLabel: "返回",
                onBack: { dismiss() }
            )
            CardContainer(glass: .glass) { /* … */ }
            AppInsetGroupedSection(glass: true) {
                AppInsetGroupedRow(isFirst: true, glass: true) {
                    AppListRow(glyph: .saved, title: "已保存路线", showsChevron: true)
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
    }
    .safeAreaInset(edge: .bottom) {
        AppGlassTabBar(items: tabs, selection: $tab)
    }
}
```

旧调用方（`CardContainer { … }`、`AppStepBar(current: 2)`、`AppListRow(symbol: …)`…）**一个字都不用改**。

## 3. 快照（全部在 `mobile_app/Tests/OnwayUIKitTests/__Snapshots__/`）

新增测试文件 `Tests/OnwayUIKitTests/T869GlassContainerNavSnapshotTests.swift`：**21 个测试 → 36 PNG + 36 env.json**。
`__Snapshots__` 文件数 497 → **569**，其中**旧基线 0 修改 / 0 删除**（`git status` 中无既有快照的 `M`/`D`）。

| 组件 | 新基线 |
|---|---|
| CardContainer | `CardContainer_glass` / `_glass_dark` / `CardContainer_glassStrong` / `_glassStrong_dark` |
| AppStepBar | `AppStepBar_glass` / `_dark`（1/2/3/4 步各一条） |
| AppListRow | `AppListRow_glass` / `_dark` |
| AppInsetGroupedSection | `AppInsetGroupedSection_glass` / `_dark` |
| AppKeyValueRow | `AppKeyValueRow_glass` / `_dark` |
| AppFormRow | `AppFormRow_glass` / `_dark` |
| AppPartyPairRow | `AppPartyPairRow_glass` / `_dark` |
| SectionHeader | `SectionHeader_glass` / `_dark` |
| AppValueRow | `AppValueRow_glass` / `_dark` |
| AddressInputRow | `AddressInputRow_glass` / `_dark` |
| AppBackdrop | `AppBackdrop_glass` / `_glass_dark`（`allowsBackdropOnly`，仅背景） |
| AppSheetBody | `AppSheetBody_glass` / `_dark` |
| AppNoteSheet | `AppNoteSheet_glass` / `_dark` |
| AppContactSheet | `AppContactSheet_glass` / `_dark` |
| **AppGlassTabBar** | `AppGlassTabBar_default`（home 选中）/ `AppGlassTabBar_default_dark`（orders 选中） |
| **AppGlassBackButton** | `AppGlassBackButton_default` / `_dark` |
| **AppGlassPageHeader** | `AppGlassPageHeader_default` / `_dark` |

**黄条扫描**：36 张新 PNG 逐张统计 `#FFCC00` 邻域 → **全 36 张 0.00%**（全部真渲染）。
`docs/evidence/T869/` 里复制了其中 26 张（新组件浅/深 + 主要玻璃变体）供直接查看。

**旧基线为何 0 漂移**：每个组件的 `body` 在 `glass == false`（默认）时走原样分支；
修改的只有「玻璃档才生效」的条件分支。唯一触碰旧逻辑的地方是 `AppKeyValueRow.valueTint` 由
`Color = AppColor.textPrimary` 改为 `Color? = nil`（`resolvedValueTint` 在旧档仍解析为
`AppColor.textPrimary`，视觉不变）；对应的源码结构测试 `T770ReviewItemSubvalueTests` 已同步为
「默认 nil + 旧档仍解析 textPrimary」两条断言（不是放宽，仍钉死旧档色值）。
其余 3 个失败过的源码结构测试（`AppFormDivider` hairline 字面量、`AppContactSheet` roundedBorder 计数、
`AppKeyValueRow` chip segmentTrack 字面量）都通过**改实现结构保留旧字面量**修好，测试**原文未改**。

## 4. 验证（本地实跑，基于合并后主干 `6b2735e`）

```
cd mobile_app
swift build                                   → Build complete!
swift test --scratch-path /tmp/t869-sp        → exit 0
  OnwayUITests 465 · OnwayUIKitTests 281（含新 21 条）· Integration 9 · Domain 118 · Data 77  → 0 failures
bash scripts/gate.sh                          → exit 0 ✓ 全部门禁通过
```
- 绕过写法：新文件/新增行无 `as!`/`try!`/`fatalError`/`unsafeBitCast` 等。
- `AppGlassTabBar` / `AppGlassBackButton` / `AppGlassPageHeader` 是新的 `public struct …: View`，G-16 各有 default + dark ≥2 张基线。
- 预览示例文案用英文占位（`AppGlassTabBar` 的 `#Preview`），用户可见文案由调用方本地化传入，源码无中文硬编码（gate 中文字面量检查通过）。

## 5. 取舍 / 留给后续页面卡

- `AppNoteSheet` / `AppContactSheet` 玻璃档只换字体/颜色；内部 `AppTextField`、`AppButton` 仍是现有控件
  （它们属 T858 / T800 范围）。表单控件的玻璃外观由 T858 落地后自动受益。
- `AppList` 建在系统 `List` 上、`ImageRenderer` 离屏不可拍：本档仅换画布底与错误态 token，外观与既有口径一样靠真机页面截图验收（未给假基线）。
- `AppGlassPageHeader` 提供页头（返回圆钮/标题/副标/步骤条），未强绑 `AppScreen` 的 `NavigationStack`；
  玻璃页面可按需直接组合（参见 §2）。旧 `AppScreen` 系统导航栏（`.toolbarBackground(AppColor.canvas …)`）原样保留。
- 设计稿里 TabBar 的「订单」图标是 `list.bullet`，当前 `AppGlyph.orders` 回退 `list.bullet.rectangle`（T857 现状，按要求先保持现有图标；走 `AppGlyphView`，后续换 iconset 即统一生效）。
- `AppValueRow` / `AddressInputRow` 旧档仍走 `onTapGesture`（历史行为零漂移）；**玻璃档已改原生 `Button`/无障碍默认动作**，待页面切换玻璃档后旧路径可另行清理。
