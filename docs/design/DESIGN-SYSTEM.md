# Onway 设计系统 DESIGN-SYSTEM v1.0（定稿）

> ## ⚠️ 部分内容已作废（2026-12-08）
>
> 本文 §1（13 个色彩 token）与 §6.1（六状态胶囊底色表）**已被推翻**。
>
> 现行定稿是 **5 个色相 + 图标区分状态**，见 [UIKIT-MAPPING.md](UIKIT-MAPPING.md)。
> 原因不是审美偏好：调研 Grok / Grab / Uber / Linear / Notion / Things 3 / Vercel
> 七款产品，没有一款用彩虹状态色，六款只有 1 个品牌色。根因不是「颜色太多」，
> 是**让颜色承担了区分职责**。
>
> 其余章节（字号、间距、圆角、对比度实测、无障碍）仍然有效。


| 项 | 值 |
|---|---|
| 版本 | **v1.0 定稿** |
| 作者 | Lead 设计 |
| 日期 | 2026-12-08 |
| 状态 | **冻结**。视觉出高保真稿的唯一依据 |
| 平台 | **iOS only**，原生 Swift / SwiftUI（W5 已签字锁定） |
| 最低版本 | iOS 16+ |
| 画板 | iPhone 14/15 基准 390 × 844 pt（@3x 导出 1170 × 2532 px） |
| 上游依据 | `DESIGN-BRIEF.md` v0.2、W4（状态机裁定）、W5（框架决定）、W9（iOS 字号与组件裁定） |
| 本文件效力 | 与上游冲突时以本文件为准；本文件未覆盖的，回 `DESIGN-BRIEF.md` |

**一句话**：本文件是 iOS 原生规范，不是跨平台折衷。所有尺寸都是 pt，所有颜色都是语义 token，所有字号都是 SwiftUI 语义样式。

---

## 0. 三条不可违反的总则

1. **零自定义字号。** 9 档全部用 SwiftUI 语义样式（`.largeTitle` … `.caption2`），禁止 `Font.system(size:)` 硬编码任何数值。理由：写死尺寸不跟随 Dynamic Type，用户开大字模式必失真。
2. **零体系外色值。** 13 个语义 token 之外，任何一次性取色（含「就这个卡片调浅一点」）一律打回。
3. **零死入口。** 没有接口支撑的功能不画入口，不画置灰按钮，不画「暂未开放」占位。已裁定不画：A4 找回密码、D3 修改密码、评价（B9/C9）。

---

## 1. 色彩 token（13 个，浅色 / 深色双套）

色彩与平台无关，数值沿用 `DESIGN-BRIEF.md` v0.2，**不改**。本节补齐深色值。

### 1.1 浅色 Light

| Token | 值 | 用途 | 白底对比度 |
|---|---|---|---|
| `primary` | `#0F766E` | 主按钮、选中态、链接、品牌 | **5.47:1** |
| `primaryContainer` | `#CCFBF1` | 浅底强调块、选中卡片背景 | — |
| `onPrimary` | `#FFFFFF` | 主色上的文字 | 5.47:1（对 `primary`） |
| `surface` | `#FFFFFF` | 卡片、弹层 | — |
| `background` | `#F7F8F8` | 页面底色 | — |
| `outline` | `#E5E7EB` | 分割线、输入框描边 | 1.21:1（装饰性，非文字） |
| `textPrimary` | `#111827` | 正文主文字 | **17.74:1** |
| `textSecondary` | `#6B7280` | 副标、辅助说明 | **4.83:1** |
| `textDisabled` | `#9CA3AF` | 禁用 | 2.54:1（WCAG 对禁用控件豁免） |
| `success` | `#15803D` | 已完成 / DELIVERED | **5.02:1** |
| `progress` | `#B45309` | 进行中 / IN_TRANSIT | **5.02:1** |
| `danger` | `#B91C1C` | 错误、取消、冲突 | **6.47:1** |
| `info` | `#1D4ED8` | 提示、可重试、`hasCandidates` 标记 | **6.70:1** |

### 1.2 深色 Dark

页面底 `#121212`，卡片 `#1C1C1E`（跟随 iOS 系统层级）。

