# T837 · 清理旧 Carrier 下单流程死代码

- 分支 `feat/T837`，起点 `66819c0`（含 T832/T835；新 Carrier 三步已上线）
- 模拟器走查：iPhone 17 Pro / iOS 26（`F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8`），`-AppleLanguages '(zh-Hans)' -AppleLocale zh_CN`，`.mock`，`-uitest-autologin 1`
- 结论：旧承运 C1–C4 视图 / 旧 route case / 旧 HomeView 状态与发布函数 / 旧测试与基线全部删除；仅 `CarryRestriction` + `CarryRestrictionsDraft` 迁到 `Carry/CarryLegacyTypes.swift`（public API、行为不变）；`swift build`、`swift test`（**901 passed / 0 failed**）、`gate.sh` exit 0；模拟器走查新三步发布→浮卡、可接任务「更换路线」回承运主页、寄件 Tab 正常。

## 删了什么 / 改了什么

| 文件 | 变更 |
|---|---|
| `mobile_app/Sources/OnwayUI/Carry/{CarryHomeView,CarryCapacityView,CarryCanCarryView,CarryRouteView,CarryRestrictionsView}.swift` | **删除**（5 个旧视图文件；旧 `CarryHomeContent`/C1–C4 承运段） |
| `mobile_app/Sources/OnwayUI/Carry/CarryLegacyTypes.swift`（新） | 迁出仍被存活代码/测试使用的唯一两个旧类型：`CarryRestriction`、`CarryRestrictionsDraft`（public API、成员、互斥归一化、校验行为原样）。`validate()` 原先经旧 `CarryRestrictionsCopy.errorOtherNoteRequired` 读 key，旧 Copy 已随页面删除，改为直接 `L10n.text("carry.restrictions.error.otherNoteRequired")` —— 返回同一文案。无 SwiftUI 视图 |
| `mobile_app/Sources/OnwayUI/Home/HomeRoute.swift` | 删旧 5 case：`.carryRoute(CarryRouteDraft?)`、`.carryCapacity`、`.carryCanCarry`、`.carryTime(CarryRouteDraft)`、`.carryRestrictions` 及过时注释。保留 T832 三 case + `.carryAvailable` + `.carryTaskDetail` + `.carryOrderProgress` 等 |
| `mobile_app/Sources/OnwayUI/Home/HomeView.swift` | 删仅服务旧链的 `@State`（`carryCapacity`、`carryRoute`、`carryPublishing`、`carryPublishSucceeded`、`carryPublishError`）与函数/属性（`carryPublishSummary`、`carryCanCarrySummary`、`carryTimeText`、旧 `publishCarryRoute(restrictionsDraft:)`、`carryTransportMode`、`carryCapacityLiters`）；删 `destination(for:)` 旧 5 case 分支；`.carryAvailable` 的 `onChangeRoute` 从悬空的 `path.append(.carryRoute(carryRoute))` 改成 `{ segmentState = .carry; path.removeAll() }` 回承运主页；更新旧注释锚点。**未改**新三步（`CarryOrderHomeContent`/Step1–3/`CarryMatchingCard`/`publishCarryOrder`）与 `.carryAvailable/.carryTaskDetail/.carryOrderProgress` 页面行为 |
| `mobile_app/Sources/OnwayUI/Home/HomeContent.swift` | **仅 1 行注释**（Lead 批准扩 allowed）：`CarryHomeContent()` 提到旧类型 → 「Carry 段内容由调用方传入（本文件不认识具体内容类型）」，为验收 grep 清零；无代码改动 |
| `mobile_app/Sources/OnwayUI/Carry/OrderProgressView.swift` | **仅 2 处注释**：清掉旧 `CarryRestrictionsView` 提及（行为零改动） |
| `mobile_app/scripts/g14-known-violations.txt` | 删被删文件条目 `Sources/OnwayUI/Carry/CarryCapacityView.swift:455`（26→25 行，G-14 命中 7→6，均在白名单） |
| `mobile_app/Tests/OnwayUITests/{CarryCapacityDraftT577Tests,CarryHomeSnapshotTests,CarryRouteSnapshotTests,CarryRouteValidationTests}.swift` | **删除**（只测已删视图/旧类型的旧测试） |
| `mobile_app/Tests/OnwayUITests/OrderFlowSnapshotTests.swift` | 删旧承运 C2 运力 / C2 可带 / C3 限制 / T481 承运时间步各测试与仅其使用的 `packageRoot`/`codeLines` 辅助；保留 Send B2/B3/B4、T478 TimeMode、HomeQuickEntries 测试与基线；更新头注释 |
| `mobile_app/Tests/OnwayUITests/T804AppPlainButtonTests.swift` | `testFormerTapSitesNowUsePlainButton` 文件清单移除已删的 `CarryHomeView.swift`、`CarryRouteView.swift` 两项（其余存活 9 文件断言原样保留，未放宽任何断言） |
| `mobile_app/Tests/OnwayUIKitTests/__Snapshots__/` | 删 14 张旧基线 PNG + 14 个 sidecar `.env.json`（`CarryHomeContent_*`、`CarryCapacityContent_*`、`CarryCanCarryContent_*`、`CarryRouteContent_*`、`CarryTimeContent_*`、`CarryRestrictionsContent_*`）；`__environment.json` 旧共享 map 仅删 9 条对应孤儿 key（其余条目/格式不动；`testEveryBaselineHasEnvironmentFingerprint` 从红转绿） |
| `mobile_app/Tests/OnwayUITests/{CarryRestrictionsDraftTests,CarryOrderDraftTests,CarryOrderFlowTests,CarryOrderFlowSnapshotTests,...}.swift` | **未改并保留通过**（仍引用已迁出的 `CarryRestrictionsDraft` 等存活类型） |
| `docs/evidence/T837/` | 本 README + 4 张模拟器截图 |

