# Onway 组件库规格 COMPONENTS v1.0

| 项 | 值 |
|---|---|
| 版本 | **v1.0 定稿** |
| 作者 | Lead 设计 |
| 日期 | 2026-12-08 |
| 状态 | **冻结**。组件代码实现的唯一依据 |
| 平台 | iOS 16+ / SwiftUI（W5） |
| 落地模块 | `OnwayUIKit`（W16） |
| 上游依据 | `DESIGN-SYSTEM.md` v1.0（token / 9 档字号 / 12 原生组件 / 状态胶囊）、W4（状态机）、W5（框架）、W9（iOS 字号）、W16（组件架构） |
| 本文件效力 | 组件的**视觉与行为**以本文件为准；token 数值以 `DESIGN-SYSTEM.md` 为准 |

---

## 0. 这份文件解决什么问题

用户的原话是：**「先搭建一个框架，大家只用在框架里面修改就行，而不是每一个模块都重新组建一套 UI」**。

`DESIGN-SYSTEM.md` 定的 12 个组件是**原生控件映射**（Button / TextField / List / alert），是 Layer 1。但截图里真正被反复使用的是**业务组件**——候选卡、订单卡、车辆规格卡。这些此前没有定义，后果就是同一个候选卡在 F-04 画一次、F-05 再画一次，圆角不同、间距不同、状态胶囊颜色不同。

本文件补齐 Layer 2，并给出**每条规格都可被代码与快照直接引用**的格式。

### 0.1 三层与依赖方向（引用 W16）

```
Layer 2  业务组件       CandidateCard / OrderCard / VehicleSpecCard / ...
          ↓ 只允许下层引用上层，禁止反向
Layer 1  基础原语       AppButton / AppTextField / CardContainer / ...
          ↓
Layer 0  设计 token     Color / Font / Spacing / Radius（DESIGN-SYSTEM.md）
```

**铁律**：业务组件不得用「候选卡」「订单」这类词定义原语；原语不知道什么叫订单。

### 0.2 命名与文件

| 层 | 目录 | 命名 |
|---|---|---|
| token | `OnwayUIKit/Tokens/` | `Color+Tokens.swift`、`Font+Tokens.swift` |
| 原语 | `OnwayUIKit/Primitives/` | `App*` 前缀（`AppButton`、`AppTextField`） |
| 业务 | `OnwayUIKit/Components/` | 语义名，无 `App` 前缀（`CandidateCard`） |

---

## 1. 通用规格（所有组件共同遵守）

这一节的内容适用于下面**全部 19 个组件规格**中的每一个，后面各组件不再重复。

### 1.0 数量口径说明（与 W16 对账）

W16 §5.1 列了 **10 个基础原语**，其中 `AppAlert / AppSheet` 合并在同一行。本文档把它们**拆成两节独立规格**，因为它们的行为差异是实质性的：

| | AppAlert | AppSheet |
|---|---|---|
| 形态 | 系统 alert，居中，不可下拉 | 底部抽屉，可下拉，有 detent |
| 标题字号 | 系统提供 | `.title2` 自绘 |
| 关闭方式 | 仅按钮 | 按钮 + 下拉 + 关闭 X |
| AX3 处理 | 系统自动 | 需 `medium → large` 切换 |

所以小节数是 **11（原语）+ 8（业务）= 19 节**，对应 W16 的 **18 个逻辑组件**（`AppAlert / AppSheet` 算 1 个）。**实现对账以逻辑组件 18 个为准**，规格分节更细只是因为两者代码路径不同。

### 1.1 五态定义

| 态 | 含义 | 是否每个组件都需要 |
|---|---|---|
| `default` | 正常可交互 / 正常展示数据 | **必需** |
| `loading` | 数据未到或操作进行中 | 视组件，见各组件说明 |
| `disabled` | 不可交互（无权限 / 前置未满足） | 视组件 |
| `error` | 数据获取失败 / 校验失败 | 视组件 |
| `empty` | 无数据 | 仅列表类与容器类 |

不适用的态**必须写 N/A 并给理由**，不允许留空——留空意味着实现时自己发挥。

### 1.2 布局与字号铁律（来自 DESIGN-SYSTEM §3）

- **禁止 `.frame(height:)` 装文字。** 所有含文字的容器由内容撑开，纵向用 `.padding`。
- 主标题、按钮文字、状态文字**绝不截断**。允许 `lineLimit(1)` 的只有：卡片副标题、地址副文案、时间戳。
- 多行文字用 `.fixedSize(horizontal: false, vertical: true)`。
- 图标与随字号变化的固定尺寸用 `@ScaledMetric`。

### 1.3 Token 引用规则

- 颜色**只写 token 名**，不写 hex。
- 字号**只写 SwiftUI 语义样式**，不写 pt 数值。
- 间距**只写 token 名**，不写裸数字。

后文所有「token」列都遵循此规则。可用的 token 全集见 `DESIGN-SYSTEM.md` §1（13 色）、§2（9 档字号）、§4.1（4pt 网格）、§4.2（圆角）。

### 1.4 深色处理统一规则

- **同一份实现，不写第二套样式。** 颜色走 asset catalog 的 light/dark 双值或 `Color` 语义资源。
- 深色下 `onPrimary` 必须是深色文字（`DESIGN-SYSTEM` §1.3，白字在 `#2DD4BF` 上仅 1.86:1）。
- 深色卡片底 `surface`，页面底 `background`，不用纯黑。

### 1.5 AX3 大字号统一行为

| 场景 | AX3 及以上的处理 |
|---|---|
| 横向多栏（如「标签 + 值」左右排） | 改为上下排布（`dynamicTypeSize >= .accessibility1`） |
| 卡片内「左信息 + 右金额」 | 金额移到底部独立一行，不压主信息 |
| 横向 chip 组 | 允许换行，不横向滚动、不截断 |
| 按钮并排（两个按钮一行） | 改为纵向堆叠 |
| 状态胶囊 | 随字号增长，不与相邻文字重叠 |

### 1.6 无障碍统一规则

- 图标必须 `accessibilityLabel` 或 `accessibilityHidden(true)`。
- 卡片作为整体可点时，用 `.accessibilityElement(children: .combine)` 合并朗读。
- 禁用态除颜色外必须有非颜色提示（如文字说明或不显示）。
- 状态不得只靠颜色，必须配文字（`DESIGN-SYSTEM` §6.4）。

### 1.7 硬编码门禁（对应 W16 §7）

| 编号 | 检查 |
|---|---|
| G-13 | `OnwayUI/Screens/` 不得出现 `Color(` / `Font.system(size:` / 裸数值间距 |
| G-14 | 页面不得直接 `Button(...)`，必须用 `AppButton` |
| G-15 | 每个业务组件必须有 snapshot 基线 |

---

## 2. 基础原语 Layer 1（10 个）

---

### 2.1 AppButton

**1. 用途与出现场景**

全 App 唯一的按钮实现。六种 style 覆盖：主操作、次操作、文字操作、淡底强调、实心破坏、文字破坏。

出现页面：A2 `Create account`、A3 `Sign in`、B4 `Submit`、B5 `Back`/`Confirm carrier`、B10 `Confirm`/`Keep it`、C5 `Accept`、C8 状态推进、O1 列表项 `Cancel`、D1 `Log out`。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `title` | `String` | 按钮文案 |
| `style` | `AppButton.Style` | `.primary` / `.secondary` / `.text` / `.tinted` / `.danger` / `.destructive` |
| `state` | `AppButtonState` | `.default` / `.loading` / `.disabled` |
| `icon` | `String?` | SF Symbol 名，可选前置图标 |
| `action` | `() -> Void` | 点击回调 |

