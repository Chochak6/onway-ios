# T866 · 玻璃重设计 ⑩ 承运其它页（可接任务 / 任务详情 / 进行中任务）

分支 `feat/T866`，基线 `96e99ed`（T857+T858），收尾合并 `04a7ef7`（含 T864、T889 的 `*GlassScreen` 壳识别）。
只改 `mobile_app/Sources/OnwayUI/Carry/CarryAvailableView.swift`、`TaskDetailView.swift`、`OrderProgressView.swift` + 测试/快照 + 本证据目录。**HomeView 等其它源码零改动**（`git diff --name-only | grep HomeView` 为空）。

设计依据（主仓只读参考）：`docs/design/new design/redesign-2026-12-19/pages/` 的
`27-carry-available-light/dark`、`28-carry-task-detail-light/dark`、`29-carry-progress-light/dark`、`30-carry-empty-light/dark`。

## 1. 改了什么（纯外观层；数据 / 文案 / 交互回调不变）

三页外壳统一从旧 `AppScreen` 换成玻璃壳：
`ZStack { AppGlassCanvas(); ScrollView { VStack { AppGlassPageHeader(backLabel: L10n.text("map.picker.back"), onBack: { dismiss() }); Content } … } }`
- 玻璃返回圆钮 `AppGlassBackButton`（44×44）+ 大标题/副标题；返回仍走原生 `dismiss`；
- `#if os(iOS)` 隐藏系统导航栏；TaskDetail/OrderProgress 另隐藏系统 TabBar（推入页无底栏，设计 28/29）；
- CarryAvailable 保留底部 TabBar（设计 27/30 有底栏；当前 App 的底栏是系统 TabBar，玻璃浮条 `AppGlassTabBar` 属 T869 组件、接入归 T864/T865 主页壳，不在本卡文件范围）。
- 页面层图标全部 `AppGlyphView`；颜色/圆角/字阶/描边只用 `AppGlassColor / AppGlassLevel / AppGlassRadius / AppGlassType / AppGlassControlMetrics / AppStroke`，无 `AppColor.` / `AppFont.` / `Color(` / `Font.system(size:)` / 裸 `Image(systemName:)` / `onTapGesture`。

### CarryAvailableView（设计 27 / 30）
- 旧 `routeCard` 平涂块 → L2 玻璃 route 卡：`AppGlyphView(.route)` teal + 路线标题 `t17/ink` 单行（`minimumScaleFactor 0.80`）+ 副行 `t13/ink2` 单行（0.70 缩放，不截断）+ 右侧 `AppPlainButton` 文字动作 `Change route`（原生 Button + `.plain`，44pt 高度）。
- 旧 `CardContainer` 任务卡 → `AppPlainButton` 包 `AppGlassCard(.glass)` 整卡按钮：货名 `t17`、规格 `t13`、报价 `t22` 等宽数字、timing `t13/ink3`、绕行距离 `AppGlyphView(.route)` teal + `t13/ink2`（仍显式给出）、strip 发丝线、起终点 `AppGlyphView(.pickup/.forward)` + `t13/ink2`。
- 加载态：三条 `AppGlassLevel.glass` 圆角 28 骨架条（保留 loading 读屏）。
- 失败态：玻璃面板（soft 圆托 `.warning` 图标 + 标题/说明 + `AppButton(glass: true)` Retry），与空态分开。
- 空态（设计 30-carry-empty）：不再先摆空路线卡；居中 96pt L2 玻璃圆托 `AppGlyphView(.truck)` + `t22` 标题 + `t15/ink2` 说明 + 玻璃胶囊 `Change route`（复用既有 `onChangeRoute` 回调 / 既有文案 key）。整页空态在标题下加 `AppSpacing.xxl * 6` 留白使其落在页面中段。
- `CarryAvailableCopy` / `CarryAvailableJob` / `CarryCurrentRoute` / `CarryAvailableState` 未动。

