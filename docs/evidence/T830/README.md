# T830 · Carrier 下单流程（Sender 同款三步）① 类型骨架

依据：`~/.dsh/evidence/T825/README.md`（T825/T826/T828/T829 修订版）+ `interaction-spec.md` + 设计帧
`{00-home,01-step1,02-step2,03-step3,04-result}-{light,dark}.png`。
本卡只落**共享类型骨架**（不渲染、不接线、不改任何既有 public 类型/签名）。

## 交付物

| 文件 | 说明 |
|---|---|
| `mobile_app/Sources/OnwayUI/Carry/CarryOrderDraft.swift`（新增） | 枚举 + `CarryOrderDraft` + 纯校验 + `CarryOrderCopy`（不 import SwiftUI） |
| `mobile_app/localization/pieces/carry.xcstrings` | **唯一编辑源**：新增 `carry.order.*` 共 **52 条**（en + zh-Hans） |
| `mobile_app/localization/Localizable.xcstrings` | 由 `merge-strings-pieces.py` 合并生成（616 keys，+52；diff 纯新增） |
| `mobile_app/Sources/OnwayUIKit/Resources/{en,zh-Hans}.lproj/Localizable.strings` | 由 `gen-strings.sh`（xcstringstool）生成的两份运行期表（各 +52 条 = +104 行；diff 纯新增） |
| `mobile_app/Tests/OnwayUITests/CarryOrderDraftTests.swift`（新增） | 21 条单测：默认值 / 四步校验 / 边界与错误 / 发布前置 / 文案逐条对设计帧 |
| `docs/evidence/T830/README.md` | 本文件 |

## 类型（建议结构逐项已覆盖）

```swift
public enum CarryOrderDispatchMode: String, CaseIterable, Hashable, Sendable { case pooled, charter }
public enum CarryOrderVehicleSize: String, CaseIterable, Hashable, Sendable { case small, medium, large, van }
public enum CarryOrderVehicleType: String, CaseIterable, Hashable, Sendable { case sedan, fourWheel, cargoVan, miniCargoVan, motorcycle }
public enum CarryOrderCapacityOption: Hashable, Sendable { case under1kg, kg5, kg20, custom(String) }

public struct CarryOrderDraft: Equatable, Sendable {
    // 主页
    public var origin: String; public var originPoint: GeoPoint?
    public var destination: String; public var destinationPoint: GeoPoint?
    public var dispatchMode: CarryOrderDispatchMode
    // Step 1 运力
    public var vehicleSize: CarryOrderVehicleSize?
    public var vehicleType: CarryOrderVehicleType?
    public var capacity: CarryOrderCapacityOption?
    public var parcelCount: Int
    public var note: String
    // Step 2 时间（复用既有 `SendTimeMode` .exact/.window；三字段 Optional，nil=未选）
    public var timeMode: SendTimeMode
    public var exact: Date?; public var earliest: Date?; public var latest: Date?
    // Step 3 核对（复用既有 `CarryRestrictionsDraft`）
    public var restrictions: CarryRestrictionsDraft
    public var offeredPriceRM: Int
}
```

- **复用不改**：`SendTimeMode`（`SendTimeView.swift`）、`CarryRestrictionsDraft` / `CarryRestriction`（`CarryRestrictionsView.swift`）、`GeoPoint`（`OnwayDomain/Primitives.swift`）。本文件零改动它们。
- **默认值 = 设计空态起点**：`dispatchMode = .pooled`、`vehicleSize/vehicleType/capacity = nil`、`parcelCount = 1`、
  `note = ""`、`timeMode = .exact`、`exact/earliest/latest = nil`（不用默认时刻冒充已选）、
  `restrictions = CarryRestrictionsDraft(selected: [.noLimit])`（「不限制」，与 T824 页面默认同口径）、
  `offeredPriceRM = 20`（设计帧 RM 20；`CarryOrderDraft.recommendedOfferedPriceRM`）。
- 枚举展示名：`titleKey` / `title`；`CarryOrderVehicleSize` 另有 `shortTitleKey` / `shortTitle`（圆 chip 大字 小/中/大/厢 vs 小字 小型/中型/大型/厢货）。
- `CarryOrderCapacityOption.presets = [.under1kg, .kg5, .kg20]`（设计帧胶囊顺序，追加「自定义」）。
- `custom(String)` 保留**原文**（`customInput` 不 trim）；`customKilograms: Double?` 只在 trim 后能解析为**有限正数**时返回值，
  `isValid` 据此判定；`summaryText`：预设回 `title`，合法自定义回显 trim 后输入（不自行拼 kg 后缀）。

## 校验（纯函数，interaction-spec §3 / §4 镜像）