> **禁止**接受 `Color`、`Font`、`CGFloat` 参数。样式由 `style` 决定，调用方无权改外观。

**3. 结构层次**

```
HStack(spacing: Spacing.sm)
 ├─ [optional] Image(systemName: icon)     ← .body 尺寸
 └─ Text(title)                             ← .headline 语义样式
```

整体：`.padding(.vertical, Spacing.sm)` + `.padding(.horizontal, Spacing.md)` + 圆角 `Radius.button`。

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 系统 `.buttonStyle` 自带按压反馈 |
| `loading` | `ProgressView` 替换 title 位置；**必须 `.disabled(true)`** |
| `disabled` | `.disabled(true)` + `textDisabled` 前景 + `primaryContainer` 降饱和底；必须同时有非颜色提示（如副文案） |
| `error` | **N/A**。按钮本身不持错误态，错误由字段/行内提示承担 |
| `empty` | **N/A**。按钮无需 empty |

**5. Token 引用**

| 元素 | token |
|---|---|
| primary 底 / 前景 | `primaryActionFill` / `primaryActionLabel` |
| secondary 描边 / 前景 | `primary` / `primary` |
| text 前景 | `primary` |
| tinted 底 / 前景 | `primaryContainer` / `primary` |
| danger 底 / 前景 | `danger` / `onPrimary` |
| destructive 前景 | `danger`（无底红字） |
| 禁用前景 | `textDisabled` |
| 字号 | `.headline` |
| 图标间距 | `Spacing.sm` |
| 内边距 | `Spacing.sm`(纵) / `Spacing.md`(横) |
| 圆角 | `Radius.button` |
| 最小触控 | 48 × 48 pt（HIG 底线 44，本项目 48） |

**6. 深色处理**

primary 深色下底 `primary`(深色值) + 字 `onPrimary`(深色值，即深色文字)。**不得沿用浅色白字**。secondary 描边用 `outline` 深色值。

**7. AX3 大字号行为**

- 文字允许换行（`.fixedSize(horizontal: false, vertical: true)`），按钮随之增高。
- **两个按钮并排时必须改为纵向堆叠**（如 B5 `Back` + `Confirm carrier`）。
- 不得截断按钮文字。

**8. Snapshot 基线清单**

| 基线 | 组合 |
|---|---|
| `AppButton_primary_default` | 浅色 |
| `AppButton_primary_loading` | 浅色 |
| `AppButton_primary_disabled` | 浅色 |
| `AppButton_secondary_default` | 浅色 |
| `AppButton_danger_default` | 浅色 |
| `AppButton_destructive_default` | 浅色（无底红字） |
| `AppButton_tinted_default` | 浅色（淡青底） |
| `AppButton_primary_default_dark` | 深色 |
| `AppButton_primary_default_ax3` | 浅色 + AX3 |

---

### 2.2 AppTextField

**1. 用途与出现场景**

带标签、单位后缀、行内错误的文本输入。覆盖普通文本、密码、数字（重量/尺寸）。

出现页面：A2（邮箱、密码、显示名）、A3（邮箱、密码）、B1（重量、长宽高）、B2/B3（地址搜索）、C2（容量）、D2（姓名、电话）。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `label` | `String` | 字段标签，**始终可见** |
| `text` | `Binding<String>` | 值 |
| `kind` | `AppTextFieldKind` | `.plain` / `.secure` / `.decimal` |
| `unit` | `String?` | 单位后缀（`kg` / `cm`） |
| `errorMessage` | `String?` | 非 nil 即进入 error 态 |
| `isEnabled` | `Bool` | 默认 true |

**3. 结构层次**

```
VStack(alignment: .leading, spacing: Spacing.xs)
 ├─ Text(label)                              ← .subheadline, textSecondary
 ├─ HStack
 │   ├─ TextField / SecureField              ← .body
 │   └─ [optional] Text(unit)                ← .caption1, textSecondary
 └─ [optional] HStack
     ├─ Image(systemName: "exclamationmark.circle")
     └─ Text(errorMessage)                   ← .caption1, danger
```

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 描边 `outline` |
| `loading` | **N/A**。字段自身不加载；提交中的只读由上层 `AppButton` 的 loading 承担 |
| `disabled` | `.disabled(true)` + 底 `background` + 字 `textDisabled`；标签仍可见（HIG：标签始终可见） |
| `error` | 描边 `danger` + 下方行内错误；**已填内容必须保留** |
| `empty` | **N/A**。空值是 `default` 的一种内容状态，不是组件态 |

**5. Token 引用**

| 元素 | token |
|---|---|
| 标签 | `.subheadline` + `textSecondary` |
| 输入文字 | `.body` + `textPrimary` |
| 单位后缀 | `.caption1` + `textSecondary` |
| 描边默认 / 错误 | `outline` / `danger` |
| 错误文字 | `.caption1` + `danger` |
| 占位符 | `textDisabled` |
| 内边距 | `Spacing.sm` |
| 圆角 | `Radius.input` |

**6. 深色处理**

描边 `outline`(深) → 接近 `#3A3A3C`；错误描边 `danger`(深)。输入文字 `textPrimary`(深)。禁用底用 `surface` 而非 `background`，避免与页面底糊在一起。

**7. AX3 大字号行为**

- 标签与输入框本来上下排，天然兼容。
- 单位后缀在 AX3 下**移到输入框下方独立一行**，不挤在框内（否则输入区被压到不可用）。
- 错误文字允许换行。

**8. Snapshot 基线清单**

| 基线 | 组合 |
|---|---|
| `AppTextField_default` | 浅色 |
| `AppTextField_error` | 浅色，含错误文案 |
| `AppTextField_disabled` | 浅色 |
| `AppTextField_withUnit` | 浅色，`2.5 kg` |
| `AppTextField_secure` | 浅色 |
| `AppTextField_default_dark` | 深色 |
| `AppTextField_default_ax3` | 浅色 + AX3 |
| `AppTextField_error_ax3` | 浅色 + AX3 |

---

### 2.3 AppPicker

**1. 用途与出现场景**

下拉/选择器。覆盖枚举选择与日期时间选择。

出现页面：C2 运输方式（Motorcycle/Car/Small/4-Wheel/Mini Van/Van/Medium/Large/Iveco/Micro Cargo/Light Cargo）、C3 货物限制、A2/A3 无、B3 时间窗（走 AppDatePicker）。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `label` | `String` | 字段标签 |
| `selection` | `Binding<T: Hashable>` | 选中值 |
| `options` | `[AppPickerOption<T>]` | `label` + `value` |
| `style` | `AppPickerStyle` | `.menu`（≤5 项）/ `.navigationLink`（>5 项） |
| `errorMessage` | `String?` | — |

**3. 结构层次**

`.menu` 用 `Picker` + `.pickerStyle(.menu)`；`.navigationLink` 用 `Picker` + `.navigationLink` 进子页。标签在上，选择器在下一行，右侧 `chevron.up.chevron.down` 指示。

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 显示当前选中值 |
| `loading` | 选项异步加载时显示 `ProgressView` + 占位文字 |
| `disabled` | `.disabled(true)` + `textDisabled` |
| `error` | 描边 `danger` + 行内提示 |
| `empty` | **N/A**。选项为空是数据问题，按 `loading` 结束后的 `disabled` + 说明处理 |

**5. Token 引用**