### TaskDetailView（设计 28）
- 主态顺序：`priceCard`（Sender bid + `serviceType` + 出价 `t22` 等宽 + `fitsRoute` 玻璃描边 chip + `noExtraFees`）→ `routeCard`（`fitsRoute` + `fitsRouteValue` teal；`AppKeyValueRow(glass:true)` 的 pickup / deliver / window）→ `notesCard`（`cargoInfo` 标题 + 货名/规格单行缩放 + cargoInfo 副行 + 发丝线 + `AppKeyValueRow(glass:true)` 的 sender + 发丝线 + `orderNote` 多行值）→ `AppButton(glass: true)` 主按钮 → `acceptNote`。
- 文案枚举 `TaskDetailCopy` 26 条、`allStrings` 不变；`state.isButtonDisabled` 判定原样保留；`senderPhone == nil` 仍只显示名字、无占位；`fitsRoute=false` 仍不显示 chip/顺路行；`canAccept=false` 仍保留按钮但禁用并显示 `acceptNoteNotOnRoute`；`isActionAvailable=false` 显示 `acceptNoteUnavailable`。
- 被抢态 `takenByState`：`AppGlassCard(.glass)` + 64pt soft 圆托 `AppGlyphView(.userChecked)`（`person.fill.checkmark`）+ `t22` 标题 + `t15/ink2` 说明 + `AppButton(glass: true)` 返回可接任务 + `t13/ink3` footnote；无 Retry。
- `gone` / `failed`：玻璃状态面板（soft 圆托 `.search` / `.warning` + `AppGlassCard(.glass)` + `AppButton(glass:true)` 唯一动作）。
- 标题仍为 `task.requestId`（旧口径；L10n 未新增/未改，现有 catalog 没有「任务详情」title key，按「不改文案/L10n」保留请求号 — 与设计稿标题字面不同已在 PR 说明）。`TaskDetailSampleData` 未动。

### OrderProgressView（设计 29）
- 三卡 + 底部动作：
  1. `statusCard`：`AppGlassCard(.glass)`，状态语义图标（`AppGlyphView`，按 6 态映射）+ `statusTitle` `t22/teal` + 发丝线 + **4 个玻璃进度节点**（`progressMilestones` = 现有 `statusTitle(.accepted/.pickedUp/.inTransit/.delivered)`，不新增 key；点亮数 ACCEPTED=1 / PICKED_UP=2 / IN_TRANSIT=3 / DELIVERED=4 / PENDING·CANCELLED=0；达点 `teal`、未达 `strip`，节点 10pt、标签 `t11`）。
  2. `nextStepCard`（仅当有下一步）：`nextStep` `t13/ink2` + **`hintText` 作为 `t22/ink` 大标题**（`先行前往… / 送达… / 今天 15:40 送达`）+ 发丝线 + 寄件人角色/姓名/副行（`senderRole`/`senderName`/`senderDetail`）。`PENDING/CANCELLED` 没有 nextStep 时 hint 仍留在状态卡，已送达不重复画同文。
  3. `detailsCard`：`AppKeyValueRow(glass:true)` 取件/送达/包裹（3 处）+ 有号时 `AppPlainButton` 玻璃软胶囊 `Call`（`AppGlyphView(.phone)` teal，无号不渲染）+ 发丝线 + 到付时 `AppKeyValueRow(glass:true)` 收现金（teal 金额）= 第 4 处。
  4. `advanceBlock`（仅当有下一步）：`forwardOnly` `t13/ink3` 居中 → **唯一** `AppButton(..., glass: true)` 推进按钮 → 不可用时下方 `advanceUnavailable`。`completeCard`（DELIVERED）：`AppGlassCard(.glass)` + soft 圆托 `.checkCircle`（`ok` 色）+ `jobComplete` `t22` + `completeMessage` `t13`。
