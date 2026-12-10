# Onway 移动端逐页视觉规格 SCREENS

| 项 | 值 |
|---|---|
| 版本 | v1.1（2026-12-10 新增 H-01 首页；其余 25 页规格未改） |
| 作者 | 视觉设计师（H-01 条目由交互设计师按 Owner 裁决补写） |
| 日期 | 2026-12-08 |
| 上游依据 | `docs/design/DESIGN-SYSTEM.md` v1.0（冻结）、`docs/design/IA-FLOW.md` v0.3（2026-12-10 修订）、`docs/design/STATE-MATRIX.md` v0.2 |
| 平台 | iOS only，原生 Swift / SwiftUI，最低 iOS 16 |
| 画板 | 390 × 844 pt（iPhone 14/15 基准），@3x 导出 1170 × 2532 px |
| 覆盖范围 | **28 条编号 + H-01 / 实际实现 26 页**。A4、D2、D3 本期不实现（无接口，不画入口，不是置灰），不出稿。**2026-12-10 新增 H-01 首页** |
| 本文件负责 | 每页布局层次、组件选型、状态胶囊写法、语义字号与 token 标注、报告线框图的 Android 控件替换清单 |
| 本文件不负责 | 交互流程（见 IA-FLOW）、动效曲线（见 MOTION-SPEC）、任何代码 |

---

## 0. 一句话

这份文档是**标注稿**：所有字号写 SwiftUI 语义样式名（`.body` / `.title2`），所有颜色写 13 个 token 名。全文不含任何以数值形式的字号标注，也不含体系外的十六进制色值。开发照着这份文档能直接写 SwiftUI。

---

## 1. 三条标注铁律（Lead 会逐条查）

| # | 铁律 | 判据 | 常见违规形态 |
|---|---|---|---|
| 1 | **字号只写语义样式名** | 出现 `.largeTitle` … `.caption2` 之名即为合规 | 写死字号数值；用 `Font.system` 指定尺寸；沿用旧版 v0.2 的「尺寸 + 字重」双值写法（如 `Body 14/400`） |
| 2 | **颜色只写 token 名** | 只允许 §1 的 13 个 token | 写十六进制色值；写 `Color(red:green:blue:)`；写「这个卡片调浅一点」式的一次性取色 |
| 3 | **每个组件标出 5 种状态** | 常态 / 按下 / 禁用 / 加载中 / 错误，缺一即打回 | 只写正常态 |

补充两条本文件自加的执行细则（不改变体系，只是落地口径）：

- **间距只取 4pt 网格**：4 / 8 / 12 / 16 / 20 / 24 / 32，表中出现 6、10、14、18、28、36 即为错。
- **圆角只在 8 / 12 / 16 / `.capsule` 四档**，统一 `.continuous`，不写 `.circular`。

---

## 2. 全局视觉基线（全 26 页共用，各页不再重复）

### 2.1 字号语义映射（9 档，零自定义）

| 用途 | 语义样式 | 字重 | 备注 |
|---|---|---|---|
| 欢迎页品牌字（仅 A1） | `.largeTitle` | 系统自带 Regular | 全 App 唯一一处 |
| 页面主标题 | `.title2` | Regular | 每页一个 |
| 区块标题 | `.title3` | Regular | 卡片组标题 |
| 列表主行 / 卡片标题 | `.headline` | 系统自带 Semibold | — |
| 正文 / 表单值 / 消息 | `.body` | Regular | — |
| 次要正文 | `.callout` | Regular | — |
| 辅助说明 | `.subheadline` | Regular | 字段帮助字、单位说明 |
| 标签 / 时间戳 / 状态胶囊 | `.caption1` | Regular | 胶囊固定用此档 |
| 极小标注 / 单位后缀 | `.caption2` | Regular | — |

- 单屏字号层级 **≤ 4 级**。
- 价格、重量、距离、时间、容量一律加 `.monospacedDigit()`。
- 单位与数值同显，永不省略：`2.5 kg`、`30 × 20 × 10 cm`、`RM 12.50`、`12 Dec 2026, 14:30`。

### 2.2 色彩 token 使用规则（13 个）

| token | 用在哪 | 不用在哪 |
|---|---|---|
| `primary` | 主按钮底、选中态、链接、Tab 选中 | 不用作状态色 |
| `primaryContainer` | 选中卡片底、浅底强调块 | 不用于大块页面背景 |
| `onPrimary` | 主按钮上的文字/图标 | **深色下必须用此 token，不用白** |
| `surface` | 卡片、列表行、弹层 | — |
| `background` | 页面底色 | — |
| `outline` | 分割线、输入框描边 | 不用于文字 |
| `textPrimary` | 正文、标题、表单值 | — |
| `textSecondary` | 副标、辅助说明、时间戳 | — |
| `textDisabled` | 禁用文字 | — |
| `success` | `DELIVERED` 胶囊 | 不用于"进行中" |
| `progress` | `PICKED_UP`、`IN_TRANSIT` 胶囊 | — |
| `danger` | 错误、取消按钮、冲突提示 | **不用于任何状态胶囊** |
| `info` | 提示、可重试、`hasCandidates` 标记 | — |

**同一屏不使用两个以上语义色做强调**（体系 §1.4）。

### 2.3 深色模式硬规矩（必标）

> **深色主按钮禁止白字。** 深色 `primary` 是亮青绿，白字对它只有 1.86:1，不可读。主按钮文字必须用 `onPrimary`（深绿近黑），9.09:1。
>
> 浅色那套「青绿底 + 白字」**不能照搬到深色**。这一条全 25 页的每一个主按钮都适用，不逐页重复。

### 2.4 间距、圆角、触控

| 项 | 值（pt） | 落点 |
|---|---|---|
| 页面左右边距 | 16 | 全页 |
| 卡片内边距 | 16 | 全卡片 |
| 卡片间距 | 12 | 卡片之间 |
| 表单字段间距 | 16 | 字段之间 |
| 分组段落间距 | 24 | 分组之间 |
| 区块间距 | 32 | 大区块之间 |
| 胶囊内边距（竖/横） | 4 / 12 | 状态胶囊 |
| 输入框圆角 | 8 | — |
| 按钮圆角 | 12 | — |
| 卡片圆角 | 12 | — |
| sheet 圆角 | 16 | 系统默认，不自定义 |
| 状态胶囊 | `.capsule` | 全圆角 |
| **触控目标** | **底线 44pt，本项目取 48pt** | 所有可点元素 |
| 图标按钮 | 视觉 24，热区 48 | — |
| 列表行最小高 | 48 | 含内边距 |

### 2.5 组件白名单（12 个原生 + 3 个自绘补充件）

| # | 组件 | 实现 | 本文件何处用 |
|---|---|---|---|
| 1 | 主按钮 Primary | `.borderedProminent` + `.tint(.primary)` | 各页主操作 |
| 2 | 次按钮 Secondary | `.bordered` | Back / 次操作 |
| 3 | 文字按钮 Text | `.plain` | 再想想 / 跳过 / 切换筛选 |
| 4 | 危险按钮 Danger | `.borderedProminent` + `.tint(.danger)` | B10 确认取消 |
| 5 | 文本输入 | `TextField` / `SecureField` + `.roundedBorder` | A2/A3/B1–B4/C1–C3 |
| 6 | 下拉选择 | `Picker(.menu)` / `.navigationLink` | 包裹类型、车型 |
| 7 | 单选 / 多选 | `Picker(.segmented)` / `Toggle` 列表 | 关系筛选、运输方式、货物限制 |
| 8 | 开关 | `Toggle` | 暂无使用（本期无开关类设置） |
| 9 | 日期时间 | `DatePicker(.graphical/.compact)` | B3、C1 时间窗 |
| 10 | 卡片容器 | `GroupBox` / `VStack` + `.background(surface)` + 12 圆角 | 全列表卡片 |
| 11 | 列表 | `List` + `.insetGrouped` | O1、C4、B11、D1 |
| 12 | 弹层 / 对话框 | `.alert`（确认）/ `.sheet` + `.detents` | B10、B3、C3 |
| — | 状态胶囊 | 自绘 `Text` + `.padding(.vertical,4)` + `.capsule` | 全列表与详情 |
| — | 加载 | `ProgressView` | 按钮内 spinner |
| — | Toast | 自绘 | 仅成功提示 |
| — | 空状态 | `ContentUnavailableView` / 自绘 | B5/C4/O1/B11/B6 |
| — | 骨架屏 | 自绘 | 列表与详情首屏 |
| — | 空状态插图 | 自绘线性，120 × 120，`@ScaledMetric` | 空态 |