| Token | 深色值 | 对 `#121212` | 对 `#1C1C1E` |
|---|---|---|---|
| `primary` | `#2DD4BF` | **10.06:1** | 9.14:1 |
| `primaryContainer` | `#0B3B36` | 1.68:1（底色，非文字） | 1.51:1 |
| `onPrimary` | `#04211D` | — | **9.09:1**（对 `#2DD4BF`） |
| `surface` | `#1C1C1E` | — | — |
| `background` | `#121212` | — | — |
| `outline` | `#3A3A3C` | 1.65:1（装饰性） | 1.50:1 |
| `textPrimary` | `#F5F5F7` | **17.21:1** | 15.63:1 |
| `textSecondary` | `#A1A1A6` | **7.28:1** | 6.61:1 |
| `textDisabled` | `#5A5A5F` | 2.73:1（豁免） | 2.51:1 |
| `success` | `#4ADE80` | **10.75:1** | 9.76:1 |
| `progress` | `#FBBF24` | **11.22:1** | 10.19:1 |
| `danger` | `#F87171` | **6.77:1** | 6.15:1 |
| `info` | `#60A5FA` | **7.37:1** | 6.69:1 |

### 1.3 深色模式的一条硬规矩（必须照做）

**`primary` 在深色下是亮青绿 `#2DD4BF`，所以 `onPrimary` 不能是白字。** 白字对 `#2DD4BF` 只有 **1.86:1**，直接不可读。

- 深色主按钮 = 底 `#2DD4BF` + 字 `#04211D`（**9.09:1**）
- 禁止在深色模式沿用浅色的「青绿底 + 白字」组合
- 这条不写进代码就是必挂项，视觉出稿时必须标出

> ### ⚠️ 实现与本节不一致，这是刻意的（2026-12-12）
>
> **实际代码用的是「深浅反相」：浅色黑底白字 / 深色白底黑字。**
> 与本节写的「深色青绿底」不同，原因：
>
> | 来源 | 深色主按钮 |
> |---|---|
> | `DesignPreview/Screens/*`（用户指定的视觉基准） | `DKPrimaryButton` 用 `Color.primary` + `Color(.systemBackground)` → **白底黑字** |
> | 本节 | `#2DD4BF` 青绿底 + `#04211D` 字 |
> | 改之前的代码 | `#1F2937` 深灰底 + 白字 → 对页面底仅 **1.28:1** |
>
> 上一版代码为了「不让纯黑陷进背景」选了 `#1F2937`，但实测 1.28:1
> 连 WCAG 1.4.11 对非文本组件要求的 3:1 都不到，主按钮看起来像禁用态。
>
> **用户裁定以 `DesignPreview` 为准**，所以改成反相。本节保留作为备选方案：
> 若将来要走品牌青，需要同步改 `AppColor.primaryActionFill/Label` 与本节的说明，
> 不能只改一边。

### 1.4 用色规则

- 状态**不得只靠颜色**表达，每个状态色必须配文字或图标（报告 4.7.6 的 HCI 要求）。
- 同一屏不使用两个以上语义色做强调。
- 所有对比度为**实测值**（WCAG 相对亮度公式）。正文与副标全部达 AA（≥4.5:1）。

---

## 2. 字号：9 档全系统语义样式（零自定义）

依据 W9 裁定。**尺寸列仅供参考核对，实现时只写语义样式名，不写数值。**

| # | 语义 | SwiftUI 样式 | 尺寸 | 字重 | 默认行高 | 用途 | Dynamic Type |
|---|---|---|---|---|---|---|---|
| 1 | Display | `.largeTitle` | 34 | Regular | 41 | **仅欢迎页品牌字**（A1） | ✅ |
| 2 | Title Large | `.title2` | 22 | Regular | 28 | 页面主标题 | ✅ |
| 3 | Title | `.title3` | 20 | Regular | 24 | 区块标题 | ✅ |
| 4 | Headline | `.headline` | 17 | **Semibold** | 22 | 列表主行、卡片标题 | ✅ |
| 5 | Body | `.body` | 17 | Regular | 22 | 正文、表单值、消息 | ✅ |
| 6 | Callout | `.callout` | 16 | Regular | 21 | 次要正文 | ✅ |
| 7 | Subheadline | `.subheadline` | 15 | Regular | 20 | 辅助说明 | ✅ |
| 8 | Caption | `.caption1` | 12 | Regular | 16 | 标签、时间戳 | ✅ |
| 9 | Caption 2 | `.caption2` | 11 | Regular | 13 | 极小标注、单位后缀 | ✅ |

