# T863 · 玻璃重设计 ⑦ 订单（列表 / 详情 / 时间线 / 取消确认）

分支 `feat/T863`，基线主干 `99105e5`（含 T857/T858/T869/T870/T864/T889/T859/T862/T861/T866/T860）。只改 allowed 内：`OnwayUI/Orders/*` 4 个视图、`OnwayUIKit/Components/OrderCard.swift`、`scripts/g14-known-violations.txt`（仅删 CancelOrderSheet:215 已不命中豁免）、`Tests/OnwayUITests`（无源码锚点改动）、`Tests/OnwayUIKitTests/__Snapshots__`（25 张重录）、本证据目录。**HomeView / OnwayApp / gate.sh / Token / L10n 目录零改动**（`git diff --name-only 99105e5..HEAD` 可核；`OnwayApp.swift` 仅截图期间临时钩子、已还原）。

设计依据：`docs/design/new design/redesign-2026-12-19/pages/13-orders-list-*`、`14-order-detail-*`、`15-order-timeline-*`、`16-order-cancel-sheet-*`（浅/深）。

## 1. 改了什么

### 共用玻璃外壳 `OrdersGlassScreen`（定义在 OrdersListView.swift，internal）

`ZStack { AppGlassCanvas(); ScrollView { AppGlassPageHeader(title/subtitle/backLabel, onBack: showsBack ? dismiss : nil) .overlay(alignment:.bottomTrailing){ trailing } + content } .scrollIndicators(.hidden) .scrollBounceBehavior(.basedOnSize) }` + iOS `.toolbar(.hidden, for: .navigationBar)`。无返回（`showsBack:false`）时不画返回圆钮（Tab 根页列表）；详情/时间线 `showsBack:true` 用毛玻璃返回圆钮走原生 dismiss。