**不自建同类组件。** 12 个白名单之外不新增任何"自定义按钮 / 自定义输入框 / 自定义 Tab"。

### 2.6 组件 5 态样本（全页复用，不逐页重画）

以「主按钮」为例，其余组件同构：

| 态 | 视觉 | 实现要点 |
|---|---|---|
| 常态 Default | 底 `primary` + 字 `onPrimary` | 系统 `.buttonStyle` |
| 按下 Pressed | 系统自带按压反馈 | **不自绘缩放** |
| 禁用 Disabled | 字/底转 `textDisabled` | `.disabled(true)` + 必须有非颜色提示（如"请先选择取件地"） |
| 加载中 Loading | `ProgressView` 替换标签 + 整体 `.disabled(true)` | **只转圈还点得动 = 打回** |
| 错误 Error | 行内错误贴按钮上方或字段下方 | **不用全屏 Toast 代替** |

### 2.7 状态胶囊写法（六值，唯一口径）

| 枚举 | 胶囊文字 | 浅色 底 / 字 | 深色 底 / 字 |
|---|---|---|---|
| `PENDING` | `Pending` | 灰底 / `textSecondary` | 深灰底 / `textSecondary` |
| `ACCEPTED` | `Accepted` | 浅蓝底 / `info` | 深蓝底 / `info` |
| `PICKED_UP` | `Picked up` | 浅琥珀底 / `progress` | 深琥珀底 / `progress` |
| `IN_TRANSIT` | `In transit` | 浅青底 / `primary` | 深青底 / `primary` |
| `DELIVERED` | `Delivered` | 浅绿底 / `success` | 深绿底 / `success` |
| `CANCELLED` | `Cancelled` | 白底 / `textSecondary` | 卡片底 / `textSecondary` |

**`PICKED_UP` 与 `IN_TRANSIT` 同属 `progress` 琥珀色系，色觉障碍下不可分。只能靠文字区分，且文字必须写全 `Picked up` / `In transit`，不缩写为 `Picked` / `Transit`，不用颜色深浅区分。**

胶囊尺寸：字号 `.caption1`，纵向 `.padding(.vertical, 4)`，横向 `.padding(.horizontal, 12)`，`.capsule` 圆角，**高度由内容撑开**（默认字号下约 24pt，是计算结果不是约束值）。**不写 `.frame(height:)`。**

### 2.8 `hasCandidates` 标记

| 项 | 规格 |
|---|---|
| 形态 | 圆点（基准 12 × 12，`@ScaledMetric(relativeTo: .caption1)`）+ 间距 4 + `.caption1` 文字 `New matches` |
| 色 | `info` |
| 位置 | 列表项第二行行尾；详情页贴状态胶囊同行右侧 |
| 可点击 | 否 |
| 参与筛选 | 否 |
| 无障碍 | `accessibilityLabel("New matches available")` |
| 文案禁忌 | 写 `New matches`，**不写 `Matched`** |

---

## 3. 逐页视觉规格（26 页）

> 每页固定六段：**层次 / 组件 / 字号与色 / 状态胶囊 / 三态落格 / 禁止项**。
> 三态落格中的 `S0`–`S6` 直接引用 `STATE-MATRIX.md` §5。
> **2026-12-10 修订**：新增 H-01 首页（Owner 裁决，IA-FLOW §2.4 已改为「有首页 + 页内分段」）。原 25 页规格一字未改。

---

### H-01 首页（`/home`）★ 2026-12-10 新增

**层次**：`navigationTitle`「Onway」（或留空，用品牌字）→ **页内分段控件**（全宽，距页面左右边距 16）→ 内容区（按选中段切换）→ 底部 Tab 栏（56 + safe area）。

选中 `Send` 段时内容区：入口卡一枚（标题 / 说明 / 主按钮）。
选中 `Carry` 段时内容区：入口卡一枚（标题 / 说明 / 主按钮）。
两段卡片**布局、间距、字号完全一致**，仅文案与目标路由不同。

**组件**：`AppSegmentedControl`（2 段等宽，原语见下）+ `CardContainer`（`surface` 底 + 12 圆角 + 16 内边距）+ `AppButton(.primary)`。

分段控件的实现对应关系（**必须用原语，不自绘**）：

| 视觉要素 | 落到 `AppSegmentedControl` 的哪一项 |
|---|---|
| 两个等宽段 | `options: [Option]`，2 个元素；`.frame(maxWidth: .infinity)` 保证等宽，**不按文案长度自适应** |
| 选中段标签 | `option.label`，取自 L10n `home.segment.send` / `home.segment.carry` → UI 显示 `Send` / `Carry` |
| 选中态 | `selection: ID` + `onSelect: (ID) -> Void`（回调式，非 Binding —— 切换是副作用，要能被看见和测试） |
| 容器凹槽 | 原语内部 `.background(RoundedRectangle(AppRadius.input).fill(AppColor.tileFill))` + `.padding(3)` |
| 选中块浮起 | 原语内部每段自带背景：选中段 `AppColor.surface`、未选中 `Color.clear` |
| 高度 | `.padding(.vertical, AppSpacing.xs)`(4) × 2 + `.caption` 行高；**全走 token，不写裸数值** |
| 圆角 | 容器 `AppRadius.input`(8)；选中块 `AppRadius.input − 2`(6)；`.continuous` |
| 段间距 | 原语 `HStack(spacing: 2)`，不自行改 |
| 点当前段 | 原语 `guard !isSelected else { return }` —— **不回调、不重算、不闪动** |
| 切换动效 | `.animation(.easeInOut(duration: 0.18), value: selection)`；减弱动效下归 0 |
| 无障碍 | 容器 `accessibilityLabel(L10n "common.segmentedControl")`；选中段 `.isSelected` trait |
| 横滑手势 | **原语不提供，首页也不许加** —— 与系统「返回上一页」手势冲突（IA-FLOW §7.1） |

**字号与色**：分段标签 `.caption1`，选中 `textPrimary` + `.medium`、未选中 `textSecondary` + `.regular`；入口卡标题 `.headline` / `textPrimary`；卡内说明 `.subheadline` / `textSecondary`；主按钮文字 `.headline` / `onPrimary`；建议价（若卡内出现）`.headline` + `monospacedDigit()` / `textPrimary`，副标 `Paid in cash on delivery` 用 `.caption1` / `textSecondary`。

**两段内容差异**：

| 项 | `Send` 段 | `Carry` 段 |
|---|---|---|
| 卡标题（L10n） | `home.send.entry.title` | `home.carry.entry.title` |
| 卡说明（L10n） | `home.send.entry.body` | `home.carry.entry.body` |
| 主按钮（L10n） | `home.send.entry.action` → B1 包裹信息 | `home.carry.entry.action` → C1 路线起终点 |
| 图标（SF Symbols） | `shippingbox` | `car` |
| 本段**不出现** | 承运相关任何入口、订单列表 | 寄件相关任何入口、订单列表 |

**状态胶囊**：本页无（首页不放订单，所以不放胶囊）。

**三态落格**：`S0` 分段可切、入口卡可点；`S1` 首屏**无需骨架屏**（首页无远程数据，纯本地渲染，直接出内容）；`S2`/`S3`/`S4`/`S5`/`S6` 本页不存在（无网络请求、无列表、无详情）；若将来首页接入远程数据（如推荐内容），需在 STATE-MATRIX 补登后再实现。

**禁止项**：
- **不出现 `Sender` / `Carrier` 名词**，分段标签只用动词 `Send` / `Carry`（名词听起来像账号身份，违反 IA-FLOW §3.1）
- **不出现任何身份语义文案**：「切换身份」「切换到承运模式」「你好，承运方」「当前身份：…」「当前模式」
- **不做切换确认弹窗**、**不做「当前模式」指示器**（IA-FLOW §3.2 第 2 条修订版）
- **不做横滑手势切段**（自创手势，与系统返回手势冲突）
- **不放订单列表 / 订单摘要 / 状态胶囊**（订单唯一权威界面是 `Orders` / `/orders`，见 IA-FLOW §2.4.4）
- 两段**严格等宽**，不允许按文案长度自适应（否则长文案那段显得更重要）
- 不出现评分、推送开关、支付相关任何元素

---

### A1 欢迎 / 启动（`/welcome`）

**层次**：品牌区（垂直居中偏上）→ 两个按钮纵向排列 → 底部无内容。

**组件**：自绘 logo（不用 SF Symbol）+ 主按钮 `Sign in` + 次按钮 `Create account`。

