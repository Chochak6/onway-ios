# T832 · Carrier 下单流程（Sender 同款三步）站内证据

- 分支：`feat/T832`；基线 `ba9a95d4`（main，已含 T830 的 `CarryOrderDraft` 类型骨架）
- 真机走查环境：iPhone 17 Pro 模拟器 / iOS 26（`F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8`），`-AppleLanguages '(zh-Hans)' -AppleLocale zh_CN`，App 为 `.mock` 数据模式
- mock 发布：`routes.publishRoute(_:)` 走 `RouteRepositoryMock`，总是成功；本卡没有改任何 mock / 仓储 / UIKit 源码

## 做了什么

承运 Tab（首页承运段）现在渲染 **T828 承运主页 → T832 Step1 运力 → Step2 时间 → Step3 核对 → 发布成功回承运首页 + Tab bar 上方悬浮卡「正在匹配订单」**。旧 C1–C4 页面文件与 `CarryHomeContent` 仍保留编译（其它入口不受影响），但承运 Tab 不再渲染它们。

| 文件 | 作用 |
|---|---|
| `Sources/OnwayUI/Carry/CarryOrderHomeContent.swift`（新） | 承运主页内容层：起/终地址 tile（`起` soft 徽章 / `终` brand 徽章）、30pt 点线槽 + 36pt 互换钮、地图钮、「发车方式」分段（`CarryOrderDispatchMode`）、内容流主按钮「下一步」+ 未落点说明句 |
| `Sources/OnwayUI/Carry/CarryOrderStep1View.swift`（新） | Step 1 of 3 运力：`CarryOrderStep1Content` + `CarryOrderStep1View`。4 个 76pt 圆 chip（小/中/大/厢）、5 个自换行胶囊（车辆类型）、4 个容量胶囊 + `.custom` 内联 `AppTextField`（行内「容量必须大于 0」）、件数 `AppStepper`（下限 1）、虚线备注框（`AppSheet` + `AppNoteSheet`，≤500 字，复用 Sender 原语）、footer 下一步 + `capacityBlocker` 说明句 |
| `Sources/OnwayUI/Carry/CarryOrderStep2View.swift`（新） | Step 2 of 3 时间：`CarryOrderStep2Content` + `CarryOrderStep2View`。分段 `出发预约时间 / 出发时间段`；按 `timeMode` 只渲染当前模式：exact 一个 `AppDatePicker`，window 最早/最晚两个，最晚≤最早行内红字 + footer 置灰说明；`继续` 由 `isTimeStepValid` 驱动 |
| `Sources/OnwayUI/Carry/CarryOrderStep3View.swift`（新） | Step 3 of 3 核对（inline 标题「核对」）：Route thread 车型→时间→核对（前二 done、当前核对 4pt halo）、地址卡、路线详情卡（车型+车型小标 / 可载容量 / 可带限制 / 出发时间）、推荐收益卡（`RM 20` + 44pt −/＋圆钮，复用 `SendReviewAmount.stepped` 与 Sender 说明文案）、footer「发布路线」/「发布中…」+ 置灰说明。含内部 `CarryOrderDisplay` 展示拼装函数 |
| `Sources/OnwayUI/Carry/CarryMatchingCard.swift`（新） | 发布后悬浮卡：圆角 20 / padding 14×16 / 1pt 边 / 浮起阴影；40×40 soft 图标托（`arrow.triangle.2.circlepath`）+「正在匹配订单」+ 路线行 + 摘要行 + chevron |
| `Sources/OnwayUI/Home/HomeRoute.swift` | 新增 `.carryOrderCapacity / .carryOrderTime / .carryOrderReview` 三 case（旧 C 链 case 保留） |
| `Sources/OnwayUI/Home/HomeView.swift` | 新增共享草稿 `carryOrderDraft`、`carryMatchingCardVisible`、`isPublishingCarryOrder`、`carryOrderPublished`、发布失败 toast 状态；承运段改渲染 `CarryOrderHomeContent`；`HomeMapTarget` 增 `.carryOrigin/.carryDestination` 并复用 `MapPickerView` 单字段落点；3 个 destination；`makeCarryOrderRouteDraft(from:)` 适配与 `publishCarryOrder()`；footer 挂匹配卡（仅承运段且已发布成功时）；根视图 `onChange(of: carryOrderPublished)` 清栈回首页 |
| `localization/pieces/carry.xcstrings`（+ `Localizable.xcstrings`、两份 `.strings`） | 新增 12 条 key（en + zh-Hans），经 `merge-strings-pieces.py` → `gen-strings.sh` 生成；未手改输出文件。明细见下 |
| `Tests/OnwayUITests/CarryOrderFlowSnapshotTests.swift`（新） | 5 个新 public 可渲染视图 × default/dark = 10 张基线（`Tests/OnwayUIKitTests/__Snapshots__/`）；外壳 `CarryOrderStepNView` 因 `AppScreen`(ScrollView) 由 Gate G-16 `is_shell_view` 结构性豁免 |
| `Tests/OnwayUITests/CarryOrderFlowTests.swift`（新） | 17 条单测：`CarryOrderDisplay` 拼装、`makeCarryOrderRouteDraft` exact/window/transportMode/容量/限制/不完整草稿守卫、接线结构锚点、三个外壳 AppScreen + HidesTabBarOnPush、新文案 key 解析 |
| `Tests/OnwayUITests/`（既有，未改） | 既有 909 条全部保持通过（结构测试 `SendParcelStructureTests` 也原样通过：承运主页面「下一步」用方法引用 `onNext: advanceToCarryOrderCapacity`，不抢它的 `onNext: {` 锚点） |