### 2.1 相对 v0.2 的改动（复审时对照用）

| v0.2 旧值 | v1.0 新值 | 原因 |
|---|---|---|
| Display 32 / 600 | `.largeTitle` 34 / Regular | 有系统值就用系统值，不自定义 |
| Headline 24 / 600 | `.title2` 22 / Regular | 24 无系统样式，降到 22 保留层级差 |
| Title Large 20 / 600 | `.title3` 20 / Regular | 尺寸不变，改用语义样式 |
| Title 17 / 500 | `.headline` 17 / Semibold | 尺寸不变；HIG 的 headline 就是 semibold |
| Body Large 16 / 400 | `.callout` 16 / Regular | 尺寸不变，改用语义样式 |
| Body 14 / 400 | **`.body` 17 / Regular** | **14 无系统样式且偏离 HIG 正文基准 17** |
| Label 12 / 500 | `.caption1` 12 / Regular | 尺寸不变；字重降到 Regular 换取可读性 |

### 2.2 字重规则

- 只使用系统样式自带字重，**不再单独指定 400/500/600**。需要强调时用 `.bold()`（下拉到 Bold 变体）或 `.fontWeight(.semibold)`，但**同一元素不叠加两级**。
- **不用 `.heavy` / `.black` / 斜体**。
- 层级靠字号区分，不靠字重堆叠：单屏字号层级不超过 **4 级**。

### 2.3 数字与单位

- 价格、重量、距离、时间、容量一律用**等宽数字**：`Font.monospacedDigit()`。
- 单位与数值**永远同显**，不省略：`2.5 kg`、`30 × 20 × 10 cm`、`RM 12.50`、`12 Dec 2026, 14:30`。
- 数字不对齐会导致列表滚动时抖动，这条不是审美问题。

---

## 3. Dynamic Type 验证清单

最低支持 iOS 16，跟随系统字号。**每个字号档必须在 AX 最大字号下验证。**

### 3.1 系统字号档位（HIG）

| 档位 | 说明 |
|---|---|
| xSmall – xxxLarge | 常规 7 档 |
| AX1 – AX5 | 无障碍 5 档（最大约 3.1× 基准） |

### 3.2 逐档验证清单（视觉与测试共用）

| # | 验证项 | 通过标准 | 不通过表现 |
|---|---|---|---|
| DT-01 | 9 档字号在 xSmall→xxxLarge 均无裁切 | 文字完整显示，不出现 `…` 截断 | 标题被砍字 |
| DT-02 | 9 档字号在 AX1→AX5 均可读 | 无重叠、无溢出卡片边界 | 卡片被撑破 |
| DT-03 | `.largeTitle` 在 AX5 下仍完整 | 允许换行，不缩小字号 | 品牌字被压成小字 |
| DT-04 | 列表行高随字号自增 | 行高 ≥ 内容高度，不压字 | 两行文字重叠 |
| DT-05 | 按钮内文字不裁切 | 换行或按钮增高 | `Accept` 被截成 `Acce…` |
| DT-06 | 状态胶囊随字号自适应 | 胶囊宽度/高度自动增长 | 胶囊文字溢出边界 |
| DT-07 | 表单标签与输入值不重叠 | 上下排布可切换 | 标签压住输入框 |
| DT-08 | 底部 Tab 标签不裁切 | Tab 高度自适应或标签换行 | Tab 文字被切 |
| DT-09 | 等宽数字仍对齐 | `monospacedDigit()` 生效 | 价格列参差 |
| DT-10 | 深色 + AX5 组合可用 | 两项叠加仍无裁切 | 只在浅色测过 |

### 3.3 布局约束

- **禁止固定高度装文字。** 所有含文字的容器用 `minHeight` 或由内容撑开。
- 允许截断的只有：列表副标题（单行 `lineLimit(1)` + `…`）、时间戳。**主标题、按钮文字、状态文字绝不允许截断。**
- 多行文字用 `.fixedSize(horizontal: false, vertical: true)` 保证纵向撑开。
- 图片/图标用 `@ScaledMetric` 跟随字号，不用固定像素。