**字号与色**：品牌字 `.largeTitle` / `textPrimary`；副标 `.subheadline` / `textSecondary`；按钮文字 `.headline` / `onPrimary`（主）、`.headline` / `primary`（次）。

**状态胶囊**：本页无。

**三态落格**：`S0` 两按钮可点；`S1` 启动屏（品牌 + 无进度，≤300ms，**不给骨架屏**）；`S3` 读会话失败当作无会话，**不弹错**；`S2`/`S4`/`S5`/`S6` 本页不存在。

**禁止项**：不出现任何身份选择；不出现「忘记密码」；不做自动跳转动画。

---

### A2 注册（`/auth/register`）

**层次**：`NavigationStack`（系统返回键 + 标题）→ 标题 `.title2` → 四个字段纵向 16 间距 → 主按钮 → 底部文字按钮。

**组件**：`TextField`（Full name / Email）+ `SecureField`（Create password / Confirm password）+ 主按钮 `Create account`；字段前缀图标 `envelope` / `lock`（`.imageScale(.medium)`，装饰性 → `accessibilityHidden(true)`）。

**字号与色**：页面标题 `.title2` / `textPrimary`；字段 label `.subheadline` / `textSecondary`（**独立 `Text`，不用 placeholder 代替 label**）；字段值 `.body` / `textPrimary`；按钮 `.headline` / `onPrimary`；行内错误 `.subheadline` / `danger`。

**状态胶囊**：本页无。

**三态落格**：`S0` 四字段可填；`S1` 按钮 disabled + 内嵌 spinner，字段只读；`S3` `400` 逐字段行内错误且**其余字段全保留**；`S6` `409` 邮箱已存在 → **错误贴邮箱字段下方**，显示名/密码保留；`S4` 提交超时行内提示且字段全保留；`S2`/`S5` 不存在。

**禁止项**：无 role 选项；不写「我是寄件方/承运方」；密码不进任何本地存储。

---

### A3 登录（`/auth/login`）

**层次**：同 A2，仅两字段。

**组件**：`TextField`（Email）+ `SecureField`（Password）+ 主按钮 `Sign in` + 底部文字按钮「No account yet? Create account」。

**字号与色**：同 A2。

**状态胶囊**：本页无。

**三态落格**：`S0`；`S1` 按钮 disabled + spinner；`S3` `400` 字段行内 / `500` 通用失败 + 重试；`S5` `401` 凭据错 → 行内 `.subheadline` / `danger`「Incorrect email or password」（**不区分哪项错**），密码清空、邮箱保留；`S4` 行内重试；`S2`/`S6` 不存在。

**禁止项**：**底部不出现「Forgot password」**（原始线框 Figure 4.10(a) 有，必须删，见 §4）；不做验证码。

---

### B1 包裹信息（`/send/parcel`）

**层次**：`navigationTitle`「Parcel」→ 三字段分组（类型 / 尺寸 / 重量）→ 底部安全区主按钮 `Next`。

**组件**：`Picker(.menu)`（包裹类型，选项 > 5 时用 `.navigationLink`）+ 三个 `TextField`（长/宽/高）+ `TextField`（重量）+ 主按钮。

**字号与色**：字段 label `.subheadline` / `textSecondary`；值 `.body` / `textPrimary`；单位后缀 `.caption2` / `textSecondary` 且**紧贴数值同显**；尺寸用 `30 × 20 × 10 cm` 形态，全数字 `monospacedDigit()`。

**状态胶囊**：本页无。

**三态落格**：`S0` 表单可填；`S3` 前端校验（重量 ≤ 0、尺寸缺项）→ 字段下行内 `.subheadline` / `danger`，**不发请求**；`S1`/`S2`/`S4`/`S5`/`S6` 不存在。

**禁止项**：负数不可提交；单位必须随数值出现，不允许裸数字。

---

### B2 取件地与目的地（`/send/places`）

**层次**：上半地图预览区 → 下半卡片（P 取件 / D 目的地两行）→ 交换按钮 → 底部 `Next`。

**组件**：静态地图预览（**无实时位置、无车辆游标**）+ 两个 `TextField`（手输地名，本期无地址联想）+ 交换按钮（图标 `arrow.up.arrow.down`，热区 48）+ 主按钮。

**字号与色**：地名 `.body` / `textPrimary`；坐标辅助说明 `.caption1` / `textSecondary`；P/D 标记圆点 24pt，分别用 `textPrimary` 与 `primary`（**靠字母区分，不靠颜色**）。

**状态胶囊**：本页无。

**三态落格**：`S0`；`S1` 地图瓦片 → **灰色占位块**（不用骨架屏，避免闪烁）；`S3` 坐标越界（纬度 ±90 / 经度 ±180）字段行内拦截，地名无法解析 → 「Cannot recognise this place. Try another name.」；`S4` 地图服务不可用 → 「Map unavailable. Enter the address manually.」**输入框保持可用**；`S5` 定位权限被拒 → 「Location access is off. Enter the address manually.」（是权限提示不是 403）；`S2` 未选点时 `Next` 禁用 + 非颜色提示。

**禁止项**：不做地址联想下拉；不做定位权限弹窗自定义。

---

### B3 期望时间窗（`/send/time`）

**层次**：说明文字 → 日期选择区 → 时间窗选择 → 底部 `Next`。

**组件**：`Picker(.segmented)`（Exact time / Time window）+ `DatePicker(.graphical)` 或 `.compact`（**不用三列滚轮**）+ 主按钮。原始线框图的三列滚轮属 Material 风格，见 §4 替换项。

**字号与色**：日期数字 `.body` + `monospacedDigit()`；已选时段文字 `.headline` / `primary`；说明 `.subheadline` / `textSecondary`。

**状态胶囊**：本页无。

**三态落格**：`S0`；`S3` 早于当前时间的时段**在 `DatePicker` 内直接 disabled**（`textDisabled`，且旁有 `.caption1` 说明「Past times are unavailable」）+ 行内提示；`S1`/`S2`/`S4`/`S5`/`S6` 不存在。

**禁止项**：时间格式固定 `12 Dec 2026, 14:30`，不用 AM/PM。

---

### B4 复核提交（`/send/review`）

**层次**：全量只读复核（包裹 / 起终点 / 时间窗三块卡片）→ 建议价区块 → 底部主按钮 `Submit request`。

**组件**：只读卡片（`.headline` 标题 + `.body` 值）+ 建议价卡片（图标 `banknote`）+ 主按钮 + 底部副标。

**字号与色**：区块标题 `.title3` / `textPrimary`；字段值 `.body` + `monospacedDigit()`；建议价 `.title2` + `monospacedDigit()` / `textPrimary`；付款副标 `.subheadline` / `textSecondary`；**固定文案 `Paid in cash on delivery`**。

**状态胶囊**：本页无（提交成功后才产生 `PENDING`）。

**三态落格**：`S0`；`S1` 按钮 disabled + spinner，**整页只读**；`S3` `400` → **跳回出错的那一步并高亮该字段**，已填全部保留（不是停在 B4 显示四个红框）；`S4` 提交超时行内 + `draftId` 全保留，重试前先重读状态；`S5` `401` 草稿落本地 → 登录 → 回本页恢复非敏感字段；`S2`/`S6` 不存在。

**禁止项**：请求体不含 sender 用户 ID；价格区**只**写 `Suggested price` + `Paid in cash on delivery`，不出现 `Pay` / `Checkout` / `Total due` / 任何付款按钮。

---

### B5 候选列表（含 B7 三态外壳，`/send/requests/:id/matches`）

**层次**：`navigationTitle`「Matches」→ 顶部建议价区块 → 候选卡片列表（按分数降序）→ 每张卡片右 `chevron.right`。

**组件**：`List(.insetGrouped)` + 卡片行 + `chevron.right`（系统自带披露，`accessibilityLabel("View details")`）+ 下拉刷新。

**字号与色**：卡片标题 `.headline` / `textPrimary`；起终点 `.body` / `textPrimary`；绕路量 `.body` + `monospacedDigit()`；时间窗 `.subheadline` / `textSecondary`；建议价 `.headline` + `monospacedDigit()`。**列表页不显示匹配分**（分数只在 B6 详情展开）。

**状态胶囊**：顶部显示本单 `PENDING` 胶囊；`hasCandidates=true` 时胶囊同行右侧加 `New matches` 标记（`info` 圆点 + `.caption1` 文字）。