### 新增 12 条 L10n key（en / zh-Hans）

| key | en | zh-Hans |
|---|---|---|
| `carry.order.home.originBadge` | O | 起 |
| `carry.order.home.destinationBadge` | D | 终 |
| `carry.order.home.originPlaceholder` | Choose origin | 选择起点 |
| `carry.order.home.destinationPlaceholder` | Choose destination | 选择终点 |
| `carry.order.home.swap` | Swap origin and destination | 对调起点与终点 |
| `carry.order.home.pickOnMap` | Pick on map | 在地图上选点 |
| `carry.order.capacity.customLabel` | Custom capacity (kg) | 自定义容量（kg） |
| `carry.order.capacity.customPlaceholder` | Enter capacity | 填写容量 |
| `carry.order.note.sheetTitle` | Add a note | 添加备注 |
| `carry.order.note.sheetSubtitle` | Anything the sender should know. | 让寄件的人知道该注意什么。 |
| `carry.order.matching.departingToday` | Departs today at %@ | 今天 %@ 出发 |
| `carry.order.matching.departingAt` | Departs %@ | %@ 出发 |

其余一律复用既有 key：`carry.order.*`（T830 入库 52 条）、`carry.restrictions.*`、`carry.time.mode.exact/window`、`send.review.amount.cashNote/suggested/adjust/decrease/increase`、`send.contact.save`、`send.parcel.note.cancel` 等。

## 模拟器真机走查（App 实际运行，中文界面）

按顺序走通：承运 Tab → 起点/终点点地图落点 → 下一步 → Step 1 自定义输入错误→纠正、预设、件数 +1、备注抽屉保存 → 下一步 → Step 2 出发预约时间（默认 2026-12-12 15:00）切时间段（09:00–12:00 两个 picker）再切回 → 继续 → Step 3 核对、收益 +2 到 RM 22 再 −2 回 RM 20 → 发布路线 → 自动清栈回承运首页 + 悬浮卡「正在匹配订单」→ 点下一步二次进入 Step 1 草稿完整保留 → 返回首页悬浮卡仍在 → 切到寄件段悬浮卡隐藏、寄件首页正常 → 切回承运悬浮卡恢复 → 系统深色。

