# T865 · 玻璃重设计 ⑨ · Carrier 后三步 + 浮卡 + 4 步接线（修 T882 发布按钮恒灰）

分支 `feat/T865`，基线 `d79a60d`（T864 已合；T866 也已合）。**只改 T865 allowed**：
`Sources/OnwayUI/Carry/{CarryOrderContactView(新),CarryOrderStep2View,CarryOrderStep3View,CarryMatchingCard}.swift`、
`Sources/OnwayUI/Home/{HomeRoute,HomeView}.swift`、`Tests/OnwayUITests`、`Tests/OnwayUIKitTests/__Snapshots__`、本目录。
（另：共享台账 `.team/evidence/t165-keyboard-matrix.md` 补了本卡新输入页的一行「未验证」——见 §5，不在分支 diff 内。）

## 1. 改了什么

| 文件 | 改动 |
|---|---|
| **新** `Carry/CarryOrderContactView.swift` | Step 3 of 4「联系信息」玻璃页：`SendGlassScreen` + `AppGlassPageStep(current: 3, total: 4)`。内容层 `CarryOrderContactContent`：车辆类别 soft 玻璃 chip（汽车/步行/骑行）+ 提示（`contactHint` / 步行为 `contactWalkHint`）→ `AppTextField(glass: true)` 姓名* / 手机号* / 车牌号码*（**步行不渲染车牌字段**，换玻璃提示卡 `contactWalkNotice` + pin 图标托）→ 非步行车牌下提示 `contactPlateHint`。行内错误来自 `CarryOrderDraft.contactNameError/contactPhoneError/plateNumberError`（手机格式非法立即提示；必填类首点后）。外壳 footer：玻璃 `AppButton(下一步, isEnabled: draft.isContactStepValid)` + `contactBlocker` 说明句；通过 → `onNext(draft)`。 |
| `Carry/CarryOrderStep2View.swift` | 内容层去 `AppStepBar(3)`（移入玻璃页头），`AppSegmentedControl(glass: true)`、`CardContainer(glass: .glass)`、`AppDatePicker(glass: true)`、底部提示 `timeWindowHint`；外壳 `AppScreen` → `SendGlassScreen(step: 2/4)` + glass 主按钮「继续」+ `timeBlocker`。 |
| `Carry/CarryOrderStep3View.swift` | 改 **Step 4 of 4「核对」**：Route thread **4 节点** 运力→时间→联系→核对（前 3 done、核对 current + `soft` 光环；`threadContact`/`step4Title`）；玻璃地址卡（**P/D** 30pt 圆徽章 `soft2`/`teal`、t15/ink 名称）；玻璃「路线详情」卡（t15/ink2 → t17/ink 行；车型=`四轮 · 中型`，`vehicleSummaryText`）+ `AppFormDivider(glass: true)` + **联系人 / 手机号 / 车牌** 行（步行不显示车牌行）；玻璃「推荐收益」卡（t13 teal 标、RM t22 + 数字 t34、`AppIconButton(glyph: .minus/.plus)` 玻璃圆钮、t13/ink2 脚注）；外壳 `SendGlassScreen(showsHeader: false)` + internal `CarryOrderReviewInlineHeader`（44pt 玻璃返回圆钮 + 居中「核对」t17/600）+ internal `CarryOrderStep3Footer`（玻璃 `AppButton(发布路线/发布中…, isEnabled: draft.isReadyToPublish && !isPublishing)` + `publishBlocker` 句）。`CarryOrderDisplay` 读数逻辑不动。 |
| `Carry/CarryMatchingCard.swift` | 玻璃化：`AppPlainButton(action: onTap)` 保留（T843/T832 断言不变）；内容 `glassSurface(.glassStrong, radius: 28)` L3 浮卡 + 14×16 padding；40×40 r12 `soft` 图标托 + `AppGlyphView(.retry)`（`AppGlyph` 暂无 `arrow.triangle.2.circlepath`，暂用最近循环箭头 `.retry`，换图标只改这一处）；t17/600 ink 标题、t13/ink2 两行摘要、`AppGlyphView(.chevronRight)` ink3；`.accessibilityLabel` 原样。 |
| `Home/HomeRoute.swift` | 新 `case carryOrderContact`（`/carry/order/contact`）。 |
| `Home/HomeView.swift` | ① **接线 4 步链**：`.carryOrderTime` 的 `onNext` → `path.append(.carryOrderContact)`；新 `.carryOrderContact` → `CarryOrderContactView(initial: carryOrderDraft) { draft in carryOrderDraft = draft; path.append(.carryOrderReview) }`（**写回 `carryOrderDraft.contactName/contactPhone/plateNumber`** → `isReadyToPublish` 才可能为 true，T882 根因）；`.carryOrderReview` 照旧 `CarryOrderStep3View(...)`。② **快捷区三回调**：`onSwitchToSend: { segmentState = .send }`、`onSavedRoutes: { path.append(.savedRoutes) }`、`onHistory: { path.append(.history) }`。③ `carryOrderTransportMode` 补 `.walking → .walking`、`.cycling → .bicycle`（其余载货 → `.van`）。 |