**三态落格**：`S0` 候选列表；`S1` **骨架屏**（列表项轮廓，条数 = 预期首屏条数，不用整屏空白与居中转圈）；`S2` 200 + `[]` → **中性空态**：插图 120×120 线性 + 标题 `.title3`「No suitable trips yet」+ 辅助 `.subheadline` / `textSecondary` + 三个可操作项（`Widen conditions` / `Try again later` / `Cancel request`），**不用 `danger` 色、不出现 Retry**；`S3` `500` → 列表区故障态 + `Retry`，**不清空已有列表**；`S4` 超时 → **独立组件分支**：图标 `exclamationmark.triangle` + 标题「Route calculation failed」+ `Retry`，色用 `info`，**绝不写「没有顺路的人」、绝不显示 `0 km`**；`S5` `401` 踢登录 / `403`「This request isn't available to this account」+ 返回；`S6` `404` 提示后回 O1。

**禁止项**：点击候选**不改变订单归属**；`hasCandidates` 不是状态、不进 Tab、不可点；`S2` 与 `S4` **必须是两个组件分支**，不许靠一句文案切换。

---

### B6 候选详情（`/send/requests/:id/matches/:candidateId`）

**层次**：承运方信息卡 → 路线对比（静态路线图）→ 时间窗对齐 → 匹配分构成（可展开）→ 底部说明区。

**组件**：卡片 + `DisclosureGroup`（分数构成）+ 静态路线图（起终点标记 + 多段线，**无车辆游标、无 ETA**）+ 底部说明文字。**无任何操作按钮。**

**字号与色**：承运方名 `.headline` / `textPrimary`；车型车牌 `.subheadline` / `textSecondary`；分数分解每项 `.body` + `monospacedDigit()`；底部说明 `.subheadline` / `textSecondary`。

**状态胶囊**：本单 `PENDING`（只读展示）。

**三态落格**：`S0`；`S1` 骨架屏（胶囊 + 卡片区块轮廓）；`S2` 候选已消失 → 「This match is no longer available」+ `Back`；`S3` `500` 故障 + `Retry`；`S4` 超时 → `Retry`；`S5` `403` 无权 + 返回 / `404` 回 B5；`S6` 同 `404`。

**禁止项**：**不提供「选择该承运方」「Confirm」「Request」任何按钮**——分配权不在寄件方（原始线框 Figure 4.12(c) 有 `Request` 与 `Confirm carrier`，必须删，见 §4）。底部必须有说明「This is a recommendation. Assignment happens when a carrier accepts.」

---

### B8 我的寄件（重定向，无独立视觉稿）

不是新页面。`/send` 页内「My parcels」入口 → 重定向 `/orders?relationship=sent`。视觉规格**完全同 O1**，仅初始筛选值不同。不做第二份列表、第二套状态词。

---

### B9 订单详情（`/orders/:orderId`）

**层次**：`navigationTitle`「Order」→ 状态区（胶囊 + `New matches`）→ 包裹信息卡 → 双方信息卡 → 时间线入口行 →（寄件方且 `PENDING`/`ACCEPTED`）底部 `Cancel`。

**组件**：状态胶囊 + 卡片组 + `List` 行（`History` 带 `chevron.right`）+ 危险按钮 `Cancel`（`.bordered` + `.tint(.danger)`，非 prominent，避免与主操作争位）。

**字号与色**：订单号 `.caption1` / `textSecondary`；区块标题 `.title3`；字段值 `.body`；价格 `.headline` + `monospacedDigit()`；时长/距离 `.body` + `monospacedDigit()`。

**状态胶囊**：按服务端值显示六值之一。**`PICKED_UP` 显示 `Picked up`、`IN_TRANSIT` 显示 `In transit`，两者不可合并、不可缩写。**

**三态落格**：`S0`；`S1` 骨架屏（胶囊 + 卡片轮廓）；`S3` `500` 故障 + `Retry`；`S4` 超时 `Retry`；`S5` `401` 踢登录 / `403`「This account isn't related to this order.」+ 返回（**留在原页，不改本地状态**）；`S6` `404` 回列表 / `409`（取消时）**先拉最新状态再重算按钮**；`S2` 不存在。

**禁止项**：**终态（`DELIVERED` / `CANCELLED`）不渲染 `Cancel`，不是置灰**；`PICKED_UP` 之后不出现取消文案；不出现评分与评价框。

---

### B10 取消确认（模态，`Cancel this order?`）

**层次**：`.alert` —— 标题 → 说明 → 两按钮。

**组件**：`.alert`（**不用底部抽屉**，体系 §5 组件 12 明确 B10 用 `.alert`）。原始线框 Figure 4.13(d) 画的是底部抽屉，见 §4 替换项。

**字号与色**：系统 `.alert` 默认字号（跟随 Dynamic Type）；破坏性按钮用 `.destructive` role → `danger`。

**状态胶囊**：本模态无。

**三态落格**：`S0` 两按钮「Confirm cancel」/「Keep it」；`S1` 确认后按钮 disabled + spinner，**弹层不可关闭**（状态不确定时不许退出）；`S3` `500` 弹层内行内错误 + 重试，弹层不关；`S4` 超时同上；`S5` `401` 踢登录（弹层关闭）/ `403`「You can't cancel this order.」+ 关闭；`S6` `409` → 提示「This order can no longer be changed.」+ 关闭 + **刷新页面为最新状态**（`Cancel` 按钮可能随之消失）；`S2` 不存在。

**禁止项**：必须二次确认；取消原因非必填；`409` 不当成功处理；**不用左滑或长按承载取消**。

---

### B11 状态事件时间线（`/orders/:orderId/timeline`）

**层次**：`navigationTitle`「History」→ 倒序事件列表 → 无操作。

**组件**：`List(.insetGrouped)` + 时间线节点（`circle.fill` 已完成 / 描边未完成，12pt）+ 事件行。

**字号与色**：事件标题 `.body` / `textPrimary`；操作者 `.subheadline` / `textSecondary`；时间戳 `.caption1` / `textSecondary` + `monospacedDigit()`；已完成节点 `primary`，未来节点 `outline`。

**状态胶囊**：每行可附该事件后的状态胶囊（`.caption1`），同屏多个胶囊时颜色不叠加强调。

**三态落格**：`S0`；`S1` 骨架屏（3 条占位）；`S2`「No status events yet」（`.subheadline` / `textSecondary`，中性，无插图或小号插图）；`S3` `500` + `Retry`；`S4` 超时 + `Retry`；`S5` `401`/`403`；`S6` `404` 回列表。

**禁止项**：**不是实时地图**；无车辆移动、无 GPS 游标、无秒级 ETA。

---

### C1 路线起终点与出行时间（`/carry/route/places`）

**层次**：同 B2 结构 + 出发/到达时间两个字段。

**组件**：静态地图预览 + 两处地名 `TextField` + 出发 `DatePicker(.compact)` + 到达 `DatePicker(.compact)` + 主按钮 `Next`。

**字号与色**：同 B2；时间值 `.body` + `monospacedDigit()`。

**状态胶囊**：本页无。

**三态落格**：`S0`；`S1` 地图瓦片灰块；`S2` 未选点 `Next` 禁用；`S3` 到达早于出发 → 行内拦截；坐标越界 → 行内；`S4` 地图不可用 → 手输兜底；`S5` 定位权限拒 → 手输提示；`S6` 不存在。

**禁止项**：到达早于出发前端即拦；无地址联想。

---

### C2 运输方式与可用容量（`/carry/route/capacity`）

**层次**：运输方式单选组 → 容量数值字段 → 单位说明 → `Next`。

**组件**：`Picker(.segmented)`（Car / Bicycle / Walk，配 `car` / `bicycle` / `figure.walk`）+ `TextField`（容量，图标 `cube.box`）+ 主按钮。

**字号与色**：运输方式文字 `.headline`；容量值 `.body` + `monospacedDigit()`；单位 `.caption2` / `textSecondary` 紧跟数值。

**状态胶囊**：本页无。

**三态落格**：`S0`；`S3` 容量 ≤ 0 → 行内拦截；`S1`/`S2`/`S4`/`S5`/`S6` 不存在。

**禁止项**：容量无单位说明不得放行（重量 kg 1 位小数、体积 L，待 §6 #1 确认）。

---

### C3 货物限制（`/carry/route/restrictions`）

**层次**：多选列表（含「不限制」互斥项）→ 已选计数 → 底部 `Publish route`。

**组件**：`Toggle` 列表（**不用自绘 checkbox**，体系组件 7）+ 主按钮。原始线框的圆点选择器属 Material RadioButton，见 §4。

**字号与色**：选项文字 `.body`；已选计数 `.subheadline` / `textSecondary`；「不限制」互斥选中时其余项自动置灰（`textDisabled` + 旁文说明）。