- **OrdersListView**：`public struct OrdersListView.body` 常量委托 internal `OrdersListGlassScreen`（原 `NavigationStack(path:)` + 所有 `.navigationDestination/.sheet/.task/.appToast` 逻辑整体保留；body 外层铺 `AppGlassCanvas()`，旧 `AppScreen` 撤掉）。右上搜索动作保留：`AppIconButton(glyph: .search, accessibilityLabel: OrdersListCopy.search, glass: true, action: onSearch)` 玻璃圆钮（设计 13 未画搜索，但交互不改故保留，放页头右上）。
- **OrdersListContent**：`AppSegmentedControl` 未变仍走 T858 glass?（默认外观；本次未改控件本体）→ 玻璃分段观感来自页面背景；`CardContainer {` → `CardContainer(glass: .glass)`；所有 `AppColor.*` 0 残留→`AppGlassColor.*`（ink/ink2/ink3/teal/strip/canvas）；`Image(systemName: AppIcon.Field.pickup/Nav.forward)` → `AppGlyphView(.pickup/.chevronRight, 12)`；Divider 改 `AppGlassColor.strip`。
- **OrderDetailView**：`AppScreen(title: detail.orderId)` → `OrdersGlassScreen(title:, showsBack:true)`；`OrderDetailContent` 卡 `CardContainer(glass:.glass)`；状态图标 `Image(systemName: statusSymbol)` → `AppGlyphView(statusGlyph, 20, semibold)`（新增六态 AppGlyph 映射，同上 T866）；承运人图标→`AppGlyphView(.user)`；Call 文案色 `AppColor.primaryActionFill`→`AppGlassColor.teal`；5 个 `AppButton` 传 `glass: true`（查看时间线/取消/匹配/编辑等按原状态分支）；`AppKeyValueRow(` 调用数不变（T770 4 页合计 15 处锚点通过）；`AppPlainButton(` 保持（T804 锚点通过）。
- **TimelineView**：`AppScreen(title: TimelineCopy.title, subtitle:)` → `OrdersGlassScreen(title:, subtitle:, showsBack:true)`；`TimelineContent` 时间线整张卡 `CardContainer(glass:.glass)`；状态图标 `Image(systemName: AppIcon.symbol(for:))` → `AppGlyphView(Self.glyph(for:), 13, semibold)`（六态映射）；节点背景 `AppColor.tileFill`→`AppGlassColor.soft`，连线 `AppColor.border`→`AppGlassColor.strip`，色→glass ink/ink2/ink3/teal；`TimelineView` 存储 `events/actorName` 并在 body 内构造 `TimelineContent(events:actorName:)`（与原先 init 里构造等价；为满足 T889 壳结构判定的委托类型存在性）。
- **CancelOrderSheet**：`AppSheetConfig(... glass: true)`（顶部 36 圆角=`AppGlassRadius.sheet`，系统 drag indicator 由 AppSheet 原生 `.presentationDragIndicator(.visible)` 提供——`cancelOrderSheet(...)` modifier 的配置改玻璃）；`CancelOrderContent` 全部 `AppColor.*`→`AppGlassColor.*`，块间距 `lg→sm`（为在 medium detent 容纳左对齐玻璃标题+内容，纯视觉）；`reasonRow` 的裸 `Button { … } label: { AppListRow(...) }` → `AppPlainButton(action:) { AppListRow(...) }`（与 T802/T804 同口径，原生 Button+.plain）→ **g14-known-violations.txt 删除 `Sources/OnwayUI/Orders/CancelOrderSheet.swift:215` 一行**（已不再命中，gate ✓ G-14 剩 1 条合法豁免）。
- **OrdersListView.cancelSheet(for:)**（送达确认 sheet 的实际呈现处）：由原来裸 `.sheet(item:) { VStack(无内距) }` 改为原生 sheet chrome + 玻璃内容：`VStack { Text(CancelOrderCopy.title) 左对齐 t22 glass ink + CancelOrderContent(...) + cancelError }`，`.padding(.horizontal, pageHorizontal)` `.padding(.top, AppSpacing.xl)`，`.background { AppGlassCanvas() }`，`.presentationDetents([.medium, .large])`、`.presentationCornerRadius(AppRadius.sheet)`（36，与 AppGlassRadius.sheet 同值；遵守 `CornerRadiusConsistencyTests` 唯一允许写法）、`.presentationDragIndicator(.visible)`（系统拖柄，不手绘胶囊/标题栏）。**未手绘任何弹窗 chrome**。
- **OrderCard.swift（UIKit 组件）**：`CardContainer`→`CardContainer(glass: .glass)`、`AppColor.*`→`AppGlassColor.*`、`Image(systemName:"chevron.right")`→`AppGlyphView(.chevronRight, 12)`；**默认外观直接玻璃化**（该组件仅 PreviewRenderer 调用，无 App 页面调用方；其 7 张快照基线重录，另 HistoryContent 3 张因它而变一并重录）。`OrderCardModel`/API/交互（onTapGesture 原样）未改。

## 2. 模拟器证据（本目录，8 张 = 4 页 × 浅/深）

设备：iPhone 17 Pro 模拟器 `F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8`（iOS 26，booted）；`-AppleLanguages '(zh-Hans)' -AppleLocale zh_CN` + `-uitest-autologin 1`。构建 `xcodebuild -project OnwayApp/OnwayApp.xcodeproj -scheme OnwayApp -configuration Debug -destination 'platform=iOS Simulator,id=F39EFED4-…' -derivedDataPath /tmp/t863-dd build` → **BUILD SUCCEEDED**（多次增量均成功）。