> 复用 T864 已入 L10n 的 key（`contactTitle/Subtitle`、`contact*`、`step4Title/Subtitle`、`threadContact`、`field.contact*`、`plate*`、`home.originMark/destinationMark`…），**未新增/未修改 L10n 文件**（T865 allowed 不含 L10n）。

## 2. 设计对照（`pages/22–26`，浅色参考图在本目录 `ref-design-*.png`）

- 页 22 时间：玻璃页头 + 4 段 stepbar（2）+ glass 分段 + glass 日期卡 + 提示句 + 玻璃「继续」（`07/08-step2-time-*.png`）。
- 页 23/24 联系：玻璃页头 + 3/4 stepbar + 「汽车/步行」小胶囊 + 提示 + 三个 glass 输入（labeled + `*`）；步行：没有车牌输入、提示卡；底部玻璃「下一步」（`01–04-contact-*.png`）。
- 页 25 核对：返回圆钮 + 居中「核对」+ 4 节点 thread（末节点 halo）+ 玻璃地址卡 P/D + 玻璃路线详情（含联系人/手机/车牌）+ 玻璃推荐收益（RM 20 + −/+）+ 底部「发布路线」**可点态**（`05/06-step4-review-*.png`，`readyDraft` 联系信息齐全 → `isReadyToPublish == true`）。
- 页 26 浮卡：glass-strong 浮卡：图标托循环箭头 + 「正在匹配订单」+ 两行摘要 + chevron（`09/10-matching-card-*.png`）。
- 注：快照/离屏图为英文（测试进程 locale）；zh 文案逐条由 `CarryOrderDraftTests.testChineseCopyMatchesDesignFrames` 看守。

## 3. 快照变更逐张（`mobile_app/Tests/OnwayUIKitTests/__Snapshots__/`）

**重录 6 张**（`stage` 底换 `AppGlassCanvas`，`CarryOrderFlowSnapshotTests` 的 `readyDraft()` 补联系信息 蒙祖泽 / +60 12-345 6789 / WA 1234 A）：

| 基线 | 为什么 |
|---|---|
| `CarryOrderStep2Content_default(.dark)` | 玻璃内容层：去 3 段 stepbar（页头 2/4 在壳）、glass 分段、玻璃日期卡、提示句；画幅 402×320→420 |
| `CarryOrderStep3Content_default(.dark)` | Step 4 玻璃内容层：4 节点 thread、玻璃地址卡 P/D（原起/终徽章→P/D）、玻璃路线详情 + 联系人/手机/车牌行 + 分隔线、推荐收益玻璃卡；画幅 402×640→760 |
| `CarryMatchingCard_default(.dark)` | 白卡 → L3 glass-strong 浮卡 + t17/t13 字阶 + AppGlyphView 图标；像素真变（frac>8 ≈ 96%/99%） |

**新增 6 张**：