同 `AppTextField`：标签 `.subheadline`/`textSecondary`，值 `.body`/`textPrimary`，描边 `outline`，圆角 `Radius.input`，内边距 `Spacing.sm`。

**6. 深色处理**

同 `AppTextField`。菜单弹层跟随系统 `surface`，不自定义。

**7. AX3 大字号行为**

- 选中值允许换行，选择器行高由内容决定。
- `.menu` 弹层在 AX3 下系统会自动放大，不干预。

**8. Snapshot 基线清单**

`AppPicker_default` / `_disabled` / `_error` / `_default_dark` / `_default_ax3`

---

### 2.4 AppToggle

**1. 用途与出现场景**

布尔开关。出现页面：C3「不限制」互斥项、D1/D2 偏好项。

**2. API 输入**

| 参数 | 类型 |
|---|---|
| `label` | `String` |
| `isOn` | `Binding<Bool>` |
| `isEnabled` | `Bool` |

**3. 结构层次**

`Toggle(label, isOn:)` + `.toggleStyle(.switch)`，标签在左、开关在右。

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 系统开关 |
| `loading` | **N/A**。开关无异步操作，写操作由上层按钮承担 |
| `disabled` | `.disabled(true)` |
| `error` | **N/A**。布尔值不存在校验失败 |
| `empty` | **N/A** |

**5. Token 引用**

标签 `.body`/`textPrimary`；开启色 `primary`（`.tint(.primary)`）。开关本体不自定义尺寸。

**6. 深色处理**

`.tint(.primary)` 自动取深色值。开关底跟随系统。

**7. AX3 大字号行为**

标签换行，开关保持在右侧垂直居中。AX3 下若标签过长导致挤压，改为**上下排布**（标签在上、开关在下）。

**8. Snapshot 基线清单**

`AppToggle_on` / `_off` / `_disabled` / `_on_dark` / `_on_ax3`

---

### 2.5 AppDatePicker

**1. 用途与出现场景**

日期与时间选择。出现页面：B3 期望时间窗（`Today`/`Tomorrow`/`Jun 29`/`Jun 30`/`More` × `Now`/`Anytime`/`All day`/`Afternoon`/`Evening`，见 p118）、C1 出行时间。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `label` | `String` | — |
| `selection` | `Binding<Date>` | — |
| `mode` | `AppDatePickerMode` | `.date` / `.time` / `.dateTime` |
| `range` | `ClosedRange<Date>?` | 允许范围（不得选过去时间） |
| `errorMessage` | `String?` | — |

**3. 结构层次**

`DatePicker` + `.compact`（时间窗）或 `.graphical`（整页选日期）。标签在上。

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 显示当前值，`12 Dec 2026, 14:30` 格式 |
| `loading` | **N/A**。选择器无异步 |
| `disabled` | `.disabled(true)` |
| `error` | 过去时间 / 超出范围 → 描边 `danger` + 行内「时间不能早于现在」 |
| `empty` | **N/A**。必须有值才有意义，未选时显示占位「Select time」 |

**5. Token 引用**

标签 `.subheadline`/`textSecondary`；值 `.body`/`textPrimary` + `monospacedDigit()`；错误 `.caption1`/`danger`；描边 `outline`/`danger`；圆角 `Radius.input`。

**6. 深色处理**

系统选择器自带深色。不自绘日历。

**7. AX3 大字号行为**

`.graphical` 在 AX3 下系统自动放大；`.compact` 弹出层跟随。标签换行。

**8. Snapshot 基线清单**

`AppDatePicker_dateTime` / `_error` / `_disabled` / `_dateTime_dark` / `_dateTime_ax3`

---

### 2.6 CardContainer

**1. 用途与出现场景**

所有卡片的外壳。出现页面：B5 候选卡、O1 订单卡、C5 任务详情、B9 订单详情、C8 任务进度、B11 时间线容器。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `content` | `@ViewBuilder` | 内容 |
| `padding` | `CardPadding` | `.standard`(16) / `.compact`(12) |
| `isInteractive` | `Bool` | 是否可点（影响按压反馈与无障碍） |

**3. 结构层次**

```
content
  .padding(padding)
  .background(Color.surface)
  .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
```

可选描边 `outline` 1pt（仅当卡片底色与页面底色接近时用）。

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 底 `surface`，圆角 `Radius.card` |
| `loading` | **N/A**。加载中由内部骨架屏承担，容器本身不变 |
| `disabled` | **N/A**。容器无交互态，可点性由 `isInteractive` 表达 |
| `error` | **N/A**。错误由内容区显示，容器不变 |
| `empty` | **N/A**。空态用 `EmptyStateView` 替换整个容器 |

**5. Token 引用**

底 `surface`；描边 `outline`；内边距 `Spacing.md`(standard) / `Spacing.sm`(compact)；圆角 `Radius.card`。

**6. 深色处理**

底 `surface`(深) = `#1C1C1E`。描边 `outline`(深)。深色下卡片与页面底对比度低，**靠内边距与文字层级区分，不靠阴影**（iOS 深色不用阴影）。

**7. AX3 大字号行为**

内边距不随字号变（间距是固定的 4pt 网格）；高度由内容撑开。

**8. Snapshot 基线清单**

`CardContainer_standard` / `_compact` / `_standard_dark` / `_standard_ax3`

---

### 2.7 AppList

**1. 用途与出现场景**

所有列表页。出现页面：O1 订单列表、B5 候选列表、C4 可接任务列表、D1 菜单项。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `items` | `[T]` | 数据 |
| `row` | `(T) -> some View` | 行内容 |
| `state` | `AppListState` | `.default` / `.loading` / `.empty` / `.error` |
| `onRefresh` | `(() async -> Void)?` | 下拉刷新 |

**3. 结构层次**

`List` + `.listStyle(.insetGrouped)` + `.listRowSeparator(.hidden)`（卡片列表用 separator 会割裂视觉）。行间距 `Spacing.sm`。

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 渲染 rows |
| `loading` | **骨架屏**（5 条卡片轮廓），**不是居中转圈** |
| `disabled` | **N/A**。列表无禁用态 |
| `error` | 列表区故障 + `Retry`；**已加载内容不丢** |
| `empty` | 交给 `EmptyStateView`，且**与 error 视觉必须不同** |

**5. Token 引用**

行间距 `Spacing.sm`；页面左右边距 `Spacing.md`；骨架屏用 `outline` 色块。

**6. 深色处理**

`List` 系统样式自带。骨架屏色块用 `outline`(深)，不用浅色值。

**7. AX3 大字号行为**

行高随内容撑开；`.insetGrouped` 在 AX3 下系统自动调整。**禁止固定 `rowHeight`。**

**8. Snapshot 基线清单**

`AppList_default` / `_loading_skeleton` / `_empty` / `_error` / `_default_dark` / `_default_ax3`

---

### 2.8 AppAlert

**1. 用途与出现场景**

二次确认与破坏性操作确认。出现页面：B10 取消确认（`Confirm` / `Keep it`）、C5 接受确认、D1 登出确认。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `title` | `String` | — |
| `message` | `String` | 必须说明后果 |
| `confirmTitle` | `String` | — |
| `isDestructive` | `Bool` | 破坏性按钮用 `danger` |
| `onConfirm` | `() -> Void` | — |

**3. 结构层次**