**未改**：L10n / xcstrings / `.strings`（旧 key 保留，不确定不动）；`CarryAvailableView.swift` / `TaskDetailView.swift` / `OrderProgressView.swift` 视图行为；`OnwayUIKit` 源码；`Package.swift`；新三步文件。

## 依赖盘点（为什么只迁两个类型）

对 5 个旧文件全部顶层声明做 `grep`：分别统计「存活 Sources（排除 5 旧文件）」「其他旧文件」「Tests」引用，并逐条看存活 Sources 命中行是否为注释。结论：

| 旧类型 | 存活代码真实引用 | 处置 |
|---|---|---|
| `CarryRestriction` | `CarryOrderStep3View.swift:47`（`restrictionsText` 用 `allCases`/`isOn`）；单测/快照草稿 | **迁出**到 `CarryLegacyTypes.swift` |
| `CarryRestrictionsDraft` | `CarryOrderDraft.swift`（属性默认值/校验）、`CarryOrderStep3View.swift`、`CarryRestrictionsDraftTests` 等 | **迁出**（`validate()` 直读同一 L10n key） |
| `CarryRestrictionsCopy` | 仅旧 `HomeView.swift` 的 `CarryRestrictionsCopy.youLabel`（旧 `case .carryRestrictions`）+ 已删 `OrderFlowSnapshotTests` C3 段；无存活真实引用 | 随旧视图删除；`CarryRestrictionsDraft.validate()` 改读同一 key，行为不变 |
| `CarryPublishSummary` | 仅旧 `HomeView.carryPublishSummary`（旧发布链） | 随旧视图删除 |
| `CarryHomeSampleData` / `CarryHomeActiveJob` / `CarryHomeCopy` | 全仓 `grep` 仅 `CarryHomeView.swift` 内使用；存活文件 `OrderProgressView.swift:583`、`TaskDetailView.swift:612` 只是注释提及，无代码引用（与卡面预估不同，已向 Lead 报备并获采纳） | 随 `CarryHomeView.swift` 删除；不迁 |
| `CarryRouteDraft` / `CarryRouteBlocker` / `CarryRouteCopy` / `CarryRouteValidation` / `CarryRouteContent` / `CarryTimeContent` / `CarryTimeView` / `CarryTimeMapping` / `CarryEditTarget` / `CarryCapacityIssue` | `CarryRouteDraft` 仅在旧 HomeRoute/HomeView 旧链 + `CarryOrderDraft` 注释；`CarryRouteCopy` 仅注释与已删 `CarryRouteValidationTests`；其余仅旧链或旧测试 | 随旧文件/旧测试删除；不迁 |
| `CarryCapacityDraft` / `CarryVehicleClass` / `CarryVehicleMode` / `CarrySpecificModel` / `CarryCapacityCopy` / `CarryCanCarryCopy` / `CarryCapacityContent` / `CarryCanCarryContent` / `CarryCapacityView` / `CarryCanCarryView` / `CarryHomeContent` | 仅旧 HomeView 旧链、旧文件互引、已删测试/注释/验收注明旧名 | 删除 |