| 文件 | 页面 / 观察 |
|---|---|
| `01-orders-list-light.png` / `02-orders-list-dark.png` | 订单列表：玻璃 canvas + 大标题「订单」/副标「4 个订单」+ 玻璃搜索圆钮 + 玻璃分段（进行中/已完成）+ 4 张玻璃任务卡（状态 chip、单号 mono、货名/重量、服务徽标、`AppGlyphView` teal 路线行、时间副行、RM 金额）+ 系统 TabBar（玻璃胶囊） |
| `03-order-detail-light.png` / `04-order-detail-dark.png` | 订单详情 GP-2614：毛玻璃返回圆钮 + 玻璃状态卡（teal 车辆图标 + 运送中 + 今日 16:20 送达 + 4 个 milestone 点：已发布/已接单/已取件 teal，已送达灰）+ 同卡分隔（取件/送达、Small parcel、重量 2kg、货到付款 RM18.00 + 「Onway 不经手支付」）+ 黑玻璃圆角「查看时间线」带时钟 glyph + 系统 TabBar。样例 detail 无 carrier 信息 → 承运人/致电区不渲染（既有数据口径，非本次改动） |
| `05-order-timeline-light.png` / `06-order-timeline-dark.png` | 时间线：毛玻璃返回圆钮 + 大标题「时间线」/副标「GP-2614」+ 玻璃时间线卡（状态 glyph/标题/时间/弱副行，最新 teal 其余 ink2） |
| `07-cancel-sheet-light.png` / `08-cancel-sheet-dark.png` | 取消确认：detail 页压暗之上原生 sheet（玻璃 canvas，顶部圆角，**系统 drag indicator**）+ 左对齐玻璃标题「取消该订单?」+ 摘要/后果说明/「原因」+ 4 个 AppListRow 单选（选中 teal + 右侧 confirm 对勾）+ 红玻璃「取消订单」+ teal 玻璃「保留订单」。原生 sheet `.presentationDetents([.medium,.large])`，内容全在一屏 |

**截图用临时钩子（未提交、已还原）**：截图构建时临时在 `OnwayApp.swift` TabView 加 `.onAppear`（`-t863-verify` → `selection = .orders`）并在 `OrdersListGlassScreen` 加 `-t863-verify-step list|detail|timeline|cancel` 的 `onAppear` seed（设 `path = [.orderDetail("GP-2614")]` / `[.orderTimeline("GP-2614")]` / 同时 `cancellingOrderId = CancelTarget(orderId:"GP-2614")`）。**提交前已整段删除**：`git diff -- mobile_app/OnwayApp/OnwayApp.swift` 空；`grep -rn "t863-verify\|t863Verify" mobile_app/Sources mobile_app/OnwayApp` → 0 命中。

### 与设计的偏差（如实说明）

1. **取消确认 sheet 标题位置**：设计 16 为「系统拖柄上方居中 / 其下左对齐标题」。本实现用原生 `.presentationDragIndicator(.visible)` + 内容内左对齐玻璃标题；在 iPhone 17 Pro iOS 26 的 `.medium` detent 上，标题首行与居中拖柄处于同一高度带（标题完整可读、无裁切；拖柄在标题右侧居中）。曾尝试 NavigationStack toolbar inline 标题（AppSheet 同款）会与首行摘要重叠、加大 top padding 不生效，最终采用内容内标题。**这是已知视觉偏差**（不影响交互/文案）。
2. **订单列表搜索按钮**：设计 13 未画搜索，但旧页有 `onSearch` 交互 → 保留为页头右上玻璃圆钮 `AppIconButton(glyph:.search, glass:true)`（交互不改优先）。
3. **列表分段只有 2 段**（进行中/已完成）：旧 `OrdersListSection` 枚举只有这两段（无「全部」），文案/枚举不改。
4. **系统 TabBar 保留**（T572 用户拍板的原生 Liquid Glass TabView）；设计稿玻璃浮条属全局收口（T864/T865/T868），不在本卡 4 个 Orders 视图 + OrderCard 范围。TaskDetail 无 carrier 信息时无 carrier 卡（既有数据样例口径）。
5. **StatusChip/ServiceTypeBadge 的文案/外观**仍是既有组件（不在 T863 allowed 的 UIKit 组件清单里，仅 OrderCard 可改）；页面未改动其默认外观。
6. 字体仍沿用既有 `AppFont.*`（未改字阶；颜色/圆角/玻璃层级已全走 `AppGlassColor/Surface/Radius/Type?`——字号未换 AppGlassType），以确保与既有断言/排版无回归；如评审要求统一字阶可后续卡处理。

## 3. 测试 / 门禁 / 快照