`.alert(title, isPresented:)` + 两个按钮。**用系统 `.alert`，不自绘对话框。**

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 系统 alert |
| `loading` | 确认后 alert **保持打开**并显示 `ProgressView`，禁用两个按钮（状态不确定时不许退出——沿用 STATE-MATRIX B10 要求） |
| `disabled` | 确认按钮 `.disabled(true)` |
| `error` | alert 内行内错误文字 + 重试 |
| `empty` | **N/A** |

**5. Token 引用**

破坏性按钮色 `danger`；其余由系统 alert 决定，不自绘。标题 `.headline`、正文 `.body` 由系统提供。

**6. 深色处理**

系统 alert 自动适配深色。不自绘背景。

**7. AX3 大字号行为**

系统 alert 在 AX3 下自动换行并撑高。**不限制 message 行数。**

**8. Snapshot 基线清单**

`AppAlert_default` / `_destructive` / `_loading` / `_default_dark` / `_default_ax3`

---

### 2.9 AppSheet

**1. 用途与出现场景**

底部抽屉与全屏模态。出现页面：B10 取消确认（若用 sheet 形态）、B3 时间窗选择（p118 的 `Schedule pickup` 抽屉）、C3 货物限制多选。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `title` | `String` | 抽屉标题 |
| `detents` | `Set<PresentationDetent>` | `.medium` / `.large` |
| `isDismissible` | `Bool` | loading 时置 false |
| `content` | `@ViewBuilder` | — |

**3. 结构层次**

`.sheet` + `.presentationDetents`。内部结构：
```
VStack(spacing: Spacing.md)
 ├─ HStack { Text(title).font(.title2); Spacer(); CloseButton }
 └─ content
```
标题与关闭 X 见 p118 的 `Schedule pickup` 头部。

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 可下拉关闭 |
| `loading` | **禁用关闭**（`interactiveDismissDisabled(true)`）；内容区显示 loading |
| `disabled` | 关闭按钮仍可用（不许把用户关在里面） |
| `error` | 抽屉内行内错误 + 重试，**抽屉不关** |
| `empty` | **N/A** |

**5. Token 引用**

标题 `.title2`/`textPrimary`；关闭图标 `xmark` + `textSecondary`；内容间距 `Spacing.md`；圆角由系统 sheet 提供。

**6. 深色处理**

系统 sheet 自带。内部底色用 `background`。

**7. AX3 大字号行为**

- `.medium` detent 在 AX3 下内容可能装不下 → **自动切 `.large`**。
- 标题允许换行，关闭按钮固定右上。

**8. Snapshot 基线清单**

`AppSheet_medium` / `_loading_nondismissible` / `_error` / `_medium_dark` / `_medium_ax3`

---

### 2.10 LoadingIndicator

**1. 用途与出现场景**

通用加载指示。出现页面：任何列表首屏、按钮内 loading、页面级加载。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `style` | `LoadingStyle` | `.inline`(按钮内) / `.centered`(页面中央) / `.skeleton`(列表骨架) |
| `label` | `String?` | 辅助说明，如「仍在加载…」 |

**3. 结构层次**

`.inline`/`.centered` 用 `ProgressView()`；`.skeleton` 用自绘色块 + 微光动画。

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 转圈或骨架屏 |
| `loading` | **N/A**。本组件本身就是 loading 态 |
| `disabled` | **N/A** |
| `error` | **N/A**。超时后由上层切 error 视图 |
| `empty` | **N/A** |

> 本组件的五态中四个为 N/A，因为它的存在意义就是表达 loading。这是 N/A 的正当理由，不是偷懒。

**5. Token 引用**

转圈 `primary`（`.tint(.primary)`）；骨架色块 `outline`；辅助文字 `.caption1`/`textSecondary`。

**6. 深色处理**

`.tint(.primary)` 自动取深色值；骨架色块用 `outline`(深)。

**7. AX3 大字号行为**

`ProgressView` 尺寸系统固定，不随字号；辅助文字换行。

**8. Snapshot 基线清单**

`LoadingIndicator_centered` / `_inline` / `_skeleton` / `_centered_dark`

---

### 2.11 AppToast

**1. 用途与出现场景**

短暂成功提示。**只用于成功，不用于字段错误**（字段错误必须行内）。

出现页面：C8 状态推进成功的轻提示、B4 提交成功后的过渡提示。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `message` | `String` | 文案 |
| `tone` | `ToastTone` | `.success` / `.info` |
| `duration` | `TimeInterval` | 默认 2.0s |

**3. 结构层次**

```
HStack(spacing: Spacing.sm)
 ├─ Image(systemName: "checkmark.circle")
 └─ Text(message)
```
底 `surface` + 圆角 + 出现在安全区上方 `Spacing.md` 处。

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 显示 2s 后自动消失 |
| `loading` | **N/A**。Toast 是终态提示，不做 loading |
| `disabled` | **N/A**。Toast 不可交互 |
| `error` | **N/A**。错误不走 Toast（铁律） |
| `empty` | **N/A** |

**5. Token 引用**

成功图标 `success`；信息图标 `info`；文字 `.subheadline`/`textPrimary`；底 `surface`；间距 `Spacing.sm`。

**6. 深色处理**

底 `surface`(深)，文字 `textPrimary`(深)。不用毛玻璃——`accessibilityReduceTransparency` 时会失效。

**7. AX3 大字号行为**

文字换行，Toast 高度撑开，最大宽度限制为屏幕宽减去两边 `Spacing.md`。

**8. Snapshot 基线清单**

`AppToast_success` / `_info` / `_success_dark` / `_success_ax3`

---

## 3. 业务组件 Layer 2（8 个）

---

### 3.1 StatusChip

**1. 用途与出现场景**

六值状态胶囊 + `hasCandidates` 派生标记。出现在：O1 订单卡、B9 订单详情、C8 任务进度、B11 时间线。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `status` | `OrderStatus` | **Domain 枚举，6 值**，不接受 String |
| `hasCandidates` | `Bool` | 默认 false；仅当 `status == .pending` 时有效 |

```swift
enum OrderStatus: String, Codable {
    case pending, accepted, pickedUp, inTransit, delivered, cancelled
}
```

> **不接受 String**，也不接受 `Matched`。`Matched` 不是状态（W4）。

**3. 结构层次**

```
HStack(spacing: Spacing.xs)
 ├─ Text(label)                              ← .caption1
 │    .padding(.vertical, 4).padding(.horizontal, Spacing.sm)
 │    .background(Capsule().fill(pillBackground))
 └─ [if hasCandidates] HStack(spacing: Spacing.xs)
      ├─ Circle().frame(dotSize)             ← @ScaledMetric(relativeTo: .caption1) 基准 12
      └─ Text("New matches")                 ← .caption1 + info
```

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 按 6 值取色 + 文字 |
| `loading` | **N/A**。状态是已提交事实，没有「加载中的状态」 |
| `disabled` | **N/A**。纯展示，不可交互 |
| `error` | **N/A**。状态本身不是错误 |
| `empty` | **N/A**。状态必有值 |

> 全 5 态里 4 个 N/A——因为它是**纯展示组件**。这正是它必须固定下来的原因：任何页面都不该自己发挥状态长什么样。

**5. Token 引用**

| 状态 | 底色 | 文字色 | 文字 |
|---|---|---|---|
| `pending` | 见 DESIGN-SYSTEM §6.1 | 同左 | `Pending` |
| `accepted` | 同 | 同 | `Accepted` |
| `pickedUp` | 同 | 同 | `Picked up` |
| `inTransit` | 同 | 同 | `In transit` |
| `delivered` | 同 | 同 | `Delivered` |
| `cancelled` | 同 | 同 | `Cancelled` |