**状态胶囊**：本页无。

**三态落格**：`S0`；`S1` 按钮 disabled + spinner；`S3` `400` 行内，已选全保留；`S4` 提交超时行内重试，草稿保留；`S5` `401` 草稿保留 → 登录 → 回本页；`S2`/`S6` 不存在。

**禁止项**：请求体不含 carrier 用户 ID。

---

### C4 可接任务列表（`/carry/available`）

**层次**：`navigationTitle`「Available」→ 任务卡片列表 → 下拉刷新。

**组件**：`List(.insetGrouped)` + 卡片行 + `chevron.right` + 下拉刷新。

**字号与色**：卡片标题 `.headline` / `textPrimary`；起终点与时间 `.subheadline` / `textPrimary`；容量 `.body` + `monospacedDigit()`；重量/距离带单位。

**状态胶囊**：列表项不显示胶囊（任务均为 `PENDING`，无需重复），但**每项可带 `New matches` 形态的提示只用于寄件方视角**，承运方列表不用该标记。

**三态落格**：`S0`；`S1` **骨架屏**（3 条卡片轮廓）；`S2` 200 + `[]` → 中性空态「No trips to carry right now」+ 辅助「Publish a route and matching parcels will appear here」+ 主操作 `Publish a route`，**非报错样式**；`S3` `500` 列表区故障 + `Retry`，**不清空已加载列表**；`S4` 超时 → 故障态 + `Retry`，**与空态必须是不同组件分支**；`S5` `401` 踢登录；`S6` 不存在。

**禁止项**：**自己的请求必须 100% 不出现**；空结果是正常业务结果。

---

### C5 任务详情（含 C6 409 态，`/carry/available/:requestId`）

**层次**：寄件方信息卡 → 包裹与容量匹配卡 → 起终点与时间 → 报酬（参考价）→ 底部主按钮 `Accept`。

**组件**：卡片组 + 主按钮 `Accept`（`.borderedProminent`）。原始线框的 `Accept Job 189 RM` 是橙色实心且把价格写进按钮，见 §4。

**字号与色**：寄件方名 `.headline`；包裹信息 `.body`；建议价 `.title2` + `monospacedDigit()`；底部署名 `.subheadline` / `textSecondary`。

**状态胶囊**：本单 `PENDING`。

**三态落格**：`S0`；`S1` 首屏骨架屏，`Accept` 点击后**立即 disabled + spinner**；`S3` `500` 故障 + `Retry`；`S4` 超时「Accept timed out. Please try again.」+ **先重新读订单状态再决定是否重发**；`S5` `403`「This is your own request.」或「This request isn't available to this account」→ 回 C4，`404` 回 C4；`S6`（C6）`409` → 「Another carrier already accepted this request.」→ **自动回 C4 并刷新，该条从列表消失**，**不得先本地显示已接受、不得停在已接受**；`S2` 不存在。

**禁止项**：**零取消入口**（含置灰、长按、左滑）；重复点击不产生两个请求。

---

### C7 我的承运（重定向，无独立视觉稿）

同 B8：`/orders?relationship=carried`，视觉规格完全同 O1，仅初始筛选值不同。

---

### C8 任务进度（`/orders/:orderId/progress`）

**层次**：`navigationTitle`「Progress」→ 当前状态胶囊 → 事件流摘要 → **唯一合法下一步按钮** → `Call sender` 次按钮。

**组件**：状态胶囊 + `List` 事件行 + **单个**主按钮（文案随状态变）+ 次按钮。

**按钮文案映射（只看当前状态，只渲染一个）**：

| 当前状态 | 唯一按钮文案 | 目标状态 |
|---|---|---|
| `ACCEPTED` | `Mark as picked up` | `PICKED_UP` |
| `PICKED_UP` | `Mark as in transit` | `IN_TRANSIT` |
| `IN_TRANSIT` | `Mark as delivered` | `DELIVERED` |

原始线框图用了 `Mark as Departed` 且内置五步（Accepted / Arrived at pickup / Goods loaded / Departed / Delivered），见 §4 —— 必须收敛到六值状态机的三段。

**字号与色**：胶囊 `.caption1`；事件时间 `.caption1` / `textSecondary` + `monospacedDigit()`；按钮 `.headline` / `onPrimary`。

**状态胶囊**：当前状态六值之一；推进成功后**胶囊文字立即换、旧按钮消失**。

**三态落格**：`S0`；`S1` 推进按钮 disabled + spinner，**不可连点**；`S3` `400` 非法目标态（前端不该发）/ `500` 行内 + 重试；`S4` 超时行内重试，**先重读状态**；`S5` `403`「This account isn't related to this order.」→ 返回，`404` 回列表；`S6` `409`「This order can no longer be changed.」/「Status has changed.」→ **刷新并重算按钮**；`S2` 不存在。

**禁止项**：**非法下一步不渲染，不是置灰**；**全页零取消入口**；承运方无退出路径。

---

### C9 承运完成（`/orders/:orderId` 的 `DELIVERED` 只读投影）

**层次**：`navigationTitle`「Delivered」→ `Delivered` 胶囊 → 完成时间 → 事件流 → 返回列表按钮。

**组件**：状态胶囊 + `List` 只读事件行 + 次按钮 `Back to orders`。

**字号与色**：胶囊 `success`；完成时间 `.caption1` / `textSecondary` + `monospacedDigit()`。

**状态胶囊**：`Delivered`（`success`）。**不用 `Completed` 一词**。

**三态落格**：`S0` 只读；`S1` 首屏骨架屏；`S3` `500` + `Retry`；`S4` 超时 + `Retry`；`S5` `401`/`403`；`S6` `404` 回列表；`S2` 不存在。

**禁止项**：终态无任何推进/取消按钮；不出现「再来一单」跳转；不出现评分评价。

---

### O1 统一订单列表（`/orders`）

**层次**：`navigationTitle`「Orders」→ 顶层关系分段（`All` / `Sent` / `Carried`）→ 二级分组 Tab（`Pending` / `Active` / `Completed`）→ 列表。

**组件**：`Picker(.segmented)`（关系，**同屏可见可切**）+ 分组 Tab（`.plain` 文字按钮形态，**不是胶囊**）+ `List(.insetGrouped)` + 下拉刷新 + 筛选图标 `line.3.horizontal.decrease`（带 `accessibilityLabel("Filter")`）。

**字号与色**：Tab 文字 `.subheadline`，选中 `primary`，未选 `textSecondary`；列表标题 `.headline` / `textPrimary`；副行 `.subheadline` / `textSecondary`；价格 `.headline` + `monospacedDigit()` 且**单位与数值同一行** `RM 194.90`（不拆两行）。

**状态胶囊**：每行一个，六值之一。**`Completed` 只是 Tab 名，不是状态；胶囊里永远只写 `Delivered` / `Cancelled`。Tab 与胶囊同屏时形态必须不同：Tab 是文字标签，胶囊是胶囊。**

**`hasCandidates` 标记**：只在 `group=Pending` 且 `hasCandidates=true` 的项上、第二行行尾显示。

**三态落格**：`S0`；`S1` **骨架屏**（5 条列表项轮廓），下拉刷新用顶部刷新指示、**不整屏骨架**；`S2` 按筛选给不同文案——`All`→「No orders yet」+ 双引导（`Send a parcel` / `Carry something`）、`Sent`→「No parcels sent yet」+ `Send a parcel`、`Carried`→「No parcels carried yet」+ `Publish a route`；`S3` `500` 列表区故障 + `Retry`，**已加载内容不丢**；`S4` 超时 + `Retry`，**已加载内容不丢**；`S5` `401` 踢登录；`S6` 不存在。

**禁止项**：**单一数据源**，不做两份互不可见的账；筛选条必须能一键切到另一侧；`New matches` 不进 Tab、不参与筛选、不可点；不出现 `Matched` 作状态。

---

### D1 个人中心（`/me`）

**层次**：`navigationTitle`「Me」→ 资料区（头像 / 显示名 / 邮箱，**不可点编辑**）→ 两张汇总卡（我寄出的 N 单 / 我承运的 M 单）→ 登出行。

**组件**：头像 `person.crop.circle`（`.title3` 尺寸）+ 汇总卡两枚 + `List` 行 `Log out`（图标 `rectangle.portrait.and.arrow.right`）。

**字号与色**：显示名 `.headline` / `textPrimary`；邮箱 `.subheadline` / `textSecondary`；汇总数字 `.title2` + `monospacedDigit()` / `textPrimary`；汇总标签 `.caption1` / `textSecondary`；登出文字 `danger`。