- 失败横幅：保留 `errorMessage` 非空才渲染；改为玻璃槽 `glassSurface(.glass, radius: AppGlassRadius.field)` + danger 1.5pt 描边（`AppGlassControlMetrics.errorBorderWidth`）+ `AppGlyphView(.warning)` + `t15/ink`。
- **状态机/回调不变**：仍先 `OrderStateMachine.validate(from: job.status, to: target)`，失败走 `onInvalidAdvance()`；成功才 `onAdvance(target)`；`onCall(phone)` 仍只在有号时可达；`isActionAvailable` 决定按钮可用与禁用理由；无 next step（PENDING/CANCELLED）仍无推进按钮。`OrderProgressCopy` / `OrderProgressJob` / `OrderProgressSampleData` 未动。

### 结构/兼容约束
- T770 `testLegacyKeyValueRowCallSitesUntouched` 断言的 4 文件 `AppKeyValueRow(` 合计 **15 处不变**：TaskDetail 4（pickup/deliver/window/sender）+ OrderProgress 4（pickup/dropoff/parcel/collectCash）+ Orders 6 + Candidate 1。两页的 8 处全部 `glass: true`。
- T804 `testFormerTapSitesNowUsePlainButton`：CarryAvailable、OrderProgress 仍含 `AppPlainButton(`（且真正用于 `Change route` / 整卡 / `Call`）。
- 未改 `AppScreen`、`AppGlass*`、`AppColor/AppFont/AppSpacing/AppGlyph`、L10n、gate.sh、g14 白名单；无新 public View（新增 `CarryAvailableGlassScreen` / `TaskDetailGlassScreen` / `OrderProgressGlassScreen` 为 internal，供 T889 壳判定/非滚动快照）。

## 2. 快照（Tests/OnwayUIKitTests/__Snapshots__，全部 0.000% 黄像素）

**新增玻璃页基线 8 PNG + 8 env**（`Tests/OnwayUITests/T866CarryGlassPageSnapshotTests.swift`，渲染同壳 `…GlassScreen(scrolling: false)`；ScrollView 在 ImageRenderer 不布局，故仅省容器，页头/画布/内容/间距与真实页共用）：
| View | 基线 |
|---|---|
| `CarryAvailableView` | `CarryAvailableView_glassDefault(_dark)`、`CarryAvailableView_glassEmpty(_dark)` |
| `TaskDetailView` | `TaskDetailView_glassDefault(_dark)` |
| `OrderProgressView` | `OrderProgressView_glassInTransit(_dark)` |

**重录既有内容基线 9 PNG**（三张内容层视觉按新玻璃设计改变，尺寸不足的放大；stage 底改为 `AppGlassCanvas()`）：
- `CarryAvailableContent_default` / `_default_dark` / `_empty`（460/460/380）
- `TaskDetailContent_default` / `_default_dark` 高度 640→760；`TaskDetailContent_taken`（420）
- `OrderProgressContent_accepted` / `_inTransit` 高度 560→720；`OrderProgressContent_delivered` 520→600

**新增结构测试** `Tests/OnwayUITests/T866CarryGlassIntegrityTests.swift`（5 tests）：三页玻璃壳/token/AppGlyphView、所有 AppButton 都 glass:true 且 CarryAvailable/OrderProgress 保留 AppPlainButton、T770 4+4=8 预算、OrderProgress 单推进按钮+状态机预检、4 个 View 基线 light/dark 成对。
**定向验证**：`swift test --scratch-path /tmp/t866 --filter "T866CarryGlassIntegrityTests|T866CarryGlassPageSnapshotTests|CarryAvailableSnapshotTests|TaskDetailSnapshotTests|OrderProgressSnapshotTests"` → 全部通过（详见 PR 更新）。
Pillow 对 8 张新页 + 9 张重录内容基线逐张统计：**yellow = 0.000%**，色数 4,889–8,405，非空白真渲染。

## 3. 模拟器实测（真实 App；iPhone 17 Pro `T866-verify` / iOS 26.0；UDID 48E55CEA-A1FD-48BD-9A56-255B4026263B）