字号 `.caption1`；圆角 `.capsule`；`hasCandidates` 圆点 `info`，文字 `.caption1`/`info`；间距 `Spacing.xs`。

> 六个状态的完整色值已在 `DESIGN-SYSTEM.md` §6.1 定死（含深浅双套与实测对比度），本处不重复，避免两处漂移。

**6. 深色处理**

见 `DESIGN-SYSTEM.md` §6.1 深色列。`hasCandidates` 圆点深色用 `info`(深)，文字同。

**7. AX3 大字号行为**

胶囊随 `.caption1` 增长，纵向内边距固定 4pt 由内容撑开（**禁止 `.frame(height:)`**）。`hasCandidates` 文字跟随；同屏空间不足时**标记换行到胶囊下方**，不横向挤压胶囊。

**8. Snapshot 基线清单**

| 基线 | 组合 |
|---|---|
| `StatusChip_pending` | 浅色 |
| `StatusChip_accepted` | 浅色 |
| `StatusChip_pickedUp` | 浅色 |
| `StatusChip_inTransit` | 浅色 |
| `StatusChip_delivered` | 浅色 |
| `StatusChip_cancelled` | 浅色 |
| `StatusChip_pending_hasCandidates` | 浅色 |
| `StatusChip_all_dark` | 深色，六值一排 |
| `StatusChip_pending_ax3` | 浅色 + AX3，含 hasCandidates |

---

### 3.2 ServiceTypeBadge

**1. 用途与出现场景**

服务类型标识（`Express` / `Same Day` / `Scheduled` / `Open Bid`）。出现在：OrderCard 标题行（p122、p133）。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `serviceType` | `ServiceType` | Domain 枚举 |

```swift
enum ServiceType: String, Codable {
    case express, sameDay, scheduled, openBid
}
```

**3. 结构层次**

`Text(label)` + `.caption1` + 无底色（与状态胶囊区分：**服务类型是文字，不是胶囊**）。

p122/p133 里 `Small Cargo · Express` 是「货物类型 · 服务类型」连写，服务类型是后半段的普通文字，不加底色。

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 文字展示 |
| `loading` | **N/A** |
| `disabled` | **N/A** |
| `error` | **N/A** |
| `empty` | **N/A**。服务类型必有值 |

**5. Token 引用**

`.caption1` + `textSecondary`；与货物类型之间用 ` · ` 分隔，间距由字符串自带。

**6. 深色处理**

`textSecondary`(深)。

**7. AX3 大字号行为**

允许换行，与货物类型在 AX3 下改为**上下两行**（`Small Cargo` 一行，`Express` 一行）。

**8. Snapshot 基线清单**

`ServiceTypeBadge_express` / `_sameDay` / `_scheduled` / `_openBid` / `_all_dark` / `_express_ax3`

---

### 3.3 CandidateCard

**1. 用途与出现场景**

承运方候选（含头像、姓名、车型车牌、匹配度、价格）。整卡可点进只读详情（T422 V10，用户裁决覆盖旧 Request 按钮规范）。

出现页面：B5 候选列表（p119）。**这是全 App 复用最频繁的业务组件之一。**

依据截图 p119 实拍结构（右图为完整 UI）：
- 左侧圆形头像：中性 `tileFill` 底 + `textPrimary` 字（去薄荷底，用户裁决）
- 中间：姓名（`.headline`）+ `Cold Van · WQK 8184`（`.caption1` 次色）
- 右上：`RM 189`（`.headline` 单调数字）+ `18 min away`（`.caption` 次色）
- 底部左：`96% match` 纯文字（caption semibold / textSecondary，无胶囊底）
- 整卡点击热区 → 只读详情（`onRequest` 回调保留，`MatchesView` 接线到 candidateDetail）

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `candidate` | `CandidateSummary` | Domain 类型，见下 |
| `onRequest` | `() -> Void` | 点整卡进只读详情（回调名单义不变，语义为“打开详情”） |

```swift
struct CandidateSummary {
    let userId: UUID
    let displayName: String
    let initials: String          // 由服务端或本地派生，不在此拼接
    let vehicleModel: String      // "Cold Van"
    let plateNumber: String       // "WQK 8184"
    let matchPercent: Int         // 0...100
    let priceRM: Decimal          // 189.00
    let etaMinutes: Int           // 18
    let isRequesting: Bool        // 该候选的请求进行中
}
```

> **禁止**传 `[String: Any]` 或 `Dictionary`。**禁止**在组件内拼 initials（应由 Domain 派生）。

**3. 结构层次**

```
CardContainer(.standard) {
  VStack(spacing: Spacing.sm) {
    HStack(alignment: .top, spacing: Spacing.md) {
      AvatarCircle(initials)                    ← 48×48, @ScaledMetric
      VStack(alignment: .leading, spacing: Spacing.xs) {
        Text(displayName)                       ← .headline
        Text("\(vehicleModel) · \(plateNumber)")← .caption1 / textSecondary
      }
      Spacer()
      VStack(alignment: .trailing, spacing: Spacing.xs) {
        Text(priceText)                         ← .title3, monospacedDigit
        Text("\(etaMinutes) min away")          ← .caption1 / textSecondary
      }
    }
    HStack(spacing: Spacing.sm) {
      MatchText(matchPercent)                   ← 纯文字 .caption semibold / textSecondary
      Spacer()
    }
  }
}
```

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 完整展示，整卡可点进详情 |
| `loading` | `isRequesting == true` 时整卡点击锁定，**卡片其余仍可读** |
| `disabled` | 不可选时整卡降饱和且不可点；必须附文字理由（如「时间窗不符」） |
| `error` | 请求失败：卡片下方行内错误 + `Retry`；**卡片数据保留**，整卡点击锁定 |
| `empty` | **N/A**。空列表由 `EmptyStateView` 承担，单卡不空 |

**5. Token 引用**

| 元素 | token |
|---|---|
| 卡片壳 | `CardContainer` / `surface` / `Radius.card` |
| 头像底 / 字 | `tileFill` / `textPrimary`（中性，用户裁决去薄荷底） |
| 姓名 | `.headline` + `textPrimary` |
| 车型车牌 | `.caption` + `textSecondary` |
| 价格 | `.headline` + `textPrimary` + `monospacedDigit()` |
| ETA | `.caption` + `textSecondary` |
| 匹配度 | `.caption.weight(.semibold)` + `textSecondary`（纯文字，无胶囊） |
| 点击热区 | 整卡 `.contentShape(Rectangle())` → `onRequest`（进只读详情） |
| 详情头部同口径（V10b） | 头像 `tileFill/textPrimary`；`match%` 纯文字 `caption semibold` 无底；ETA 纯文字 `caption` 无底（与 §3.2 属性标签无底色、列表 ETA 口径一致） |
| 内部间距 | `Spacing.sm`（块间）/ `Spacing.xs`（行内）/ `Spacing.md`（头像与文字） |

**6. 深色处理**

卡片 `surface`(深)；头像底用 `tileFill`(深)；文字 `textPrimary`(深)/`textSecondary`(深)。**深色下不加阴影。**

**7. AX3 大字号行为**

这是最容易破的组件，明确三条：

1. **右上价格块下移**——`dynamicTypeSize >= .accessibility1` 时，`HStack` 的右侧价格列改为在姓名下方独立一行左对齐。
2. **底部只余匹配文字一行**——无按钮区可纵向堆叠；价格块下移规则（第 1 条）不变。
3. **头像保持 48pt 基础值但用 `@ScaledMetric` 放大**，避免与大字号文字比例失调。