**状态胶囊**：本页无。

**三态落格**：`S0`；`S1` 汇总卡骨架；`S2` 汇总为 0 → **正常显示 `0`，不显示空态、不画插画**；`S3` `500` 汇总失败 → 汇总卡显示 `—` + `Retry`，其余入口仍可用；`S4` 超时同上；`S5` `401` 踢登录；`S6` 不存在。

**禁止项**：**不出现「Edit profile」行**、**不出现「Change password」行**（无接口，原始线框 Figure 4.16(a)(b) 两者都有，必须删，见 §4）；不放评分、不放推送开关；不出现「Sender / Carrier enabled」这类身份标签。

---

## 3.9 本期不实现的三页（A4 / D2 / D3）——不出稿

这三页**保留编号作追溯锚点，但不产出任何视觉稿**。依据体系 §0 总则 3「零死入口」、体系 §12 #8、`gap-decisions` §2.2。

| 编号 | 页面 | 不实现的原因 | 界面上的处置 | 原始线框里有吗 |
|---|---|---|---|---|
| **A4** | 找回密码 | 契约无 `POST /auth/password/reset-request` | A3 登录页底部**不出现 `Forgot password`** | **有** —— Figure 4.10(a) 完整 UI 里就有这一行，必须删 |
| **D2** | 编辑资料 | 契约无 `GET/PATCH /users/me` | D1 个人中心**不出现 `Edit profile` 行**；资料区不可点 | **有** —— Figure 4.16(a)(b) 的 `Profile` 页与 `Save changes` 按钮，必须整页删除 |
| **D3** | 修改密码 | 契约无 `POST /auth/password/change` | D1 个人中心**不出现 `Change password` 行** | **有** —— Figure 4.16(a)(b)(c) 的 `Reset password` 入口与整页，必须删除 |

**处置口径（三条都不能松）**：

1. **不是置灰、不是「暂未开放」、不是说明态** —— 界面上彻底不存在这个入口。说明态等于给了一个点了没用的东西。
2. **不注册路由** —— `NavigationStack` 的 `enum Route` 里没有这三个 case，深链也进不去。
3. **全应用检索不到「Forgot password」「Change password」「Edit profile」三个文案**（这是测试门禁，见 STATE-MATRIX §0.1）。

**这条对视觉的直接后果**：我出稿时 D1 只有「头像 + 显示名 + 邮箱 + 两张汇总卡 + 登出」，A3 只有「邮箱 + 密码 + Sign in + Create account」。**原始线框多出来的那几行不能照着画**，见 §4.2 的 4.16 行。

---

## 4. 报告原始线框图 → iOS 替换清单

> 逐张核对 `GRP08.MengZuze.pdf` 第 111–140 页（Figure 4.10–4.16）。Figure 4.17 是管理端 **Web** 界面（HTML/CSS/JS），不在移动端范围，不在本节。
> 行文中「必须删」= 违反设计体系或契约，不是换控件；「替换」= 换 iOS 对应物。

### 4.1 按控件的 Android → iOS 替换（全图通用）

| # | 原始线框里的东西 | 出现位置 | 判定 | iOS 对应物 |
|---|---|---|---|---|
| A-01 | **底部导航栏：`Home` / `Orders` / `Mine` 三个 Tab，整条是一个浅灰胶囊容器** | 4.11(a–b)、4.14(a–b)、4.13(a–b)、4.15(a–b)、4.16(a–c) | **Material `BottomNavigationView`** | iOS `TabView`，**4 个根 Tab**：`Send`(shippingbox) / `Carry`(car) / `Orders`(list.bullet.rectangle) / `Me`(person.crop.circle)。高度由系统决定，不自定义，不做胶囊容器 |
| A-02 | **顶部胶囊式标题栏 `Freight`（居中、圆角胶囊）** | 4.11(a–b)、4.14(a–b) | **Material `CenterAlignedTopAppBar` + Chip** | `NavigationStack` + `.navigationTitle("Parcel")` + `.toolbar`，**不自绘标题栏** |
| A-03 | **`Sender` / `Carrier` 分段，带蓝色滑动 pill 高亮** | 4.11(a–b)、4.14(a–b)、4.13(a–b)、4.15(a–b) | **Material 3 `SegmentedButton`** | ① 控件层换 `Picker(.segmented)`；② **更重要**：这个分段与 IA 冲突——`Send` / `Carry` 是**两个并列根 Tab**，不是页内切换。页内不再出现该分段 |
| A-04 | **一大片圆角 Chip（`Motorcycle` `Car` `Small` `4-Wheel` `Van` `Medium` `Large` `Iveco` `Micro Cargo` `Light Cargo` `3.8m` `5.2m` `6.2m` `6.8m`）** | 4.11(a–b)、4.14(a–b) | **Material `FilterChip`** | 合并为 `Picker(.menu)`（选项 > 5）或 `Picker(.navigationLink)`；`Picker(.segmented)` 只用于 2–4 项 |
| A-05 | **下拉浮层带阴影、选中项浅蓝底** | 4.11(b)、4.14(b) | **Material `DropdownMenu`** | iOS `Menu` / `Picker(.menu)`，系统自带 |
| A-06 | **自绘圆圈单选（`Available for shared delivery` 左侧空心圆）** | 4.14(c) | **Material `RadioButton`** | `Toggle` 列表 或 `Picker(.segmented)`；**不自绘 radio** |
| A-07 | 密码字段下方的**灰色实心进度方块** | 4.10(b) 线框 | **Android `ProgressBar` 占位** | `ProgressView`，或按钮内 spinner |
| A-08 | **三列滚轮选择（`Today/Tomorrow` + `Pickup time` + `Minute`）** | 4.12(a–b) | **Material 日期/时间滚轮** | `DatePicker(.graphical)` 或 `.compact`；用 `Picker(.segmented)` 切 `Exact time` / `Time window` |
| A-09 | 输入框**灰底大圆角（≈14pt）填充**，无描边 | 4.10、4.16 | **Material `OutlinedTextField` / `FilledTextField` 变体** | `.textFieldStyle(.roundedBorder)`，圆角 8，描边 `outline` |
| A-10 | 按钮**全胶囊（≈26pt 圆角）** | 4.10、4.11、4.13 | **Material `Button` 圆角** | 圆角 12，`.continuous` |
| A-11 | 卡片**层层投影** | 4.11(a)、4.13(b) | Material elevation | iOS `List(.insetGrouped)` / `.background(surface)` + 12 圆角，**不靠阴影分层** |
| A-12 | 左上 `<` 细线返回箭头 | 4.10(b)、4.11(c–d)、4.14(c–f)、4.15(c–f)、4.16 | Material back arrow | `NavigationStack` 系统返回键（`chevron.left` + 上一页标题），行为与手势一致 |
| A-13 | **底部抽屉带顶部拖拽横条 + 右上 `×`** | 4.12(a–b)、4.13(d)、4.15(d) | Material `BottomSheet` | `.sheet` + `.presentationDetents`；**B10 取消确认改用 `.alert`**（体系 §5 组件 12） |
| A-14 | 底部**固定操作条**（`L Schedule` + `Pay Amount`）悬浮在内容上 | 4.11(d)、4.12(d) | Material bottom bar | `.safeAreaInset(edge: .bottom)`，不硬编码 padding |
| A-15 | 状态词 **`Completed` / `In Service` / `Active`** | 4.13(b)、4.15(b) | **不是六值状态** | 换 `Delivered`（完成）/ `In transit`（进行中）；`Active` 只是 O1 的分组 Tab 名，不进胶囊 |
| A-16 | 列表价格**拆两行**（`RM` 上、`194.90` 下） | 4.13(b)、4.15(b) | 排版缺陷 | 一行 `RM 194.90` + `.monospacedDigit()` |
| A-17 | **圆形彩色头像**（蓝/绿/橙底 + 姓名缩写） | 4.12(c)、4.13(e)、4.15(c)(e) | 引入 3 个语义外色 | `person.crop.circle.fill` 单色（`textSecondary`），或纯文字缩写 + `outline` 底；**一屏不出现 3 个不同底色** |
| A-18 | 空态插画：灰圆 + 单据线稿，居中 | 4.13(a)、4.15(a) | 结构对，尺寸未定 | 统一 120 × 120 线性，`@ScaledMetric`，色 `textSecondary` |
| A-19 | `Search` 胶囊搜索框 | 4.13(a–b)、4.15(a–b) | Material `SearchBar` | `.searchable`（系统搜索框） |
| A-20 | `LIVE` 徽章（红色小胶囊） | 4.15(f) | 实时语义 | **删除**（无实时推送/无实时追踪） |

