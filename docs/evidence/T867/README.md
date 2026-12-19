# T867 · 玻璃重设计 ⑪ 我的（pages/17-profile · 18-saved-routes · 19-history）

分支 `feat/T867`，基于 `origin/onway-ios` `eee66cd`。**不改业务逻辑 / 字段 / 文案 / 交互**；只换玻璃视觉；
全部走 OnwayUIKit 既有玻璃原语（`AppGlassCanvas` / `CardContainer(glass:)` / `AppGlassPageHeader` /
`AppListRow(glyph:)` / `AppFormRow(glass:)` / `AppFormDivider(glass:)` / `AppToggle(glass:)` /
`AppButton(glass:)` / `AppPlainButton` / `EmptyStateView(style: .glass)` / `SectionHeader(glass:)` /
`AppGlassBackButton` / `AppGlyphView` / `AppGlassColor` / `AppGlassType`）。

## 1. 改了什么

| 文件 | 改动 |
|---|---|
| `Sources/OnwayUI/Profile/ProfileView.swift` | 外壳：`NavigationStack { AppScreen(title:) { ProfileContent } }` → `NavigationStack { ZStack{ AppGlassCanvas(); ScrollView { VStack{ AppGlassPageHeader(title: me.title)（Tab 根页无返回钮）; ProfileContent } .padding(.horizontal,20) } } .modifier(GlassNavBarHiddenModifier()) }`（T862 同一隐藏系统导航栏口径）。`ProfileContent`：身份卡 `CardContainer(glass:.glass)`，头像 `AppGlassColor.teal` 底 + `btnInk` 字（56pt），姓名 t22/ink、邮箱 t13/ink2；`AppFormDivider(glass:true)`；三格数据 value t22/ink 等宽 + label t13/ink2 + 竖线 `AppGlassColor.strip`；`SectionHeader(title, glass:true)` + `CardContainer(padding:.compact, glass:.glass)`；行 `AppListRow(glyph: .timeline/.money/.notify/.settings/.lock/.info, showsChevron:true)`（40×40 soft 图标托 + AppGlyphView + t17/ink；仍包 `NavigationLink`，命中区/跳转不变）；退出键 `AppButton(style:.secondary, glass:true)`；页脚 t13/ink2 + t11/ink3。文案键、`MeCopy.allKeys`、跳转目标、顺序全未动。 |
| `Sources/OnwayUI/Profile/AccountSubpages.swift` | 新增 internal `AccountGlassScreen<Content>`（AppGlassCanvas + ScrollView + AppGlassPageHeader(返回圆钮→dismiss) + `GlassNavBarHiddenModifier`；名以 `GlassScreen` 结尾 → G-16/T889 结构认作外壳）。六个子页（`OrderHistoryPage` / `PaymentMethodPage` / `NotificationsPage` / `HelpPage` / `PrivacyPage` / `AboutPage`）body 只委托 `AccountGlassScreen(title:, subtitle:, content: { … })`；视觉下沉为 `PaymentMethodContent` / `NotificationsContent` / `HelpContent` / `PrivacyContent` / `AboutContent`（internal 内容层，原 `AppScreen` 内容原样搬入并换玻璃：玻璃卡、`AppGlyphView(.money/.forward)`、`AppToggle(glass:true)`、`AppFormRow(glass:true)`、`AppFormDivider(glass:true)`、`SectionHeader(glass:true)`、`AppGlassColor/AppGlassType`）。**FAQ 的问题行由页面层裸 `Button` 换成 `AppPlainButton`**（UIKit 原语，G-14 违规消除）。文案键、`@AppStorage` 键、`expandedIndex` 行为、只读三行内容、`AccountProfileSummary` 全部未动。 |
| `Sources/OnwayUI/SavedRoutes/SavedRoutesView.swift` | `SavedRoutesView` 外壳：`AppScreen` → `ZStack{ AppGlassCanvas(); ScrollView{ VStack{ AppGlassPageHeader(title:, 返回圆钮→dismiss); SavedRoutesContent } } }.modifier(GlassNavBarHiddenModifier())`（仍不自带栈）。`SavedRoutesContent`：列表 `CardContainer(padding:.compact, glass:.glass)` + `AppListRow(glyph:.saved, title: routeName, subtitle: departureText)` + `AppFormDivider(glass:true)`；空态 `EmptyStateView(…, style: .glass)`（去掉旧 `.padding(.top, xxl)`，由玻璃空态卡自身排布）。格式化纯函数、数据来源、不可点语义不变。 |
| `Sources/OnwayUI/History/HistoryView.swift` | `HistoryView` 同款玻璃外壳 + `AppGlassPageHeader(title: history.title, 返回圆钮→dismiss)`；`HistoryContent` 空态 `EmptyStateView(…, style: .glass)`；**有数据态仍整块委托 `OrdersListContent(section:.completed, …)`，本卡未改它、也未复制**。 |
| `scripts/g14-known-violations.txt` | **只删 1 行**：`Sources/OnwayUI/Profile/AccountSubpages.swift:318`（裸 Button → AppPlainButton 后 `lint-g14-native-controls.py` 实测「不再命中」，按提示删行；其余 5 条白名单原样）。 |
| `Tests/OnwayUITests/{Profile, SavedRoutes, History}SnapshotTests.swift` | `stage()` 的底 `AppColor.background` → `ZStack(alignment:.top){ AppGlassCanvas(); view… }`（真实玻璃页底）。`ProfileSnapshotTests.height` 760 → **900**：玻璃字阶 t22/t13 后内容实测 >760，旧高度会把头像顶/页脚裁掉（第一次重录肉眼发现裁切，抬足后重录）。断言/容差未动。 |
| `Tests/OnwayUIKitTests/__Snapshots__/` | 10 张基线重录（见 §3）；其它基线 0 改动。 |