**8. Snapshot 基线清单**

| 基线 | 组合 |
|---|---|
| `CandidateCard_default` | 浅色，96% |
| `CandidateCard_lowMatch` | 浅色，78% |
| `CandidateCard_loading` | 浅色，整卡点击锁定（内容仍可读） |
| `CandidateCard_disabled` | 浅色，含理由文案 |
| `CandidateCard_error` | 浅色，含行内错误 |
| `CandidateCard_default_dark` | 深色 |
| `CandidateCard_default_ax3` | 浅色 + AX3 |

---

### 3.4 OrderCard

**1. 用途与出现场景**

订单摘要。出现在：O1 订单列表（寄件方视角 p122、承运方视角 p133）、D1 汇总。

依据截图 p122 / p133 实拍结构：
- 标题行：`Small Cargo · Express` + 右侧状态胶囊 + `chevron.right`
- 副标：`Delivered on Jun 27, 2026 16:22` / `Driver en route · ETA 24 min`（`.caption1`）
- 地址行：`P` 或 `D` 圆标 + 主文案 + 副文案（`.caption1`）
- 右下：`RM 194.90`（承运方视角是 `+ RM 168.00`）

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `summary` | `OrderSummary` | Domain 类型 |
| `role` | `OrderRole` | `.sender` / `.carrier`（影响金额前缀与地址取 P 还是 D） |
| `onTap` | `() -> Void` | 进详情 |

```swift
struct OrderSummary {
    let orderId: UUID
    let cargoType: String        // "Small Cargo"
    let serviceType: ServiceType
    let status: OrderStatus
    let hasCandidates: Bool
    let subtitle: String         // "Delivered on Jun 27, 2026 16:22"
    let addressKind: AddressKind // .pickup / .dropoff
    let addressTitle: String     // "SS2, Petaling Jaya"
    let addressDetail: String    // "Selangor"
    let amountRM: Decimal        // 194.90
}

enum OrderRole { case sender, carrier }
```

**3. 结构层次**

```
CardContainer(.standard) {
  VStack(alignment: .leading, spacing: Spacing.sm) {
    HStack(spacing: Spacing.sm) {
      Text("\(cargoType) · \(serviceType.label)")   ← .subheadline, 允许截断
      Spacer()
      StatusChip(status, hasCandidates)
      Image(systemName: "chevron.right")             ← .caption1 / textSecondary
    }
    Text(subtitle)                                   ← .caption1 / textSecondary
    AddressInputRow(compact: true, kind, title, detail)
    HStack {
      Spacer()
      Text(amountText)                               ← .headline, monospacedDigit
    }
  }
}
```

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 完整展示，整卡可点 |
| `loading` | **N/A**。列表加载用 `AppList` 骨架屏；单卡无独立 loading |
| `disabled` | **N/A**。订单卡恒可点（只读详情） |
| `error` | 数据缺失时该卡显示占位（`--`），不整卡报错 |
| `empty` | **N/A**。空列表由 `EmptyStateView` |

**5. Token 引用**

| 元素 | token |
|---|---|
| 标题 | `.subheadline` + `textPrimary` |
| 状态 | `StatusChip` 组件 |
| chevron | `.caption1` + `textSecondary` |
| 副标 | `.caption1` + `textSecondary` |
| 地址行 | `AddressInputRow` 组件 |
| 金额 | `.headline` + `textPrimary` + `monospacedDigit()` |
| 内部间距 | `Spacing.sm` |

**6. 深色处理**

`surface`(深) 底；文字 `textPrimary`(深)/`textSecondary`(深)；`chevron` 用 `textSecondary`(深)。

**7. AX3 大字号行为**

1. **标题行三段挤压**——`货物·服务` 与 `StatusChip` 与 chevron 在 AX3 下改为**两行**：第一行标题，第二行状态胶囊 + chevron。
2. 金额移到地址行下方独立一行右对齐。
3. 地址主文案允许两行。

**8. Snapshot 基线清单**

| 基线 | 组合 |
|---|---|
| `OrderCard_sender_delivered` | 浅色，p122 首条 |
| `OrderCard_sender_pending` | 浅色，含 hasCandidates |
| `OrderCard_carrier_delivered` | 浅色，`+ RM` 前缀 |
| `OrderCard_sender_inTransit` | 浅色 |
| `OrderCard_sender_cancelled` | 浅色 |
| `OrderCard_sender_delivered_dark` | 深色 |
| `OrderCard_sender_delivered_ax3` | 浅色 + AX3 |

---

### 3.5 VehicleSpecCard

**1. 用途与出现场景**

车辆规格选择卡。出现在：B1 包裹信息（p113）、C1 路线发布（p126）、B4/C5 复核。

依据截图 p113 / p126 实拍结构：
- 顶部：大字 `4.2`（半透明大字水印）+ 车辆示意图 + 车型名 `Cold Van`（橙色字）
- 三栏指标：`Length 3.8-4.3m` / `Load 1.5-2.0t` / `Volume 12.3-19.8m³`
- 车型 chips 两行（`Motorcycle` `Car` `Small` `4-Wheel` `Mini Van` / `Van` `Medium` `Large` `Iveco` `Micro Cargo`）
- 尺寸 chips 一行（`Light Cargo` `3.8m` `5.2m` `6.2m` `6.8m`）
- 选中摘要 chip：`Cold Van 4.2m ▾`
- `Access`：`Side` / `Tail`
- `Temperature`：`Cold` / `Frozen` / `Ambient`

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `selection` | `Binding<VehicleSelection>` | 受控选择 |
| `onMoreModels` | `() -> Void` | 「More models」回调 |

```swift
struct VehicleSelection {
    var bodyClass: String        // "Small"
    var lengthMeters: String     // "3.8m"
    var access: AccessKind       // .side / .tail
    var temperature: TempKind    // .cold / .frozen / .ambient
}

enum AccessKind { case side, tail }
enum TempKind { case cold, frozen, ambient }
```

> **车型/尺寸清单不在组件内硬编码**，由 Domain 提供 `[String]`；组件只负责渲染与回调。否则换车型要改组件。

**3. 结构层次**

```
CardContainer(.standard) {
  VStack(alignment: .leading, spacing: Spacing.md) {
    // M1 车辆示意图区
    ZStack { WatermarkText("4.2"); VehicleIllustration(); }
    Text(modelName)                        ← .headline / primary
    HStack { SpecColumn("Length", range); SpecColumn("Load", range); SpecColumn("Volume", range) }
    // M2 车型 chips（可换行）
    WrappingChipRow(options: bodyClasses, selection: bodyClass)
    // M3 尺寸 chips
    WrappingChipRow(options: lengths, selection: length)
    // M4 选中摘要
    Menu { ... } label: { CapsuleChip("\(selectedSummary)") }
    // M5 Access / Temperature 两组
    TwoLabelChipGroups(access: ..., temperature: ...)
  }
}
```

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 完整可选 |
| `loading` | 车型清单未到 → chips 区骨架屏，其余可显示 |
| `disabled` | 整卡 `.disabled(true)` + 降饱和；附理由（如「已提交后不可改」） |
| `error` | 清单加载失败 → chips 区显示「加载失败」+ Retry |
| `empty` | 清单为空 → 显示「暂无可用车型」（非报错样式） |

> 这是**唯一五态全用上的业务组件**——因为它有异步数据源（车型清单）。

**5. Token 引用**