### 4.2 按图逐张核对结论

| 图 | 页 | 必须替换 | 必须删除（违反体系或契约） |
|---|---|---|---|
| **4.10(a)** | A1 欢迎 | 蓝色实心主按钮 → `.borderedProminent` + `tint(primary)`；灰底大圆角输入框 → `.roundedBorder`；胶囊圆角按钮 → 12pt；A-09/A-10 | — |
| **4.10(b)** | A2 注册 | A-07 进度块 → `ProgressView`；A-12 返回 | 输入框 label 只写在框内（iOS 需独立 label，不能只用 placeholder） |
| **4.11(a)** | B1 包裹 | **A-01 三 Tab → 四 Tab**；A-02 胶囊标题栏 → `.navigationTitle`；**A-03 `Sender`/`Carrier` 页内分段 → 根 Tab**；A-04 Chip 群 → `Picker`；A-10/A-11 | 无 |
| **4.11(b)** | B1 包裹 | A-05 下拉浮层 → `Menu` | 无 |
| **4.11(c)** | B2 起终点 | A-13 底部抽屉 → `.sheet`；橙色 `Confirm` → `primary` | 无 |
| **4.11(d)** | B4 复核 | A-14 固定底条 → `.safeAreaInset` | 🔴 **`Pay Amount` 按钮 → 全部删除**（体系禁用词 `Pay`、无支付流程）；改为 `Suggested price` + `Paid in cash on delivery`，无付款按钮 |
| **4.12(a)** | B3 时间窗 | **A-08 三列滚轮 → `DatePicker`**；A-13 抽屉 | 无 |
| **4.12(b)** | B3 时间窗 | 同 4.12(a) | 无 |
| **4.12(c)** | B5 候选 | A-17 彩色头像；`96% match` 徽章 → `.caption1` 文字，不在列表给分（分数只在 B6） | 🔴 **`Request` 按钮与底部 `Confirm carrier` → 全部删除**（分配权不在寄件方，IA §5.2 B6 禁止） |
| **4.12(d)** | B4 复核 | A-14 | 🔴 **`Pay Amount 168 RM` → 删除** |
| **4.13(a)** | O1 列表 | **A-01 三 Tab → 四 Tab**；A-19 搜索 → `.searchable`；A-03 分段 → `Picker(.segmented)`（仅关系筛选） | 🔴 **`Switch account` → 删除**（无两套账号，IA §3.2 第 7 条） |
| **4.13(b)** | O1 列表 | **A-15 `Completed` / `In Service` → `Delivered` / `In transit`**；A-16 价格拆行 → 单行 | 🔴 **`In Service` 绿色 → 状态色用 `progress` 琥珀**（进行中不是完成）；`Completed` 是禁用词 |
| **4.13(c)** | B9 详情 | A-17 头像 | 🔴 **`Cancel Order` 在 `Order Completed` 终态页 → 删除**（终态无取消）；🔴 **`Paid in full` / `Paid by card on arrival` → 删除并改写 `Paid in cash on delivery`**（体系 §12 #1 无支付）；🔴 `Order Completed` 标题 → `Delivered`；🔴 `The platform has you covered` 无接口支撑 → 删除 |
| **4.13(d)** | B10 取消 | **A-13 底部抽屉 → `.alert`**；红色 `Confirm Cancel` → `.destructive` role | 无 |
| **4.13(e)** | B9 追踪 | — | 🔴 **`18 min to pickup · 12.4 km away` 实时 ETA → 删除**（体系 §12 #2 无实时车辆追踪，改静态路线图）；进度条 `Accepted/Pickup/In transit/Drop-off` 四步 → 收敛为六值状态 |
| **4.14(a)(b)** | C1 路线 | 同 4.11(a)(b) | 无 |
| **4.14(c)** | C3 限制 | **A-06 自绘单选 → `Toggle`**；Chip → `Picker`；橙色 chip 描边 → `outline` | — |
| **4.14(d)** | C1 确认 | A-13 抽屉 | 无 |
| **4.14(e)** | C4 列表 | `View` 按钮 → `chevron.right` 整行可点 | 无 |
| **4.14(f)** | C5 详情 | A-17 头像；`Sender Bid` / `No extra fees` → 建议价语义（无议价接口） | `Accept Job 189 RM` 把价格写进按钮 → 改为 `Accept`，价格另起一行 |
| **4.15(a)** | O1 承运 | A-01 三 Tab → 四 Tab | 🔴 **`Switch account` → 删除** |
| **4.15(b)** | O1 承运 | A-15 状态词；A-16 价格；A-01 | 🔴 **`+ RM 168.00` 收益 / `Earnings settled` → 删除**（无钱包、无余额、无结算） |
| **4.15(c)** | C9 完成 | A-17 头像 | 🔴 **`Cancel Order` → 删除**（承运方零取消入口，IA §3.2 第 6 条，体系 §12 #6）；🔴 **`Settlement completed` / `Paid to carrier wallet` → 删除**（`Wallet` 是禁用词）；🔴 `Order Completed` → `Delivered` |
| **4.15(d)** | 承运取消 | — | 🔴 **整张图删除**：承运方不存在取消动作（契约里没有），不画按钮、不画抽屉、不留置灰 |
| **4.15(e)** | C8 进度 | — | 🔴 **`Navigate to pickup · 12.4 km / 18 min` 实时导航 + `Start Navigation` → 删除**（无实时追踪、不跳外部导航） |
| **4.15(f)** | C8 进度 | — | 🔴 **`LIVE` 徽章 → 删除**；🔴 **五步进度 `Accepted / Arrived at pickup / Goods loaded / Departed / Delivered` → 收敛为三段**（`ACCEPTED`→`PICKED_UP`→`IN_TRANSIT`→`DELIVERED`）；`Mark as Departed` → `Mark as in transit`；`Call Sender` 保留（作用于本机拨号，非接口） |
| **4.16(a)(b)(c)** | D1 / D2 / D3 | 底部三 Tab → 四 Tab；`Log out` 红描边 → `danger` 文字 + `rectangle.portrait.and.arrow.right` | 🔴 **`Reset password` 入口与整页 → 删除**（无接口，A4/D3 不画）；🔴 **`Profile` 编辑页与 `Save changes` → 删除**（无 `PATCH /users/me`，D2 不画）；🔴 **`Sender / Carrier enabled` 身份标签 → 删除**（无身份概念，IA §3.2 第 5 条） |
| **4.17** | 管理端 | — | 不适用：**Web 界面（HTML/CSS/JS）**，不在 iOS 范围 |

### 4.3 统计

- 逐张核对了 **7 个图号（Figure 4.10 – 4.16）共 30 个子图**：4.10 a–b（2）+ 4.11 a–d（4）+ 4.12 a–d（4）+ 4.13 a–e（5）+ 4.14 a–f（6）+ 4.15 a–f（6）+ 4.16 a–c（3）。Figure 4.17 的 10 个子图是 **Web 管理端（HTML/CSS/JS）**，不在 iOS 范围，已排除。
- **Android 特有控件 20 类**（A-01 – A-20），其中 **5 类会直接导致 iOS 上观感错误**（A-01 三 Tab 底栏、A-02 胶囊标题栏、A-03 页内 `Sender`/`Carrier` 身份分段、A-08 三列滚轮、A-13 底部抽屉），已逐页标出替换物。
- **必须删除的条目 22 处**（按上表 🔴 标记逐条数，分布 13 行），归为 6 类根因：① 支付/钱包/结算类；② 承运方取消；③ 无接口的密码/资料入口；④ 身份切换与身份标签；⑤ 实时追踪与实时 ETA；⑥ 状态词违规（`Completed` / `In Service` / `LIVE`）。**这 22 处里任何一处照抄进设计稿都会被体系 §13.2 打回。**

---

## 5. 深色模式专项（全页通用，只列易错处）