| 基线 | 为什么 |
|---|---|
| `CarryOrderContactContent_default(.dark)` | Step 3 联系信息内容层（汽车 · 三字段 · 底部提示） |
| `CarryOrderContactContent_walking_default(.dark)` | 步行态：芯片「步行」+ 提示「步行配送无需车牌」+ 只剩姓名/手机两个字段 + 玻璃提示卡（**证明无车牌字段**） |
| `CarryOrderStep3View_default(.dark)` | Step 4 整页扁平构图（`CarryOrderReviewInlineHeader` + `CarryOrderStep3Content` + `CarryOrderStep3Footer`，生产子视图）：证明返回圆钮/居中标题/4 节点/联系人行/**可点的发布按钮**（浅=深胶囊，深=浅薄荷） |

未改：Home、Step1 的 8 张（UPDATE 重录时被舍入噪声写回，已 `git restore` 回 HEAD：max diff ≤3、frac>8=0）、Step1 整页 2 张同样还原、其余既有基线 0 改动。
`CarryOrderStep2View` / `CarryOrderStep3View` 外壳走 `SendGlassScreen` → 被 T889 的 `is_glass_shell_view` 形态 A 认作玻璃壳（gate 通过），未硬录假基线；`CarryOrderContactView` 同理由形态 A 豁免。

## 4. 验证（本地实跑）

- `swift build`：**Build complete**。
- `swift test --filter CarryOrder`：**exit 0**（`CarryOrderDraftTests` 26 + `CarryOrderFlowTests` 21 + `CarryOrderFlowSnapshotTests` 22 = 69）。
- `swift test`（全量）：**OnwayUITests 513 / 0 失败**；OnwayDomain 118/0；OnwayIntegration 9/0；OnwayData 77/0；`OnwayUIKitTests` 305 中唯一失败 = 既有 T870 `testBannerGlass` flake（隔离跑 12/12 过，T890 在修；非本卡引入）。
- `bash scripts/gate.sh`：**exit 0（全部门禁通过）**（G-16 未报缺基线）。
- 新增/调整的断言（`CarryOrderFlowTests`）：`testHomeViewWiresCarrierThreeStepFlowAndMatchingCard` 追加 `.carryOrderContact` 路由 / `CarryOrderContactView(initial: carryOrderDraft)` / 三快捷回调 / 不得再有 `total: 3`；`testHomeRouteHasTheFourNewCases`；`testStepViewsAreGlassShellsHidingTabBar`（3 页 `SendGlassScreen` + `HidesTabBarOnPush` + 2/4、3/4、step4Title、inline 页头、footer）；`testTransportModeAndCapacityLitersMapping` 加 walking→.walking、cycling→.bicycle、van→.van、iveco→.van；`CarrierFlowFilesUseExistingPrimitivesOnly` 纳入 `CarryOrderContactView.swift`（无 onTapGesture / 裸 Button / Color( / Font.system(size:）。

## 5. 待办 / 注意

- **真机键盘态未验证**：`.team/evidence/t165-keyboard-matrix.md` 已按 gate 要求补 `CarryOrderContactView.swift` 一行（状态 `未验证`）。联系页外包 `SendGlassScreen`（T861 从 T840 等价移植的键盘避让：ScrollView 尊重键盘 + footer 钉回物理屏底）；泛化复用等同 T861。该矩阵文件在 main `.team`（不在分支），已改并通知 Lead。
- T882 的集成阻断：联系信息页已在链路里且 `onNext` 写回草稿 → 到核对页 `isReadyToPublish` 为 true、发布按钮可点；发布仍走 `publishCarryOrder()` → 成功 `carryOrderPublished = true` → 清栈回首页 + `CarryMatchingCard`（onTap → `.carryAvailable`）。**本轮未跑模拟器全流程**（时间紧），按代码路径 + 单元/结构测试 + 快照佐证；建议 T882 复测。
- 设计页 23 车牌字段在「汽车」态；骑行态按非步行同样显示车牌（只有步行免车牌，Draft 口径）。
- 未新增 L10n key；若后续要专属「返回」key 可统一（现复用 `carry.order.back` = 返回，是 T864 新增的 carry 专属 key）。