### 3.4 一条必须做的替代方案

字号放大到 AX3 以上时，横向分栏布局（如「标签 + 值」左右排）改为**上下排布**。判断依据：`dynamicTypeSize >= .accessibility1`。

---

## 4. 间距、圆角与触控目标

### 4.1 4pt 网格

`4 / 8 / 12 / 16 / 20 / 24 / 32`。**除此以外的一律打回**（含 6、10、14、18、28、36）。

| 用途 | 值（pt） |
|---|---|
| 页面左右安全边距 | 16 |
| 卡片内边距 | 16 |
| 卡片间距 | 12 |
| 表单字段间距 | 16 |
| 分组段落间距 | 24 |
| 区块间距 | 32 |
| 状态胶囊内边距（竖 / 横） | 4 / 12 |
| `hasCandidates` 圆点与胶囊间距 | 4 |

### 4.2 圆角

| 元素 | 值（pt） |
|---|---|
| 输入框 | 8 |
| 按钮 | 12（SwiftUI `.bordered` 系列默认 `continuous`） |
| 卡片 | 12 |
| 弹层 / sheet | 16（`.sheet` 系统默认，不自定义） |
| 状态胶囊 | 全圆角（高度 / 2，等价 `.capsule`） |

统一用 `.continuous`（iOS 的连续曲率），**不用 `.circular`**——`.circular` 看起来是 Android 观感。

### 4.3 触控目标（措辞已按 W9 修正）

| 项 | 值 |
|---|---|
| **HIG 底线** | **44 × 44 pt**（不可低于，硬性） |
| **本项目标准** | **48 × 48 pt**（留余量，手抖用户友好） |
| 图标按钮最小 | 48 × 48 pt |
| 列表行最小高度 | 48 pt（含内边距，不含文字撑开部分） |

**措辞规矩**：文档与标注一律写「底线 44pt，本项目取 48pt」，不写「48（iOS 44 也凑合）」——后者把底线说成妥协项，会被开发理解成可以取 44 以下。

### 4.4 安全区与导航

- 底部 `TabView` 高度由系统决定（约 49pt + safe area），**不自定义固定高度**。
- 顶部导航用 `NavigationStack` + `.navigationTitle`，不自绘标题栏。
- 内容向下延伸时用 `.safeAreaInset` 处理，不用硬编码 `padding` 顶 safe area。

---

## 5. SwiftUI 组件白名单（12 个，替代 Material 3）

**Material 3 已弃用。** 12 个组件全部落到 SwiftUI 原生控件。

| # | 组件 | SwiftUI 实现 | 关键说明 |
|---|---|---|---|
| 1 | 主按钮 Primary | `Button` + `.buttonStyle(.borderedProminent)` + `.tint(.primary)` | 不自绘背景 |
| 2 | 次按钮 Secondary | `Button` + `.bordered` | 描边由系统画 |
| 3 | 文字按钮 Text | `Button` + `.plain` | 用于「再想想」「跳过」 |
| 4 | 危险按钮 Danger | `.borderedProminent` + `.tint(.danger)` | 只用于取消单等破坏性动作 |
| 5 | 文本输入 | `TextField` / `SecureField` + `.textFieldStyle(.roundedBorder)` | 标签用 `LabeledContent` 或独立 `Text` |
| 6 | 下拉选择 | `Picker`（`.menu` 或 `.navigationLink`） | 选项 ≤5 用 `menu`，多则 `navigationLink` |
| 7 | 单选 / 多选 | `Picker`（`.segmented`）或 `Toggle` 列表 | 不用自绘 radio/checkbox |
| 8 | 开关 | `Toggle` | — |
| 9 | 日期时间选择 | `DatePicker`（`.graphical` / `.compact`） | 时间窗用 `.compact` |
| 10 | 卡片容器 | `GroupBox` 或 `VStack` + `.background(.surface)` + 圆角 12 | 统一内边距 16 |
| 11 | 列表 | `List` + `.listStyle(.insetGrouped)` | 原生分组，不自绘 |
| 12 | 弹层 / 对话框 | `.alert`（确认）/ `.sheet` + `.presentationDetents`（底部抽屉） | B10 取消确认用 `.alert`；多选面板用 `.sheet` |
| — | 状态胶囊 | 自绘 `Text` + `.padding` + `.background(.capsule)` | iOS 无原生等价物，见 §6 |
| — | 加载 | `ProgressView` | 不自绘转圈 |
| — | Toast | 自绘（iOS 无原生等价物） | 仅用于成功提示，不用于字段错误 |
| — | 空状态 | `ContentUnavailableView`（iOS 17+）/ 自绘（iOS 16） | 见 §7 |