- `swift build`：Build complete!（exit 0）。
- `bash scripts/gate.sh`：**exit 0 ✓ 全部门禁通过**（G-14：`CancelOrderSheet.swift:215` 豁免删除后剩 1 条；G-16：`OrdersListView/OrderDetailView/TimelineView` 由 T889 的 `*GlassScreen` 壳结构判定豁免，无新增像素假基线）。
- `swift test`：UITests **516/0**（含 T804/T770 锚点、CornerRadiusConsistencyTests 516 全绿）、UIKit 305 仅 1 failure `testBannerGlass`（既有主干 T870 flake，T890 在修；非本卡）、Integration 9/0、Domain 118/0、Data 77/0 → **1025 executed / 1024 passed，仅既有 flake**。
- 快照（G-16）：`UPDATE_SNAPSHOTS=1` 精确重录 **25 张**（相对 base 99105e5 `git diff --name-only -- __Snapshots__` = 25 PNG，全部 `M`、尺寸**全部不变**、黄条 **0.00%**、env 未动、未放宽任何容差/断言）：

| 组 | 张数 | 原因 |
|---|---|---|
| CancelOrderContent accepted/pending/pending_dark | 3 | 内容层全部 AppGlassColor 换色；final 又因 medium 一屏压缩块间距 lg→sm 重录（同尺寸） |
| OrderDetailContent default/default_dark/accepted/pending | 4 | 卡改 `CardContainer(glass:.glass)` + 色→glass + 状态/承运人图标→AppGlyphView + 按钮信息色→teal |
| OrdersListContent active/active_dark/completed | 3 | 卡改玻璃 + 色→glass + route 图标→AppGlyphView + 分隔线→strip |
| TimelineContent default/default_dark/accepted/inTransit/pending | 5 | 时间线卡玻璃 + 色→glass + 状态图标→AppGlyphView |
| HistoryContent default/default_dark/empty | 3 | 共享 `OrderCard` 玻璃化后 History 列表卡片随之变（非 History 源码改动；`git diff` 无 History 文件） |
| OrderCard carrier_delivered / sender_cancelled / sender_delivered / _delivered_ax3 / _delivered_dark / _inTransit / _pending | 7 | OrderCard 组件玻璃化（CardContainer(.glass)+glass 色+chevron AppGlyphView） |
- 说明：`CancelOrderContent_*` 的 **3 张在首轮已有一次**，最终因取消 sheet 间距压缩再次重录（仍同尺寸/0 黄）；`HistoryContent_*` 3 张为共享 OrderCard 连带变化，已如实记入本表与 PR。

## 4. 备注 / 未做

- 取消 sheet 的 `.presentationCornerRadius(AppRadius.sheet)` 用 36 的 AppRadius.sheet（与 AppGlassRadius.sheet 同值），因为 `CornerRadiusConsistencyTests` 唯一允许该写法；未改测试。
- `AppSheetConfig.glass` 的 `cancelOrderSheet` modifier 已设 `glass: true`（供未来调用方），但 OrdersListView 实际用的是自己的 `.sheet(item:)` → 已按同样原生 chrome+玻璃内容规则重写 `cancelSheet(for:)`（见 §1）。
- 未改任何交互/回调/数据/状态机/字段/文案 key；`TaskDetailCopy` 等不在本卡；无新 L10n key。

## 5. 最终收尾补充

- 最终 head `588eb34`（本 README 追加前）；`swift build` OK、`bash scripts/gate.sh` exit 0、UITests 516/0（`CornerRadiusConsistencyTests` 的 `.presentationCornerRadius(AppRadius.sheet)` 唯一允许写法已改用，36 值不变）。全量 `swift test` 唯一失败为既有主干 `OnwayUIKitTests.testBannerGlass`（T870/T890），与 T863 无关。
- 取消 sheet 的 `cancelSheet(for:)` 在最后一轮调整为「内容内左对齐标题 + 系统 drag indicator」，截图 07/08 已按最终构建重截；重录快照 `CancelOrderContent_*` 3 张随之更新（同尺寸/0 黄）。
- `OnwayApp.swift` / `OrdersListView` 的 `-t863-verify*` 临时钩子已全部删除（`git diff 99105e5..HEAD --name-only` 不含 OnwayApp；`grep` 0 命中）。