| 元素 | token |
|---|---|
| 水印大字 | `.largeTitle` + `outline` 色（10% 不透明度由视觉定） |
| 车型名 | `.headline` + `primary` |
| 指标标签 | `.caption2` + `textSecondary` |
| 指标值 | `.caption1` + `textPrimary` |
| chip 默认 | 描边 `outline`，文字 `textPrimary` |
| chip 选中 | 底 `primaryContainer`，文字 `primary` |
| 摘要 chip | 底 `primaryContainer`，文字 `primary` |
| 间距 | `Spacing.md`（块间）/ `Spacing.xs`（chip 间） |
| 圆角 | chip 用 `.capsule` |

**6. 深色处理**

水印大字 `outline`(深)；chip 默认描边 `outline`(深)；选中底 `primaryContainer`(深) + 字 `primary`(深)。车辆示意图需深色版本或改用单色线性图。

**7. AX3 大字号行为**

1. **三栏指标改为纵向三行**（`Length` 一行、`Load` 一行、`Volume` 一行），不再并排——这是最关键的降级。
2. chips 自然换行（已用 `WrappingChipRow`），不横向滚动。
3. 水印大字在 AX3 下**隐藏**（装饰元素，占空间且无信息量）。

**8. Snapshot 基线清单**

| 基线 | 组合 |
|---|---|
| `VehicleSpecCard_default` | 浅色，p113 状态 |
| `VehicleSpecCard_loading` | 浅色，chips 骨架 |
| `VehicleSpecCard_disabled` | 浅色 |
| `VehicleSpecCard_error` | 浅色 |
| `VehicleSpecCard_empty` | 浅色，无车型 |
| `VehicleSpecCard_default_dark` | 深色 |
| `VehicleSpecCard_default_ax3` | 浅色 + AX3 |

---

### 3.6 AddressInputRow

**1. 用途与出现场景**

起终点地址行。出现在：B2（p113）、C1（p126）、OrderCard 内（p122、p133）、B9 订单详情。

依据截图 p113 / p126 实拍结构：
- 左侧圆形标记：`P`（黑底白字，取件）或 `D`（橙底白字，送达）
- 主文案：`Subang Jaya`（`.body`）
- 副文案：`Pickup · Today 15:30` 或 `Tap to edit pickup` 或 `Enter unloading address` / `Paste recognition supported`（`.caption1` 次色）
- p113 右图：**未填写的送达地址有红色描边**（error 态实例）
- p113 / p126：两行之间有 `↑↓` 交换按钮

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `kind` | `AddressKind` | `.pickup`(=P) / `.dropoff`(=D) |
| `title` | `String` | 主文案 |
| `subtitle` | `String` | 副文案 |
| `state` | `AddressRowState` | `.filled` / `.placeholder` / `.error` |
| `onTap` | `(() -> Void)?` | nil 时只读（OrderCard 内用） |

**3. 结构层次**

```
HStack(spacing: Spacing.sm) {
  CircleMarker(letter: "P"/"D", fill: kind == .pickup ? textPrimary : progress)  ← 24×24
  VStack(alignment: .leading, spacing: Spacing.xs) {
    Text(title)        ← .body / textPrimary
    Text(subtitle)     ← .caption1 / textSecondary
  }
  Spacer()
  [if onTap != nil] Image(systemName: "chevron.right")  ← .caption1 / textSecondary
}
.padding(Spacing.sm)
.overlay(RoundedRectangle(cornerRadius: Radius.input).stroke(borderColor))
```

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | `.filled`：黑/橙圆标 + 两行文案 |
| `loading` | **N/A**。地址行无异步加载；地理编码中的等待由上层显示 |
| `disabled` | 只读（`onTap == nil`）：无 chevron，文字仍完整 |
| `error` | 描边 `danger` + 副文案改为错误说明（p113 右图的红框即此态） |
| `empty` | `.placeholder`：主文案为占位（`Enter unloading address`），副文案给提示 |

**5. Token 引用**

| 元素 | token |
|---|---|
| P 圆标 | 底 `textPrimary`，字 `onPrimary` |
| D 圆标 | 底 `progress`，字 `onPrimary` |
| 主文案 | `.body` + `textPrimary` |
| 副文案 | `.caption1` + `textSecondary` |
| 描边 默认 / 错误 | `outline` / `danger` |
| 内边距 | `Spacing.sm` |
| 圆角 | `Radius.input` |

**6. 深色处理**

P 圆标深色下底 `textPrimary`(深) = 浅灰，字需转为深色；D 圆标底 `progress`(深)。描边 `outline`(深)/`danger`(深)。

**7. AX3 大字号行为**

- 主副文案各自换行，行高撑开。
- 圆标用 `@ScaledMetric` 从 24 放大。
- chevron 保持在右，不参与换行。

**8. Snapshot 基线清单**

| 基线 | 组合 |
|---|---|
| `AddressInputRow_pickup_filled` | 浅色 |
| `AddressInputRow_dropoff_placeholder` | 浅色 |
| `AddressInputRow_dropoff_error` | 浅色，红框（p113 实例） |
| `AddressInputRow_pickup_readonly` | 浅色，OrderCard 内用 |
| `AddressInputRow_pickup_filled_dark` | 深色 |
| `AddressInputRow_pickup_filled_ax3` | 浅色 + AX3 |

---

### 3.7 EmptyStateView

**1. 用途与出现场景**

空态。出现在：O1 无订单（p121 `No sender orders yet`）、B5 无匹配、C4 无顺路任务、D1 无历史。

依据截图 p121 实拍结构：圆形浅底插图（剪贴板图标）+ 主标题 `No sender orders yet` + 副文案 `Account 011**** has no orders` + 一个操作链接。

⚠️ **截图里的操作链接是 `Switch account`，本组件不实现。** 理由见 §4 冲突表第 2 项——一个账号两种工作流，不存在账号切换。此处改为「发布第一条寄件请求」。另，副文案里的账号掩码 `011****` 是**隐私信息**，本期不展示账号 ID，副文案改为业务引导语。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `variant` | `EmptyStateVariant` | `.noData` / `.noMatch` / `.routeFailure` |
| `icon` | `String` | SF Symbol |
| `title` | `String` | — |
| `message` | `String` | — |
| `primaryAction` | `EmptyAction?` | 如「放宽条件」 |
| `secondaryAction` | `EmptyAction?` | 如「稍后再试」 |

```swift
struct EmptyAction {
    let title: String
    let handler: () -> Void
}
```

**3. 结构层次**

```
VStack(spacing: Spacing.md) {
  ZStack { Circle().fill(primaryContainer); Image(systemName: icon) }  ← 120×120 (@ScaledMetric)
  Text(title)      ← .headline / textPrimary
  Text(message)    ← .callout / textSecondary
  VStack { primaryAction; secondaryAction }   ← 纵向，不用并排
}
```

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 完整展示 |
| `loading` | **N/A**。加载中不显示空态 |
| `disabled` | 操作项 `.disabled` 时必须有说明，不能静默灰掉 |
| `error` | **N/A**。错误态用 `variant: .routeFailure` 自己的形态，不复用 error |
| `empty` | **本身就是 empty 态**。所以此组件是「empty 态的最小实现」 |

**5. Token 引用**

插图圆底 `primaryContainer`；图标 `primary`；标题 `.headline`/`textPrimary`；说明 `.callout`/`textSecondary`；操作 `AppButton(.text)`；间距 `Spacing.md`。

**6. 深色处理**

圆底 `primaryContainer`(深)；图标 `primary`(深)；文字 `textPrimary`(深)/`textSecondary`(深)。插图**不做深色专用版**，用同一线性图标 + 色值适配。