| 截图（本目录） | 实机观察点（Accessibility 树 / 截图） |
|---|---|
| `01-home-filled.png` | 起：`Jalan Benteng, 吉隆坡, 吉隆坡联邦直辖区`；终：`Denai Merawan, 吉隆坡, 吉隆坡联邦直辖区`；中部点线 + 互换钮；发车方式分段「拼车」选中；「下一步」可点。空态时按钮 disabled + 「设置好路线与运力后即可发布」（走查初始已见）。互换按钮实测把起/终互换后再换回。 |
| `02-note-sheet-keyboard.png` | 点虚线备注框 → AppSheet 标题「添加备注」/ 副标「让寄件的人知道该注意什么。」/ 字段「备注」；聚焦输入英文备注时键盘弹起，sheet 自动升到大 detent，输入框 y=221 / 保存 y=282 / 取消 y=348 全在键盘顶 y=529 之上；保存后回显备注；取消/下滑不改 `draft.note`。 |
| `03-step1-filled.png` | 选中 中型（76pt 圆 chip 选中态 mint 底 + brand 1.5pt 描边）、四轮（胶囊 2 行：4+1）、`20 kg`、件数 `2`（点过 ＋）、备注已保存回显；「下一步」启用。自定义态实测：选中「自定义」出现 自定义容量（kg）/ AppTextField；输入 `0` → `capacityFieldError` 行内红字「容量必须大于 0」、下一步禁用；改成合法数值（实际输入 `025`→解析 25）后错误消失、下一步启用；最终切回 `20 kg` 预设。 |
| `04-step2-time-exact.png` | 进页默认 `.exact`：AppStepBar(2/3) + 分段 + 白卡内只有一个 AppDatePicker「日期」显示 `12 Dec 2026, 15:00`；「继续」可用。切 `.window` 实测出现「最早」`12 Dec 2026, 09:00` 与「最晚」`12 Dec 2026, 12:00` 两个 picker，「继续」可用；切回 `.exact` 只见一个 picker 且值保留。 |
| `05-step3-review.png` | inline 标题「核对」；Route thread 车型/时间/核对；地址卡起/终两行（起 soft、终 brand 实底）；路线详情：车型=四轮 + 小标「中型」、可载容量=`20 kg`、可带限制=`不限制`、出发时间=`12月12日 15:00`；推荐收益 RM 20 +「线下现金结算 · 建议 RM 20 · 您可以调整金额」；「发布路线」可点。点 ＋ 两次实测 20→22（说明仍写建议 RM 20），点 − 两次回 20。 |
| `06-home-matching.png` | 点「发布路线」后约 2s 自动清栈回承运首页；Tab bar 上方白色圆角悬浮卡：循环箭头图标托 +「正在匹配订单」+ 路线行（长地址单行省略）+ 摘要 `12月12日 15:00 出发 · 四轮 · 20 kg` + chevron；Tab bar 仍可点。随后点首页「下一步」二次进 Step 1：中型/四轮/20 kg/件数 2/备注全部保留；返回后卡片仍在。 |
| `07-home-matching-dark.png` | 系统切深色（`simctl ui appearance dark`）后首页 + 悬浮卡：surface/图标托/主按钮 token 反向正常，文字可读；随后已切回 light。 |
| `08-step1-keyboard-known-issue.png` | **已知限制（见下）**：Step 1 聚焦内联自定义容量输入框后键盘覆盖输入框/错误/件数/备注/底栏的实机证据。 |

此外 `swift test` 的 10 张离屏基线（含每张 dark，英文环境渲染）在 `Tests/OnwayUIKitTests/__Snapshots__/Carry{Order,Matching}*.png`；快照覆盖 Step 1 选中态、Step 2 单日期、Step 3 全卡、主页已填态与悬浮卡（含 `referenceDate` 同日时英文基线显示 `Departs today at 15:00 · Four-wheel · 20 kg`）。

## 已知限制：Step 1 内联输入框被键盘遮挡（同 T163 根因，不在 T832 修）