| 步 | 计算属性 | 规则 | 置灰/错误 key |
|---|---|---|---|
| 主页 | `isHomeValid` / `homeBlocker` | `originPoint != nil && destinationPoint != nil`（只认落点，不认手打文本） | `carry.order.home.hint` =「设置好路线与运力后即可发布」 |
| Step 1 | `isCapacitySelectionComplete` | `vehicleSize/vehicleType/capacity` 三者非 nil | — |
| Step 1 | `capacityFieldError` | 仅 `.custom` 且不是有限正数（空/非数字/≤0/NaN/∞）→ `.capacityMustBePositive`；预设档恒合法 | `carry.order.capacity.mustBePositive` =「容量必须大于 0」 |
| Step 1 | `noteFieldError` | trim 后 `count > 500` → `.noteTooLong`（与 `AppNoteSheet.maxLength = 500` 同口径） | `carry.order.note.tooLong` =「备注太长（最多 500 字）」 |
| Step 1 | `isParcelCountValid` | `parcelCount >= 1`（stepper 下限；防御性纳入） | — |
| Step 1 | `isCapacityStepValid` / `capacityBlocker` | 三必选齐 + 容量合法 + 备注不超长 + 件数合法 | `carry.order.capacity.hint` =「请填写车型与可载容量后继续」 |
| Step 2 | `isTimeFilled` | `.exact` 只看 `exact != nil`；`.window` 只看 `earliest != nil && latest != nil`（互斥，非当前模式字段不参与） | — |
| Step 2 | `timeFieldError` | `.window` 且两时刻都已选且 `latest <= earliest` → `.latestBeforeEarliest`（严格 `>` 才合法） | `carry.order.time.latestBeforeEarliest` =「最晚时间不能早于最早时间」 |
| Step 2 | `isTimeStepValid` / `timeBlocker` | 当前模式已填 + 无时间顺序错误 | `carry.order.time.hint` =「请选择出发时间后继续」 |
| Step 3 | `isReadyToPublish` / `publishBlocker` | `isHomeValid && isCapacityStepValid && isTimeStepValid`（前置全过；收益/限制选择不拦） | `carry.order.review.hint` =「请返回检查未填的信息」 |

- `CarryOrderBlocker`（`homeRouteIncomplete` / `capacityIncomplete` / `timeIncomplete` / `prerequisitesIncomplete`）只给 `messageKey`；
  `CarryOrderFieldError`（`capacityMustBePositive` / `noteTooLong` / `latestBeforeEarliest`）只给 `messageKey`；均纯、不碰本地化。
- 「点过按钮才露错误」的 `hasAttemptedNext` 及错误留在字段下的呈现由**页面层**持有（同 Sender 口径），本骨架只回答状态与 key。

## 文案（L10n，不硬编码）

- 新增 52 条 `carry.order.*`（en + zh-Hans，`state: translated`），全部通过 `L10n.text(...)` 访问；
  中文逐字按设计帧 / interaction-spec（单测 `testChineseCopyMatchesDesignFrames` 从合并后 catalog 读 zh-Hans 逐条断言）。
- 新增范围：步骤标题/副标（「运力 / 第 1 步，共 3 步」「时间 / 第 2 步，共 3 步」「核对 / 第 3 步，共 3 步」；**未用**旧多步流程的
  `carry.time.subtitle`「第 4 步，共 5 步」）、发车方式/选项（拼车/专车）、Step 1 标签与选项（车型圆 chip 大小字、车辆类型 5 项、
  可载容量 4 项）、件数 ±、备注占位/超长、三类行内错误、四句置灰说明、下一步/继续/发布路线/发布中…/发布失败、
  Step 3 行标签（路线详情/可带限制/出发时间/推荐收益）、悬浮卡标题「正在匹配订单」。
- **复用既有 key（不新增）**：`carry.time.mode.exact`（出发预约时间）、`carry.time.mode.window`（出发时间段）、
  `send.time.date` / `send.time.earliest` / `send.time.latest`（日期/最早/最晚）。
- 生成链：`localization/pieces/carry.xcstrings`（唯一编辑源）→ `python3 scripts/merge-strings-pieces.py` →
  `localization/Localizable.xcstrings`（616 keys）→ `./scripts/gen-strings.sh` → 两个 `.strings`。未手改生成物。

## 验证（本机实测）

- `swift build` → **exit 0 / Build complete**。
- `swift test --filter CarryOrderDraftTests` → **21 tests / 0 failures**。
- `swift test` 全量 → **909 tests / 0 failures**（Data 77 / Domain 118 / Integration 9 / UIKit 235 / UITests 470）；
  **0 快照失配**（本卡无视图变更）。原 888 → +21。
- `bash scripts/gate.sh` → **exit 0 全部门禁通过**（含 G-25 原生文案 key 引用、G-26 分片合并与 `.strings` 同步、G-27 l10n 基线）。
  唯一提示：`有 59 个新 key 尚未进基线（不失败）` = 本卡 52 条 `carry.order.*` + 主干已有的 7 条（T804 时即存在的非失败提示）；
  未改 `keys-baseline.txt`（不在本卡 allowed_files，基线更新由发布流程统一做）。
- diff 性质：catalog / piece 各 +832 行、0 删除；两份 `.strings` 各 +104 行、0 删除（合并/生成确定性，重复运行稳定）。
- 未触碰：`lint-g14-native-controls.py`、白名单、任何既有 `Send*`/`Carry*` 旧类型与页面、`Package.swift`、`scripts/*`。

## 后续卡可直接用的 API 速查

- 页面状态：`@State var draft = CarryOrderDraft()`（或父级持有 @Binding 传给 4 页）。
- 按钮：`disabled(draft.<step>Blocker != nil)`；说明句：`L10n.text(blocker.messageKey)` 或 `CarryOrderCopy.<hint>`。
- 行内错误：`draft.capacityFieldError` / `draft.noteFieldError` / `draft.timeFieldError`，有值时 `L10n.text(error.messageKey)`；
  是否展示由「点过按钮」标志控制。
- 枚举展示：`CarryOrderDispatchMode.title`、`CarryOrderVehicleSize.shortTitle/title`、`CarryOrderVehicleType.title`、
  `CarryOrderCapacityOption.title/summaryText`。
- 4 页固定文案：`CarryOrderCopy.step1Title/step1Subtitle/step1Caption/vehicleSizeLabel/vehicleTypeLabel/capacityLabel/parcelCountLabel/notePlaceholder/next/capacityHint/...`。