**7. AX3 大字号行为**

- 插图从 120 缩到 **80**（AX3 下不给插图抢空间），用 `@ScaledMetric` 反向控制或条件判断。
- 标题与说明换行，说明最多 3 行后省略。
- 操作按钮纵向堆叠（本来就纵向）。

**8. Snapshot 基线清单**

| 基线 | 组合 |
|---|---|
| `EmptyState_noData` | 浅色，p121 实例 |
| `EmptyState_noMatch` | 浅色，含「放宽条件」 |
| `EmptyState_routeFailure` | 浅色，含 Retry |
| `EmptyState_noData_dark` | 深色 |
| `EmptyState_noData_ax3` | 浅色 + AX3 |

**9. 与 error 态的强制区分（引用 STATE-MATRIX §2）**

| | `noMatch` | `routeFailure` |
|---|---|---|
| 图标 | `magnifyingglass` | `exclamationmark.triangle` |
| 标题 | `No suitable trips yet` | `Route calculation failed` |
| 主操作 | `Widen conditions` | `Retry` |
| 语义 | 业务结果为空 | 算不出来，可重试 |

**两者视觉上必须不同。** 这是设计基线里已经定过的铁律，组件层不许合并。

---

### 3.8 SectionHeader

**1. 用途与出现场景**

分组标题。出现在：O1 分组（`Pending`/`Active`/`Completed`）、B9 详情分块（`Order information`）、D1 菜单分组。

依据截图 p125：`Order information` + 右侧单号 `MY-2026-0627-1842`。

**2. API 输入**

| 参数 | 类型 | 说明 |
|---|---|---|
| `title` | `String` | 分组标题 |
| `trailingText` | `String?` | 右侧辅助文字（如单号） |

**3. 结构层次**

```
HStack {
  Text(title)        ← .title3 / textPrimary
  Spacer()
  [optional] Text(trailingText)  ← .caption1 / textSecondary
}
```

**4. 五态**

| 态 | 行为 |
|---|---|
| `default` | 展示 |
| `loading` | **N/A** |
| `disabled` | **N/A** |
| `error` | **N/A** |
| `empty` | **N/A**。无标题就不渲染此组件 |

**5. Token 引用**

标题 `.title3`/`textPrimary`；右侧 `.caption1`/`textSecondary`；上下间距 `Spacing.sm`。

**6. 深色处理**

`textPrimary`(深)/`textSecondary`(深)。

**7. AX3 大字号行为**

右侧辅助文字在 AX3 下**换行到标题下方**（左右排改为上下排）。

**8. Snapshot 基线清单**

`SectionHeader_titleOnly` / `_withTrailing` / `_withTrailing_dark` / `_withTrailing_ax3`

---

## 4. 截图与契约冲突清单（不许照抄）

写规格时对着截图核出以下 5 处冲突，**组件一律按裁定实现，不按截图**：

| # | 截图里的样子 | 出处 | 为什么不照抄 | 组件里怎么处理 |
|---|---|---|---|---|
| 1 | `Pay Amount 168 RM` 橙色大按钮 | p120 | 违约：项目无支付流程（W1 §5、DESIGN-SYSTEM §12） | **不存在此组件**。金额只作 `Suggested price` 展示，副标 `Paid in cash on delivery` |
| 2 | `Switch account` 链接 | p121 | 违约：一个账号两种工作流，无账号切换（W1 §3） | `EmptyStateView` **不提供** `Switch account`，改「发布第一条寄件请求」 |
| 3 | `Completed` 状态文字 | p122、p133 | 废弃词：裁定是 `DELIVERED`（W4） | `StatusChip` 只接受 6 值枚举，`completed` 无法构造 |
| 4 | `In Service` 状态文字 | p122、p133 | 非枚举值：6 值里没有此状态 | 按 `IN_TRANSIT` 处理，文字 `In transit` |
| 5 | `Sender` / `Carrier` 顶部切换 | p122、p133、p113 等 | **不是角色切换**，是订单筛选 | 用 O1 的关系筛选（`All`/`Sent`/`Carried`），不做身份切换器 |

### 4.1 一处需要作者确认的措辞

p133 承运方视角状态显示 `Medium Cargo · Active`——`Active` 是**订单 Tab 分组名**（`Pending`/`Active`/`Completed`），不是状态名。截图把分组名当状态显示了。

**处理**：`OrderCard` 中 `Active` 这类分组词**不出现在 StatusChip 里**，只出现在 Tab 标签上（与 `DESIGN-SYSTEM` §3.1 的 Tab 分组说明一致）。

---

## 5. 交付顺序与验收

### 5.1 顺序（引用 W16 §6）

```
第 1 步  Tokens          →  Colors.swift / Typography.swift / Spacing.swift / Radius.swift
第 2 步  原语 10 个 + 5 态 + snapshot
第 3 步  业务组件 8 个 + snapshot
第 4 步  组件画廊 GalleryScreen.swift（全部组件 × 全部态一页看全）
第 5 步  页面开始拼装
```

**第 4 步是关键**：某个页面需要的样式在画廊里找不到，说明组件库有缺口，**要补组件而不是让页面自己画**。

### 5.2 每个组件交付时必须齐（引用 W16 §4）

| 项 | 要求 |
|---|---|
| 数据输入 | 只接受 Domain 类型或基础值，不接受 `[String: Any]` |
| 5 态 | 不适用写 N/A + 理由 |
| SwiftUI Preview | 每态一个 preview |
| Snapshot 基线 | 每态一张，深色另拍，AX3 至少一张 |
| 深色 | 同一实现，双套 token |
| Dynamic Type | AX3 基线证明不裁切 |
| 无硬编码 | 颜色/字号/间距全走 token |

### 5.3 我审组件时的打回项

1. 组件内出现 hex 或 `Font.system(size:)` → 打回
2. 业务组件接受 `[String: Any]` / `Dictionary` → 打回
3. 5 态缺项且未写 N/A 理由 → 打回
4. `StatusChip` 能构造出 6 值之外的状态 → 打回
5. `.frame(height:)` 装文字 → 打回
6. AX3 下价格与主信息重叠 → 打回
7. 出现 `Pay Amount` / `Switch account` / `Matched` / `Completed` 作状态 → 打回
8. 缺 snapshot 基线 → 打回
9. 业务组件反向依赖页面层 → 打回
10. 同一视觉元素在两个组件里各画一次（如两处自绘胶囊） → 打回，抽成共用组件

---

## 6. 给视觉与开发的交接

**视觉**：按本文件 §2/§3 的每个组件出 **5 态 × 深浅** 稿，另出 AX3 对照。标注写 token 名与语义字号名，不写 hex 与 pt。

**开发**：只认本文件的 API 签名与结构层次。**改类型签名必须回本文件改规格**，不许在代码里私自扩参数。

**动效**：按下/加载/状态切换的反馈参数交 `MOTION-SPEC.md`，本文件只约束「加载中必须 disabled」这一类行为底线。

---

## 变更记录

| 版本 | 日期 | 变更 |
|---|---|---|
| v1.0 | 2026-12-08 | 首版定稿。10 个基础原语 + 8 个业务组件，每组件八段（用途/API/结构/5 态/token/深色/AX3/snapshot）。业务组件按 p113/p119/p120/p121/p122/p125/p126/p133 实拍写实。核出 5 处截图与契约冲突并裁定不照抄（Pay Amount、Switch account、Completed、In Service、Sender/Carrier 切换器）。 |