- 现象（`08-step1-keyboard-known-issue.png`）：Step 1 点「自定义」→ 聚焦内联 `AppTextField`，系统键盘在 y=556 起弹起（实际高度约 318pt），但可滚动内容不自动上移：输入框（y≈658）、行内错误（y≈697）、件数（y≈747）、备注（y≈803）与固定底栏「下一步」（y≈754–828）都被键盘盖住；仍可点空白收起键盘后继续操作（不丢数据），但键盘态无法直接看到输入内容/错误。
- 根因：`OnwayUIKit/AppScreen.swift` 对根视图 `.ignoresSafeArea(.keyboard, edges: .bottom)`，键盘弹起时 ScrollView frame 不缩、也不触发自动滚动到聚焦框；`SendParcelView`（寄件 B1）与 `SendParcelSheets` 是同根既有 `待修` 项（G-22 矩阵 T163），不是 T832 引入。
- 按 Lead 决定：**T832 不改 `OnwayUIKit/AppScreen`、不做页面层键盘规避 hack**（避免与将来 AppScreen 正式键盘避让修法冲突）。`.team/evidence/t165-keyboard-matrix.md` 新行 `Carry/CarryOrderStep1View.swift` 如实记 `待修`，跟踪列引用 `T163（同根）`，证据 `t832/step1-keyboard-cover.png`；Lead 另开跟踪卡处理 AppScreen 键盘避让。备注抽屉（`AppSheet + AppNoteSheet`）键盘态正常（`02-note-sheet-keyboard.png`、矩阵备注）。

## 口径与取舍（请 review 时确认）

1. **Step 2 默认时刻**：`CarryOrderDraft`（T830）的 `exact/earliest/latest` 为 `Date?` 表示「未选」，而设计帧 02-step2 进入即有日期 `2026年12月12日 15:00` 且「继续」可用。`CarryOrderStep2View` 进页（以及切换模式时）若当前模式尚无值，按 Sender 同款固定基线补齐：`.exact` → `SendTimeDraft.defaultDate(hour: 15)`；`.window` → 最早 9:00 / 最晚 12:00（同一 2026-12-12 基线，`SendTimeDraft.defaultDate(hour:)`，快照/行为可复现）。已有值不覆盖。这保持 T830 `isTimeStepValid` 语义不变；种子日期若在现实日期之后/之前，仅影响界面显示，不参与该校验。
2. **发布契约适配（`HomeView.makeCarryOrderRouteDraft`）**：复用既有 `RouteRepository.publishRoute(RouteDraft)`；新草稿字段映射到旧 `RouteDraft`：
   - `exact` → `departureTime = exact`，`arrivalWindow = [exact, exact+1h]`（与 Sender `expectedPickupWindow` 的 exact 口径一致）；`window` → `departureTime = earliest`，`arrivalWindow = [earliest, latest]`（校验已保证 latest>earliest）。另一模式的脏值不参与、不提交。
   - `transportMode`：轿车→`.car`；摩托车→`.motorcycle`；四轮/厢货/小厢货→`.van`（`TransportMode` 仅 car/motorcycle/van/bicycle/walking 五档，取最接近载货档）。
   - `capacityLiters`：现有契约只收正整数升数，新流程收可载容量 kg 档 —— `<1 kg`→1、`5 kg`→5、`20 kg`→20、合法自定义→数值向上取整且至少 1（非法自定义验证本就不放行）；**名义 1 kg ≈ 1 L 换算**，是既有协议字段的适配；后端补 kg/车型字段后替换此函数即可（纯函数单测已锁定映射）。不提交 0/随机/编造值。
   - `restrictions`：与旧 `publishCarryRoute` 同 tag：`.smallCargo→SMALL_CARGO`、`.coldChain→COLD_CHAIN`、`.noFragile→NO_FRAGILE`；`.other/.noLimit` 不提交 tag（`selected` 是 Set，顺序不保证，单测按 Set 断言）。
   - 发布中：`isPublishingCarryOrder` 置真，主按钮变「发布中…」并禁用；成功写 `carryOrderPublished=true` → 根视图 `onChange` 清栈回承运首页 + 显示悬浮卡（不 push 独立结果页）；失败留 Step 3、复位、AppToast 显示 `carry.order.publishFailed`「路线没发出去，请重试」，草稿保留可重试（失败分支由代码路径与单测覆盖；mock 恒成功，模拟器未制造真实失败）。