> 组件总数仍是 12 个白名单。状态胶囊、Toast、空状态属「自绘补充件」，允许存在但不计入 12 个原生组件。

### 5.1 每个组件必须定义的 5 态

| 态 | 要求 |
|---|---|
| 常态 Default | — |
| 按下 Pressed | 用系统 `.buttonStyle` 自带按压反馈，不自绘缩放 |
| 禁用 Disabled | `.disabled(true)` + `textDisabled` 色；**必须同时有非颜色提示** |
| 加载中 Loading | `ProgressView` 替换标签 + **必须 `.disabled(true)`** |
| 错误 Error | 行内错误贴字段下方，不用 Toast 代替 |

### 5.2 两条组件铁律

- **加载中必须禁用重复提交。** 只转圈还点得动 = 打回。所有写操作（创建请求、发布路线、接受、改状态、取消、注册/登录）都适用。
- **行内错误贴在字段下方或失败动作附近。** 字段错误用全屏 Toast 遮一下 = 打回。

---

## 6. 状态胶囊与 `hasCandidates` 标记（本项目特有）

### 6.1 六状态胶囊规格

状态词表以 W4 裁定为准，**6 个值**。胶囊文字用 UI 英文。

| 状态 | 胶囊文字 | 浅色 底 / 字 | 对比度 | 深色 底 / 字 | 对比度 |
|---|---|---|---|---|---|
| `PENDING` | `Pending` | `#F3F4F6` / `#4B5563` | 6.87:1 | `#2C2C2E` / `#C7C7CC` | 8.28:1 |
| `ACCEPTED` | `Accepted` | `#DBEAFE` / `#1D4ED8` | 5.49:1 | `#0E2A47` / `#93C5FD` | 8.08:1 |
| `PICKED_UP` | `Picked up` | `#FEF3C7` / `#92400E` | 6.37:1 | `#3A2A0C` / `#FCD34D` | 9.60:1 |
| `IN_TRANSIT` | `In transit` | `#CCFBF1` / `#0F766E` | 4.86:1 | `#0B3B36` / `#5EEAD4` | 8.38:1 |
| `DELIVERED` | `Delivered` | `#DCFCE7` / `#15803D` | 4.57:1 | `#0C2E1B` / `#6EE7A0` | 9.56:1 |
| `CANCELLED` | `Cancelled` | `#FFFFFF` / `#6B7280` | 4.83:1 | `#1C1C1E` / `#A1A1A6` | 6.61:1 |

**全部 6 个状态在浅色与深色下均达 AA（≥4.5:1）。** 深色胶囊底与页面底对比度低（1.1–1.5:1）是刻意的——胶囊靠文字色区分，不靠底色块拉开，避免深色下出现一片色块。

### 6.2 胶囊尺寸

- 字号：`.caption1`（12pt），字重 Regular
- **纵向内边距：4pt**（不是固定高度）
- 横向内边距：**12pt**
- 圆角：`.capsule`（全圆角）
- **高度由内容撑开**：默认字号下 = 16（行高）+ 4 × 2 = **24pt**；字号放大时随 `.caption1` 自动增长
- 最小高度不受触控目标约束（胶囊**不可点击**，是纯展示元素）

⚠️ **不要写 `.frame(height: 24)`。** 固定高度会让胶囊在 AX 大字号下把文字裁掉（正是 DT-06 要防的）。24pt 是默认字号下的**计算结果**，不是约束值。实现用 `.padding(.vertical, 4)`。

### 6.2.1 `hasCandidates` 圆点同样不得写死

- 圆点 12 × 12 pt 是**默认字号下的基准值**
- 实现用 `@ScaledMetric(relativeTo: .caption1) var dotSize: CGFloat = 12`
- 否则大字号下圆点会显得过小，与放大后的 `New matches` 文字不成比例