| # | 场景 | 浅色 | 深色 | 为什么必须分开写 |
|---|---|---|---|---|
| D-01 | **主按钮** | `primary` 底 + `onPrimary` 字 | `primary` 底 + **`onPrimary` 字** | 深色 `primary` 是亮青绿，白字只有 1.86:1 |
| D-02 | 次按钮描边 | `primary` 描边 + `primary` 字 | 同 token，系统自动反色 | 不自绘描边 |
| D-03 | 卡片底 | `surface` | `surface`（比页面底高一档） | 深色不用纯黑 |
| D-04 | 状态胶囊 | 浅底 + 深字 | **深底 + 亮字，靠文字色区分** | 深色胶囊底与页面底对比 1.1–1.5:1 是刻意的 |
| D-05 | `PICKED_UP` / `IN_TRANSIT` | 同 `progress` 系 | 同 `progress` 系 | **只靠文字区分，色觉障碍下不可分** |
| D-06 | 错误提示 | `danger` 字 + 图标 | `danger` 字 + 图标 | **不只靠红，必须配图标 + 文字** |
| D-07 | Toast | 自绘 | 同 token | 不写第二套样式表 |
| D-08 | 空态插图 | 线性 `textSecondary` | 同一套图，不另画 | 用 token 自动适配 |

**验收**：每个交付页必须附**同页深色截图**（体系 §13.1）。深色主按钮出现白字 = 打回。

---

## 6. Dynamic Type 与 AX 大字号验收

### 6.1 必验档位

`xSmall` → `xxxLarge` 七档 + **AX1 → AX5** 五档。每页至少提交 **默认字号 / AX3 / AX5 × 浅色 + 深色** 四张同屏截图。

### 6.2 逐页重点（按使用 `DT-01 ~ DT-10` 编号）

| 页 | 对应的 DT 项 | 本页重点 |
|---|---|---|
| A1 | DT-03 | `.largeTitle` 在 AX5 允许换行，**不缩小字号** |
| A2 / A3 | DT-05、DT-07 | 按钮文字不裁切；字段 label 与输入值在 AX3 起改**上下排布** |
| B1 / C2 | DT-09 | 尺寸与重量列 `monospacedDigit()` 必须仍对齐 |
| B3 / C1 | DT-05 | `DatePicker` 内文字不裁切 |
| B5 / C4 / O1 | DT-04、DT-06 | 列表行高随字号自增；`New matches` 圆点用 `@ScaledMetric` 同步放大 |
| B6 / B9 / C5 / C8 / C9 | DT-02、DT-06 | 卡片不被撑破；状态胶囊随 `.caption1` 增长，**不写死高度** |
| B10 | DT-05 | `.alert` 按钮文字不裁切 |
| B11 | DT-04 | 时间线节点与文字不重叠 |
| D1 | DT-02 | 汇总卡数字放大后不换行溢出 |

### 6.3 AX 三条硬约束

1. **`dynamicTypeSize >= .accessibility1` 时，所有「标签 + 值」左右排布改为上下排布**（体系 §3.4）。
2. **主标题、按钮文字、状态文字绝不允许截断**；允许 `…` 的只有列表副标题（单行）与时间戳。
3. **`@ScaledMetric` 用于**：空态插图（120 基准）、`hasCandidates` 圆点（12 基准）、图标按钮热区。图片与图标不写死像素。

**验收口径**：AX5 + 深色组合是最容易翻车的一格（DT-10），必须单独出图。

---

## 7. 图标与切图资源清单

| 资源 | 形态 | 规格 | 备注 |
|---|---|---|---|
| Tab 图标 ×4 | SF Symbols | 系统默认尺寸 | `shippingbox` / `car` / `list.bullet.rectangle` / `person.crop.circle`，选中 `.fill` |
| 字段前缀图标 | SF Symbols | `.imageScale(.medium)` | `envelope` / `lock` / `mappin.circle` / `ruler` / `scalemass` / `cube.box` / `calendar` / `clock` / `banknote` |
| 列表披露 | SF Symbols | 系统默认 | `chevron.right` |
| 状态/操作图标 | SF Symbols | `.title3` | `checkmark` / `arrow.right.circle` / `arrow.clockwise` / `line.3.horizontal.decrease` / `rectangle.portrait.and.arrow.right` |
| 错误/成功 | SF Symbols | `.title3` | `exclamationmark.circle` / `checkmark.circle` / `exclamationmark.triangle`（超时，与空态 `magnifyingglass` **必须不同**） |
| 空态插图 ×7 | **自绘 SVG → PDF 矢量** | 120 × 120，线性，`textSecondary` 单色 | B5 / C4 / O1×3 / B11 / B6 各一张，**不共用同一张** |
| 品牌 logo | **自绘矢量** | 高度按 `.largeTitle` 行高对齐 | 不用 SF Symbol，不图标化 |

**版本约束**：全部图标必须 SF Symbols **4.0 及以上**（iOS 16 可用）。若某项只有 5.x 图标（iOS 17+），提供 iOS 16 降级方案或换 4.0 内已有图标 —— 这一条需在开发核对时逐项确认（见 §8）。

**无障碍**：每个图标必须带 `accessibilityLabel`，纯装饰标 `accessibilityHidden(true)`。**图标不单独承载语义。**

---

## 8. 待开发确认的细节

| # | 项 | 影响 | 我的临时口径 |
|---|---|---|---|
| 1 | **容量单位**（kg / g、L / cm³）全站未定 | B1、C2、B5/C4 列表的容量展示 | 重量 `kg`（1 位小数）、体积 `L`；单位一改两处同步改 |
| 2 | **SF Symbols 4.0 是否全覆盖** §7 清单里 20 个符号 | 若某符号仅 5.x 可用，需降级或换图 | 按 4.0 清单出，开发逐项核对后回执 |
| 3 | **`magnifyingglass` 与 `exclamationmark.triangle` 的图标位是否同尺寸同位置** | `S2` 与 `S4` 的可辨识度 | 两者同 48 × 48 图标位，但**形状、颜色、文案三者全不同** |
| 4 | **空态插图 7 张是否由我绘制矢量源文件** | 交付形态 | 我出 SVG + PDF 两版，开发直接 `Image("b5-empty")` 引用 |
| 5 | **深色 `primaryContainer` 用于选中卡片时，文字是否仍够对比** | 选中态卡片可读性 | 选中卡片底用 `primaryContainer`，字仍用 `textPrimary`，不用 `primary` |
| 6 | **`hasCandidates` 圆点在 AX5 下是否会挤压列表第二行** | DT-06 | 圆点 `@ScaledMetric` 上限建议 12→最大约 37pt，若挤压则第二行改为纵向堆叠（需开发确认可行性） |
| 7 | **`.alert` 内的说明文字能否承载订单起终点摘要**（原 4.13(d) 抽屉里有 `A → B` 一行） | B10 信息量 | 临时：`.alert` message 内放「起终点 + 状态影响」两行；若系统 alert 排版不佳，改 `.confirmationDialog` |
| 8 | **静态路线图由谁提供**（地图截图 vs 后端瓦片） | B2/C1/B6/B9 的地图区 | 临时按「后端返回静态图 URL + 前端叠起终点标记」；无图时走灰色占位块 |

---

## 9. 交付节奏

1. **本文件（规格）→ Lead 设计审**。审的是：铁律 1–3 是否遵守、25 页是否齐、§4 替换清单是否漏项。
2. 规格过审后再开**高保真稿**：每页 × 5 态 × 深浅色 × AX3/AX5，共约 25 × 4 = 100 张关键帧，另加 7 张空态插图源文件与图标清单。
3. 高保真稿评审点：深色主按钮白字（D-01）、`PICKED_UP`/`IN_TRANSIT` 文字区分（D-05）、`S2`/`S4` 组件分支不同（B5/C4）、承运方零取消（C8/C9/D-04）、无死入口（A3/D1）。

---

## 变更记录

| 版本 | 日期 | 变更 |
|---|---|---|
| v1.0 | 2026-12-08 | 首版。25 页逐页规格（层次/组件/字号与色/状态胶囊/三态落格/禁止项）；三条标注铁律；13 token 与 9 档语义字号落地口径；深色模式 8 项易错处；Dynamic Type 与 AX 逐页验收；图标与切图清单；**并附报告 Figure 4.10–4.16（30 个子图）的 Android → iOS 替换清单：20 类 Android 特有控件、22 处必须删除项**。 |
| v1.1 | 2026-12-10 | **Owner 裁决**：新增 **H-01 首页**（`/home`），页内分段 `Send` / `Carry` 切换两套内容。写明分段控件规格（两段等宽、选中段浮起、高度走 `AppSpacing.xs` token、只认点击不做横滑手势）与 `AppSegmentedControl` 原语的逐项对应关系；写明两段内容差异（Send 段 → B1、Carry 段 → C1）与八个禁止项。同步头部覆盖范围为「28 条编号 + H-01 / 实现 26 页」。**原 25 页规格一字未改**。上游依据 `IA-FLOW.md` 升到 v0.3（§2.4 已改为「有首页 + 页内分段」，§3.2 第 2 条改为「允许页内分段但禁止身份语义文案」）。 |