3. **匹配卡两行摘要与日期**：图标托直接用系统 SF Symbol `arrow.triangle.2.circlepath`，因 `OnwayUIKit/AppIcon` 登记表没有该项且本轮不允许改 UIKit，作为 `CarryMatchingCard` 私有常量集中声明（注释说明）。出发时刻取 `CarryOrderDisplay.departureMoment`（exact → exact；window → earliest）。与 `referenceDate` 同日 → 「今天 HH:mm 出发」；否则 →「M月d日 HH:mm 出发」（英文模板随 Locale）。截图 06 显示 `12月12日 15:00 出发` 是因为 Step 2 固定基线种子是 2026-12-12、走查当天系统日期是 2026-12-19（不同日）；英文快照用 `referenceDate` 与出发同日验证了 `Departs today at 15:00` 分支。悬浮卡只读（spec 未定义点按去处，未编造跳转）；悬浮卡仅在 `segmentState == .carry` 且发布成功标记为真时显示（切到寄件段隐藏）。
4. **地图选点复用**：起/终点点位走既有 `MapPickerView` 单字段入口（`lockedRole` 仅 `.pickup/.dropoff` 两值）。因此 Carrier 的起点/终点在选点页眉会显示既有角色文案「取件点 / 送达点」（见走查时的 accessibility label「取件点、点选地图以放置标记」/「送达点、…」），确认后回填展示名 + 坐标到 `carryOrderDraft`，并在再次打开时带坐标回显。若 Carrier 需专有「起点/终点」标题，需要改 `MapPickerView`（不在 allowed_files），列为后续小项。
5. **Step 3 对照设计帧**：设计帧路线详情「可载容量 20 kg」旁有 `15 L` 小标，但 T830 草稿没有任何升数/货厢数据且本轮不新增字段，我们**不编造**，只显示容量（`20 kg`）；车型旁「中型」小标、推荐收益及说明均按设计帧。件数/备注/发车方式/收益目前不在核对页详情行（设计帧只列 4 行 + 收益卡）；发布时件数不在 `RouteDraft` 契约内、发车方式也不进入发布草稿映射。
6. **旧承运页面**：`CarryHomeContent`、`CarryRouteView`、`CarryCapacityView`、`CarryRestrictionsView` 等文件未删未改（allowed 也没列）；`HomeRoute` 旧 C 链 case 保留。承运 Tab 可见路径全部改走新三步。其它入口若仍 `.carryRoute(...)`/`.carryCapacity` 可继续工作。

## 门禁与测试记录

- `swift build`：Build complete
- `bash scripts/gate.sh`：全部通过（exit 0）；G-14 命中 7 处均在既有白名单（新文件 0 处裸控件）；G-15/G-13/G-16（5 个新可渲染视图各 2 张基线；Step 外壳 shell 豁免）/G-22（矩阵已登记）、G-25/G-26/G-27 等通过；G-27 新 key 未入基线只是既有非失败提示（新 key 尚未进基线属于正常）。
- `swift test`：见 PR 描述最终统计（既有 909 + 新增 27 = 936 全过（`Test Case … passed` 计 936、failed 0）；`CarryOrderFlowTests` 17 条、`CarryOrderFlowSnapshotTests` 10 条）。
- 复现测试：`cd mobile_app && swift test`；重录新基线：`UPDATE_SNAPSHOTS=1 swift test --filter CarryOrderFlowSnapshotTests`。
- 模拟器 App 构建：`cd mobile_app/OnwayApp && xcodebuild -project OnwayApp.xcodeproj -scheme OnwayApp -destination 'platform=iOS Simulator,id=F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8' -derivedDataPath /tmp/t832-dd build` → BUILD SUCCEEDED。