构建：本分支（合并前 UI 代码）`OnwayApp.debug.dylib` md5 `74d9e91cf27cc1ca3705fb0a7134e99d`，`-uitest-autologin 1`。
路径：Carry 首页 → 地图落点 origin/destination → Step1 Capacity（Medium/Four-wheel/20kg）→ Step2 Time 默认 → Step3 Review「Publish route」→ 首页悬浮「Matching orders」→ CarryAvailable；点第一张任务卡 → TaskDetail。
**OrderProgress 进入方式**：主干没有任何 UI 把 `.carryOrderProgress` 推入栈（全仓仅 `HomeView` destination switch）。在 worktree 内**临时**加 `-uitest-show-carry-progress` `onAppear { path = [.carryOrderProgress("GP-2614")] }` 钩子拍下真实 App 渲染；**拍完立即用会话备份还原 HomeView，diff 0 行，钩子不提交**（`git diff --name-only | grep HomeView` 为空）。

| 文件 | 内容 |
|---|---|
| `01-carry-available-light.png` | CarryAvailable 真实 App 浅色：画布/返回圆钮/单行 route/两张任务卡/底部系统 TabBar |
| `02-carry-available-dark.png` | 同上系统深色 |
| `03-task-detail-light.png` | TaskDetail 真实 App 浅色：GP-2614、价格卡、路线卡、货描/寄件人/备注卡、Accept job、note；无 TabBar |
| `04-task-detail-dark.png` | 同上系统深色 |
| `05-order-progress-light.png` | OrderProgress 真实 App 浅色：Active job / GP-2614、状态+4 节点、Next step+寄件人、详情+Call+Collect cash、forwardOnly+唯一按钮；无 TabBar（AX 树全字段可见） |
| `06-order-progress-dark.png` | 同上系统深色 |

额外实测：在 TaskDetail 点 Accept job（`GP-2614`）→ Mock 仓储返回 404 → 页面正确切到玻璃 `gone` 态（标题「This job is no longer available」+ Back to available jobs；T183 既有 mock 行为，不在本卡）。未改任何交互；返回按钮可点（`dismiss`）。
说明：设计板 29 的 state 文案/包裹摘要等在真实多语言下复用现有 key（`OrderProgressCopy.statusTitle`/`job.parcel`），与设计稿中文示意字面略有差异，按「不改文案/数据」保持现有 copy；TaskDetail 标题按旧口径用请求号 GP-2614，因为 catalog 没有「任务详情」key。

## 4. 验证（真实输出）

```bash
cd mobile_app
swift build --scratch-path /tmp/t866      # exit 0 — Build complete!
bash scripts/gate.sh                      # exit 0 — ✓ 全部门禁通过（T889 壳豁免后无缺基线，g14/l10n 等全绿）
swift test --scratch-path /tmp/t866       # 1003 passed；唯一 failure 为既有 T870 testBannerGlass（T890）
```
- 唯一红：`OnwayUIKitTests.T870GlassFeedbackSearchSnapshotTests.testBannerGlass`（AppBanner_glass_default 差 7%，与 T866 无关；Lead 已确认 T890 在修；我在干净主干 96e99ed detached worktree 复现同一组合失败，证实既有 flake，且单跑通过）。
- 本卡相关全部套件：`T866CarryGlassPageSnapshotTests`（8/8）、`T866CarryGlassIntegrityTests`（5/5）、`CarryAvailableSnapshotTests`（3/3）、`TaskDetailSnapshotTests`（10/10）、`OrderProgressSnapshotTests`（3/3）→ 全过 exit 0；`T770ReviewItemSubvalueTests` 与 `T804AppPlainButtonTests` 通过。
- 黄像素统计：8 新页 + 9 重录 = **0.000% yellow**。

## 5. 备注 / 边界
- 只改三张页面 + 本卡测试/快照/证据；未碰 T864/T865 的 CarryOrder*/HomeView 文件、未碰 L10n/gate/g14/UIKit。
- OrderProgress 在主干暂无 UI 入口，模拟器截图经临时钩子；合入后若需要稳定入口建议另卡接 HomeView 路由（本卡不允许改 HomeView）。
- 不合并 PR、不自行 approve；待 verify 释放后 T841/T849 可继续。