**未改**：`OrdersListView.swift`（`OrdersListContent` 属订单卡 T863，本卡未动）、`HomeView.swift`、`gate.sh`、`Tokens`、`OnwayUIKit` 源、locale 文案、`ProfileSampleData`、任何业务校验/导航目标。

## 2. 设计对照（`docs/design/new design/redesign-2026-12-19/` pages 17/18/19）

- **17-profile**（`01/02`）：玻璃画布；Tab 根页大标题 `t40`「我的」（无返回钮，符合设计）；玻璃身份卡（teal 圆头像 + 首字母、姓名 t22、邮箱 t13/ink2、发丝线、三格数据 42/18/4.9 等宽 t22 + t13 标签）；`账户`/`支持` 分组标题 t22；两张玻璃分组卡（`padding:compact`, r28）内 6 行 `AppListRow(glyph:)`：40×40 青调 soft 图标托 + teal AppGlyphView + t17/ink 标题 + 右侧 `chevronRight`，行间 `strip` 发丝线；退出 `AppButton(style:.secondary, glass:true)`（胶囊玻璃）；页脚现金说明 t13/ink2 + 版本 t11/ink3；TabBar 未动（仍系统 TabView）。设计里的「已实名/信用极好」chip、`里程 km` 等**未造**（无该字段/文案，不改字段文案）。
- **18-saved-routes**（`03/04`）：玻璃页头（返回圆钮 + t40「已保存路线」；副标题设计为「常用路线，一键发布」，现有文案无此键 → 不加，不改文案）；玻璃卡两行路线（`AppListRow(glyph:.saved)` 软 teal 指示图标 + t17/ink 坐标起终点（折行）+ t13/ink2 出发时间；行间 strip）；空态玻璃卡（`EmptyStateView(.noData, style:.glass)`：soft 圆底 teal truck + t17 标题 + t13 说明）。设计里的「常用/晚间」chip、编辑/发布按钮、新建路线行**未造**（当前模型只有坐标+时间、无该操作/字段）。
- **19-history**（`05/06`）：玻璃页头（返回圆钮 + t40「历史」）；空态玻璃卡（`EmptyStateView(.noData, style:.glass)`）。**有数据态**：仍整块委托 `OrdersListContent`（分段 + OrderCard）——它属于订单模块 T863（本卡 allowed 不含 Orders，不复制列表）；T863 玻璃化后本页列表自动变玻璃。当前实拍/基线里列表仍是旧实心样式，**如实登记为已知边界**，不是漏改。

## 3. 快照基线（G-16）

`UPDATE_SNAPSHOTS=1` 定向重录，`git status` 只这 **10 张 PNG 为 M**（其它基线 0 改动，容差 0.005 未动），逐张目检：