### 6.3 `hasCandidates` 标记（不是第 7 个状态）

订单仍是 `PENDING`，系统已有候选时附加旁挂提示。

| 项 | 规格 |
|---|---|
| 形态 | 12 × 12 pt 实心圆点（`info` 色，用 `@ScaledMetric` 缩放，见 §6.2.1）+ 4pt 间距 + `.caption1` 文字 `New matches` |
| 颜色 | 浅色 `#1D4ED8`；深色 `#60A5FA` |
| 位置 | 列表项第二行行尾；详情页贴在状态胶囊同行右侧 |
| 可点击 | **否**。纯提示，不响应点击 |
| 参与筛选 | **否**。不进状态 Tab 标签、不参与筛选 |
| 语义 | **不代表任何流转**，不是状态，不进状态矩阵的状态维度 |
| 无障碍 | `accessibilityLabel("New matches available")` |

**文案禁忌**：写 `New matches`，不写 `Matched`。避免用户第二反应是「这单被人接了」。

### 6.4 状态颜色映射

| 语义色 | 用于哪些状态 |
|---|---|
| `textSecondary`（灰） | `PENDING`、`CANCELLED` |
| `info`（蓝） | `ACCEPTED` |
| `progress`（琥珀） | `PICKED_UP`、`IN_TRANSIT` |
| `success`（绿） | `DELIVERED` |
| `danger`（红） | 仅错误/冲突提示，**不用于任何状态胶囊** |

`PICKED_UP` 与 `IN_TRANSIT` 共用琥珀色系，但**必须靠文字区分**（`Picked up` vs `In transit`），不靠颜色深浅——色觉障碍下两者不可分。

---

## 7. 图标：SF Symbols

**Material Symbols 已弃用。** 统一用 SF Symbols，与系统控件视觉语言一致，自动适配粗细与深浅色。

### 7.1 版本约束

| 项 | 要求 |
|---|---|
| SF Symbols 版本 | **4.0 及以上**（对应 iOS 16+，与最低版本一致） |
| 引入方式 | `Image(systemName: "xxx")` |
| 渲染默认 | `.monochrome`（跟随文字色） |
| 选中态 | `.symbolVariant(.fill)`，同一屏不混用描边与填充 |

⚠️ 若用到 SF Symbols 5.x 才有的图标（iOS 17+），必须提供 iOS 16 降级方案或换用 4.0 内已有图标。这条交视觉与开发核对，我不逐个查。

### 7.2 逐页图标清单

| 页面 / 元素 | SF Symbol | 说明 |
|---|---|---|
| Tab1 `Send` 寄件 | `shippingbox` / `shippingbox.fill` | — |
| Tab2 `Carry` 承运 | `car` / `car.fill` | 顺路带货 |
| Tab3 `Orders` 订单 | `list.bullet.rectangle` | — |
| Tab4 `Me` 我的 | `person.crop.circle` / `.fill` | — |
| A1 欢迎页品牌 | 自绘 logo，不用 SF Symbol | 品牌标识不图标化 |
| A2/A3 邮箱字段 | `envelope` | 字段前缀图标（可选） |
| A2/A3 密码字段 | `lock` | — |
| B1 包裹类型 | `shippingbox` | — |
| B1 尺寸 | `ruler` | — |
| B1 重量 | `scalemass` | — |
| B2 取件地 / 目的地 | `mappin.circle` / `mappin.circle.fill` | 起终点用同一符号，靠文字区分 |
| B3 时间窗 | `calendar` / `clock` | — |
| B4 建议价 | `banknote` | **不用 `creditcard`**（暗示线上支付） |
| B5 候选列表行 | `chevron.right` | 系统自带披露指示 |
| B5/B7 无匹配空态 | `magnifyingglass` | — |
| B5/B7 超时 | `exclamationmark.triangle` | 与空态**必须不同图标** |
| B11 时间线节点 | `circle.fill`（12pt） | 已完成事件填充，未来事件描边 |
| C1 起终点 | `mappin.circle` | 同 B2 |
| C2 运输方式 | `car` / `bicycle` / `figure.walk` | 车 / 骑 / 步行 |
| C2 容量 | `cube.box` | — |
| C3 货物限制 | `checkmark.circle` / `slash.circle` | 允许 / 不允许 |
| C4 可接任务空态 | `tray` | — |
| C5 接受 | `checkmark` | — |
| C6 409 冲突 | `arrow.clockwise` | 配合「刷新」 |
| C8 状态推进 | `arrow.right.circle` | — |
| O1 筛选 | `line.3.horizontal.decrease` | — |
| D1 登出 | `rectangle.portrait.and.arrow.right` | — |
| 通用错误 | `exclamationmark.circle` | — |
| 通用成功 | `checkmark.circle` | — |
| `hasCandidates` 标记 | 不配图标，只圆点 + 文字 | 避免与状态混淆 |