说明：`OrderProgressView.swift` 的 `CarryHomeSampleData.activeJob` 注释、`CarryOrderDraft.swift` 的 `CarryRouteDraft`/`CarryRouteBlocker` 历史注释、`TaskDetailView.swift` 的 `CarryRouteCopy` 历史注释按卡面「注释里的旧引用不必动」保留；它们不参与编译/验收 grep（验收 5 个旧视图名在 `Sources` 中命中数为 **0**）。

## 验收与验证

- `grep -rnE 'CarryHomeContent|CarryCapacityView|CarryCanCarryView|CarryTimeView|CarryRestrictionsView' Sources --include='*.swift'` → **0 行**（清理旧文件后；HomeContent 注释与 OrderProgress 注释已清）
- `swift build` → Build complete
- `swift test` → **901 passed / 0 failed**（`936 → 901` 减少 35 条，全部来自被删旧测试/C2–C3 旧段；含非更新模式快照比对通过）
- `bash scripts/gate.sh` → **exit 0 全绿**（G-14 命中 6 处均在显式白名单 6 条内；G-16 旧基线无缺无孤儿；其余 G-13/15/22/25/26/27/29/31 等通过）

## 模拟器走查与证据

| 截图（本目录） | 验证点 |
|---|---|
| `01-new-three-step-home-matching.png` | **最终代码构建**。承运 Tab → 起点地图落针 `Jalan Benteng, 吉隆坡, 吉隆坡联邦直辖区`、终点 `Denai Merawan, 吉隆坡, 吉隆坡联邦直辖区` → 下一步 → Step1 中型/四轮/20 kg → Step2 默认 2026-12-12 15:00 → Step3 核对（四轮+中型标、20 kg、不限制、推荐收益 RM 20）→ 发布路线 → 清栈回承运首页 + Tab bar 上方悬浮卡「正在匹配订单」，摘要 `12月12日 15:00 出发 · 四轮 · 20 kg`。新三步未被清理破坏。 |
| `04-send-tab-normal.png` | **最终代码构建**。启动即寄件 Tab：取件/送达地址卡、寄送方式、下一步置灰 + 说明句正常（发送侧零影响）。 |
| `02-carry-available-before.png` | 可接任务页（`CarryAvailableView`）：标题「可接任务」/「今日顺路可接请求」、路线头 `Pavilion KL → Mid Valley` / `Departing 14:30 · Perodua Bezza` + 「更换路线」按钮、两条任务卡（含图标/金额/绕行/起终）正常渲染。 |
| `03-carry-available-after-change-home.png` | 点「更换路线」后 1.5s 内：回承运主页（**承运段选中**、起/终选择占位、发车方式、下一步置灰 +「设置好路线与运力后即可发布」），无崩溃/无空转；Tab bar「首页」仍选中。 |

### ⚠️ 走查发现 + 验证方式说明（请 review 知悉）

- **`.carryAvailable` 当前 App 内无 UI 入口**：全 `Sources` 只有 `HomeRoute.case carryAvailable` 定义与 `HomeView.destination` 的 `case .carryAvailable`，**没有任何 `path.append(.carryAvailable)`**；T832 新承运主页（`CarryOrderHomeContent`）也没有顺路任务入口。这是 T832 上线后已存在的可达性现状（不是 T837 删出来的；旧入口在 T832 已不再渲染的旧主页里）。本卡按要求只把 `onChangeRoute` 从悬空改回承运主页，未新增入口（不越界加产品功能）。建议另开小卡决定是否在新主页恢复可接任务入口。
- 因此为实测「更换路线」Interactive 行为，本地构建时**临时**在 `HomeView.path` 初值加了一个仅认 `-t837-verify-available` 的初始 `[.carryAvailable]` 钩子（**仅本机验证、未提交**），用 `xcrun simctl launch … -uitest-autologin 1 -t837-verify-available 1 -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN` 启动到可接任务页后点「更换路线」；随后已还原 `path = []`，`grep -rn 't837-verify' Sources` 无命中，还原后再次 `swift build` 通过；`01`/`04` 截图来自还原前不含钩子的最终代码首次构建，`02`/`03` 来自同一代码 + 临时初始 route 的验证构建（除初始 path 外代码完全相同）。未新增测试用后门/启动参数到提交代码。
- **未测/未改**：未点任务卡（`onSelectJob` 原样保留）、未改 TaskDetail/OrderProgress 行为；L10n 旧 key 未动；未在实体真机跑（均模拟器）。