| 基线 | 尺寸 | 变化说明 |
|---|---|---|
| `ProfileContent_default` / `_default_dark` | 358×**900** | 整页玻璃换肤：玻璃身份卡 + teal 头像 + 玻璃分组卡/软 teal 图标托行 + 玻璃 `Sign out` 胶囊 + 页脚新字阶；高度由 760 抬到 900（玻璃字阶后内容变高，旧高裁切）。 |
| `SavedRoutesContent_default` / `_default_dark` | 358×420 | 实心紧凑卡 → 玻璃卡 + `AppListRow(glyph:.saved)`（图标托 + teal 圈定位）+ t17/ink 坐标（折行）+ t13/ink2 时间；`AppGlassCanvas` 底。 |
| `SavedRoutesContent_empty` / `_empty_dark` | 358×420 | 旧标准空态 → `EmptyStateView(.glass)` 玻璃空态卡（soft 圆底 teal truck + t17/t13）。 |
| `HistoryContent_empty` / `_empty_dark` | 393×440 | 同上玻璃空态卡（truck 图标 + 「No completed orders yet」文案不变）。 |
| `HistoryContent_default` / `_default_dark` | 393×440 | 仅底换 `AppGlassCanvas`（内容仍是委托的 `OrdersListContent` 旧样式；见 §2 边界）。 |

## 4. 模拟器实测（6 张，1206×2622 原始 `simctl io screenshot`）

设备 iPhone 17 Pro 模拟器 `F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8`（iOS 26.0）。本 worktree 源码
`xcodebuild -project OnwayApp/OnwayApp.xcodeproj -scheme OnwayApp -sdk iphonesimulator -configuration Debug -destination … -derivedDataPath /tmp/onway-T862app build` → BUILD SUCCEEDED → `simctl install` → `simctl launch com.onway.app -uitest-autologin 1`。

| 截图 | 页面 / 模式 | 核对 |
|---|---|---|
| `01-profile-light.png` / `02-profile-dark.png` | 我的 · 浅/深 | `autologin` → 首页 → 点 Tab「我的」→ 实拍：t40「我的」+ 玻璃身份卡（teal 头像 M、Meng/meng@example.com、42 已寄出 / 18 已完成 / 4.9 评分）+ 账户/支持两张玻璃分组卡（青调图标托 + chevron）+ 玻璃 Sign out 胶囊 + 页脚；深色墨绿玻璃 + 亮青头像/图标。 |
| `03-saved-routes-light.png` / `04-saved-routes-dark.png` | 已保存路线 · 浅/深 | 玻璃画布 + 返回圆钮 + t40；玻璃卡两行路线（`AppListRow(glyph:.saved)` + t13 出发时间）。 |
| `05-history-light.png` / `06-history-dark.png` | 历史 · 浅/深 | 玻璃画布 + 返回圆钮 + t40「历史」；其下为委托的 `OrdersListContent`（旧样式，待 T863）——如实记录。 |

**入口说明**：当前主干（eee66cd）里 SavedRoutes / History 的 UI 入口尚未接线（首页快捷行 T733 已废、Carrier 快捷区由 T865 接 `push(.savedRoutes)/push(.history)`）。截图时为直达两页，临时在 `HomeView` 加过 `-t867-verify-page saved|history` 启动参数（仅 seed `path`），**build 后已整文件还原**：`git status` 无 HomeView 改动、`grep -rn t867-verify Sources` = 0 命中；Profile 两张是正常点 Tab 的实拍。因截图 App 是带临时钩子的构建，仅影响进入 Saved/History 的路径，页面渲染代码即最终提交代码。深色用 `xcrun simctl ui <udid> appearance dark` 切换后重截。

## 5. 验证

- `swift build --scratch-path /tmp/onway-T867b`：BUILD SUCCEEDED；`swift test --scratch-path /tmp/onway-T867b`：见 PR 正文（transient 只应剩既有 T870 `AppBanner_glass_default` flake；T890 跟进）。
- `bash mobile_app/scripts/gate.sh`：**exit 0「✓ 全部门禁通过」**（G-16：`ProfileView` / `SavedRoutesView` / `HistoryView` / 六个子页被 T889 结构判定认作玻璃外壳；G-14：白名单 5 条、该文件不再命中）。
- `lint-g14-native-controls.py`：✓ 命中 5 处，均在白名单内。