### 7.3 图标尺寸与无障碍

| 项 | 规格 |
|---|---|
| 与正文对齐 | `.body`（17pt）图标用 `imageScale(.medium)` |
| 列表行图标 | `.title3` 尺寸 |
| Tab 图标 | 系统默认，不自定 |
| 图标与文字间距 | 8pt |
| **无障碍** | **每个图标必须带 `accessibilityLabel`**；纯装饰图标标 `accessibilityHidden(true)` |

**图标不得单独承载语义。** 每个图标要么配文字，要么有 label。只靠图标表意 = 打回。

### 7.4 图形与地图

- 地图相关：只用静态路线图 + 起终点标记 + 多段线。**不做车辆移动动画、不做实时位置游标、不做秒级 ETA。**
- 空状态插图统一一种线性风格，尺寸 **120 × 120 pt**，随字号用 `@ScaledMetric` 缩放。

---

## 8. 动效基线（供动效设计师展开，参数来自系统）

iOS 上优先用系统动画，不自定义曲线。

| 场景 | 实现 | 时长 |
|---|---|---|
| 按钮反馈 | 系统 `.buttonStyle` 自带 | 系统决定 |
| 页面推入 | `NavigationStack` 原生转场 | 系统决定（约 350ms） |
| 弹层 / sheet | `.sheet` 原生转场 | 系统决定 |
| 状态切换 | `.animation(.easeOut(duration: 0.15))` | **150ms** |
| 列表项进入 | `.animation(.easeOut(duration: 0.2))`，逐项延迟 30ms（上限 5 项） | **200ms** |
| 骨架屏微光 | 自绘，1200ms 循环 | **1200ms** |

约束：
- **单次阻塞式动画不超过 400ms。**
- 只有骨架屏允许无限循环。
- **必须支持「减弱动效」**：`@Environment(\.accessibilityReduceMotion)` 为 true 时，全部时长归 0，直接切换，不做位移。
- **禁止用动效替代状态说明**（靠闪烁表示「成功」= 打回）。

---

## 9. 无障碍清单（与字号、色彩、图标交叉）

| # | 项 | 标准 |
|---|---|---|
| A11Y-01 | 对比度 | 正文 ≥4.5:1，大字 ≥3:1，全部实测（见 §1、§6.1） |
| A11Y-02 | Dynamic Type | 9 档全部跟随，DT-01~DT-10 逐项验证 |
| A11Y-03 | 触控目标 | 底线 44pt，本项目 48pt |
| A11Y-04 | 图标语义 | 每个图标有 `accessibilityLabel` 或 `accessibilityHidden(true)` |
| A11Y-05 | 状态不靠颜色 | 每个状态色配文字，见 §6.4 |
| A11Y-06 | VoiceOver 顺序 | 阅读顺序 = 视觉顺序，`accessibilitySortPriority` 显式声明 |
| A11Y-07 | 减弱动效 | `accessibilityReduceMotion` 降级到位 |
| A11Y-08 | 减弱透明 | `accessibilityReduceTransparency` 时不用毛玻璃 |
| A11Y-09 | 按钮可点性 | 禁用态有非颜色提示（不只用灰化） |
| A11Y-10 | 错误可识别 | 错误不只靠红色，必须配图标 + 文字 |

---

## 10. 深浅色共用规则

- **同一套语义 token，不写第二份样式表。** SwiftUI 侧用 `Color` 资源 + `AnyColor`（`Color(.primary)` 或 asset catalog 的 light/dark 双值），代码里只引 token 名。
- 深色底不得低于 `#121212`；卡片 `#1C1C1E`。
- **深色的 `onPrimary` 必须是深色文字**（见 §1.3，这是最容易漏的一条）。
- 深色下不用纯黑 `#000000`（OLED 上滑动会出现拖影），用 `#121212`。
- 深色下不做第二套插图，用同一套线性图 + `.symbolVariant` 适配。
- 状态胶囊深色下靠文字色区分，不靠底色块（见 §6.1 说明）。

---

## 11. 术语表（UI 英文 / 文档中文）

| 概念 | UI 英文 | 文档中文 | 备注 |
|---|---|---|---|
| 寄件关系 | Sender | 寄件方 | 当前订单上的关系，**非账号角色** |
| 承运关系 | Carrier | 承运方 / 顺路带货 | 同上 |
| 寄件请求 | Delivery Request | 寄件请求 | 不叫 Parcel Order |
| 行程 | Route | 行程 / 路线 | 承运方发布 |
| 订单 | Order | 订单 | 匹配成功后的实体 |
| 建议价 | Suggested price | 建议价 | 参考价，现金到付 |
| 现金到付 | Paid in cash on delivery | 线下现金结算 | **付款副标固定文案** |
| 可用容量 | Capacity | 可用容量 | 重量 kg、体积 cm（长×宽×高） |
| 匹配分 | Match score | 匹配分 | 详情页可见分解，列表页不给分数 |
| 新候选标记 | New matches | 新候选 | **不写 `Matched`** |

### 禁用词

`Pay`、`Checkout`、`Total due`、`Wallet`、`Balance`、`Card`、`Payment`、`Invoice`、`Receipt`、`Matched`（作状态用）、`Completed`（作状态用）。

---

## 12. 设计边界复核（v1.0 仍全部有效）

| # | 不做 | 在组件层的表现 |
|---|---|---|
| 1 | 无任何支付流程 | 无钱包/余额/银行卡/付款按钮；`banknote` 图标只用于建议价 |
| 2 | 无实时车辆追踪 | 静态路线图，无移动游标、无 GPS 流、无秒级 ETA |
| 3 | 无复杂 AI 路线优化 | 不出现「AI 规划中」类文案与动效 |
| 4 | 无实时运价 | 建议价标注为参考价，无实时波动提示 |
| 5 | 无两套账号 | 无角色选择、无身份切换 |
| 6 | 无承运方取消 | 承运方全部页面无取消控件（含置灰、长按、左滑） |
| 7 | 无管理员写操作 | 管理端只读，不出现编辑/禁用/删除 |
| 8 | 无死入口 | A4 找回密码、D3 修改密码、评价：彻底不画 |

---

## 13. 交付与验收

### 13.1 视觉出稿必须带

- 每个组件 5 态截图（常态/按下/禁用/加载/错误）
- 深色模式同页对照
- AX3 大字号下的同屏截图（DT 验证证据）
- 标注图：字号写**语义样式名**，不写数值；颜色写 **token 名**，不写 hex

### 13.2 我审稿时的打回项（逐条可执行）

1. 出现 `Font.system(size:)` 硬编码 → 打回
2. 出现 13 token 之外的色值 → 打回
3. 间距不在 4pt 网格内 → 打回
4. 圆角用 `.circular` 或非表内值 → 打回
5. 图标缺 `accessibilityLabel` → 打回
6. 状态只靠颜色表达 → 打回
7. 深色主按钮用白字 → 打回
8. 加载中按钮还点得动 → 打回
9. 出现死入口（无接口却画了入口）→ 打回
10. 主标题/按钮/状态文字被截断 → 打回

---

## 变更记录

| 版本 | 日期 | 变更 |
|---|---|---|
| v1.0 | 2026-12-08 | 首版定稿。按 W9 裁定：9 档字号全部改 SwiftUI 语义样式（零自定义）、12 组件白名单从 Material 3 换 SwiftUI 原生、图标改 SF Symbols 4.0、触控目标措辞修正为「底线 44 / 本项目 48」；色彩 13 token 与 4pt 网格保留并补齐深色值；新增 §6 状态胶囊双模规格与 `hasCandidates` 标记、§3 Dynamic Type 验证清单、§9 无障碍清单、§13 打回项清单。 |
