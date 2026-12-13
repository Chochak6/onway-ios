# Onway 视觉审查（T343）

> **作者**：视觉设计师　**日期**：2026-12-13
> **审查对象**：`VISUAL-LANGUAGE-v2.md`（Lead 起草）+ `glass-shots-v2/` 25 屏实测
> **方法**：Apple HIG 原文 + Uber/Material 公开系统 + `OnwayUIKit` 源码真值 + 截图逐像素实测
> **边界**：只出规格，不改代码、不改 token。`OnwayUIKit/` 由 T335 改。

---

## 0. 结论（三句话）

1. **「按尺寸分级」这个思路我建议推翻。** 圆角应按**层**（内容 / 控制）定，再按**组件角色**给值，不按元素尺寸分级。Uber 与 Material 3 都是这么做的，而我们源码里的语义别名（`Radius.input/button/card`）本来就是为此存在的。
2. **「太长方形」的主要成因不是卡片圆角太小，是「卡片太高 + 内部节奏不均」。** 实测那张表单卡是 **360.7 × 208.7pt、圆角 12pt，比值 1:17.4**；把圆角提到 20 只变成 1:10.4，治不了根。
3. **「玻璃感太重」这条我能给出比「感觉」硬得多的依据**：Apple HIG 明文禁止把 Liquid Glass 用在内容层；而且我实测出**光斑把页面底色压暗了 11–26 个色阶，导致全站灰色小字跌破 WCAG AA**。这条是全篇唯一的 Critical。

---

## 1. 先纠正三个数字（含我自己要纠正的）

| 项 | 文档/口头流传 | 源码真值 | 出处 |
|---|---|---|---|
| 图标托 | 40×40，圆角 10–12 | **28×28，圆角 8** | `AppSpacing.swift:98-103` |
| 间距刻度 | 4/8/12/16/20/24/32 | **4/8/12/16/24/32**（20 只是 `pageHorizontal`，不是间距档） | `AppSpacing.swift:8-29` |
| 表单行高 | 44–48 | **5 页实测节距约 68pt**（含卡内 padding），不是 44–48 | 见 §4.2 实测 |

**关于「319 张基线」**：文档 §5 写 319，Lead 后来说实际是 160。我这次没有独立核这个数（不在本卡范围），**实现前请以实际基线目录计数为准**。

---

## 2. 我的立场：圆角不按尺寸分级，按「层 + 角色」

### 2.1 为什么「按尺寸分级」不成立

Lead 的方案是「≤44 → 10 / 44–80 → 14 / >80 → 20」。它有一个结构性缺陷：**同一个圆角会随内容高度漂移**。

举个会真实发生的例子：`CandidateCard` 里多一行地址，卡片从 78pt 变 92pt，圆角就该从 14 跳到 20？实现者要么照跳（视觉抖动），要么不跳（规则失效）。**一条需要人判断「这个元素算不算跨档」的规则，落地就是漂移。**

而 `AppSpacing.swift:42-51` 的注释已经把这件事说透了：

> 这里做一层别名，让组件代码写 `Radius.input` 而不是猜 `md` 还是 `lg` —— **猜错就是视觉漂移，这正是组件库要消灭的东西。**

**「按尺寸分级」等于把刚消灭的「猜」重新请回来。**

### 2.2 两份公开系统都按「角色/层」映射，不按尺寸

**Material Design 3**（[m3.material.io/styles/shape/corner-radius-scale](https://m3.material.io/styles/shape/corner-radius-scale)）：
刻度是 0 / 4 / 8 / 12 / 16 / 20 / 28 / 32 / 48 / full，但**映射方式是组件角色**：

> "Styles are assigned to components based on the desired amount of roundedness."

而且有一句直接打在本案上的警告：

> "Be careful not to apply **large or full corners to information-dense components, such as cards**."

也就是说：**信息密集的卡片，Materials 官方是劝你别把圆角放大**，跟「卡片大所以要大圆角」正好相反。

**Uber**（第三方整理的 token 表，多份一致；Uber 官方 Base Web 的 spacing 页我取不到，返回 404，所以注明来源性质）：
- 内容卡 **8px**、重点卡 **12px**
- **所有可交互元素 999px（胶囊）**
- 「Sharp corners never appear on interactive elements」

Uber 的「不方正」不是靠卡片大圆角，而是靠**「小圆角的内容容器」与「全胶囊的交互控件」之间的对比**。这跟我们实测到的事实一致：**我们的按钮其实已经是胶囊了**（§4.3），所以这条我们本来就对——问题不在形状语言，在别处。

### 2.3 所以我的规则（唯一一条）

> **圆角按层分：内容层小、控制层满。内容层内部再按组件角色给固定值，永不由尺寸推导。**

```swift
// 语义不变，只补两档（不建议照抄，见 §5 规格表）
Radius.card      = 12   // 内容容器：卡片、列表卡、分组容器
Radius.sheet     = 20   // 浮层：底部面板、模态（唯一该大的地方）
Radius.input     = 8    // 输入框（= Uber 输入 8px、MD3 small 8）
Radius.button    = capsule  // 主/次按钮：全胶囊（= Uber 999）
Radius.chip      = capsule  // 状态胶囊、分段控件、标签
Radius.tile      = 8    // 图标托 28×28（现值的 8 已合适，不改）
```

**净变化只有两处**：`button` 12 → capsule；新增 `sheet` 20。**比 v2 的「全表重排」小得多，风险也小得多。**

---

## 3. 逐项复核 Lead 的 v2 数值

| v2 项 | v2 值 | 我的判断 | 理由 |
|---|---|---|---|
| 圆角**分级方式** | 按尺寸 10/14/20 | ❌ **推翻** | §2。按层 + 角色 |
| 输入框圆角 | 8 → 14 | ❌ **不改，保持 8** | Uber 输入框就是 8；MD3 small=8。**提到 14 会等于按钮，输入框与按钮同形不利于识别** |
| 卡片圆角 | 12 → 20 | ❌ **不改，保持 12** | MD3 明确劝信息密集卡片别用大圆角；而且 20 治不了「长方形」（§0-2） |
| 按钮圆角 | 12 → 14 | ⚠️ **改，但改到 capsule** | 14 是个不上不下的中间值；要就对齐 Uber 999，要就留 12。既然我们已经有了 `capsule`，直接用 |
| 图标托圆角 | 12 → 10 | ⚠️ **不改** | 源码就是 28×28 / 8，文档写 40/12 是错的。8 对 28 边长已在 MD3 small 档，合适 |
| 表单标签↔值间距 | 2 → 4 | ✅ **同意** | 2pt 是硬编码、且不在 4pt 网格上（`AppFormRow.swift:79` 直接写 `spacing: 2`） |
| 表单行上下内边距 | 4 → 10 | ✅ **同意** | 现在 `AppSpacing.xs`=4（`AppFormRow.swift:91`），确实紧 |
| 输入框内边距 | 四边 8 → h14/v12 | ⚠️ **改为统一 12** | 8→非对称 14/12 会引入一个新特例；12 在 4pt 网格上，且与 `AppSpacing.md` 同源 |
| 主按钮高度 | 48 → 52 | ⚠️ **实测已是 50.3pt，保持 50** | 见 §4.3。**不要再动，动了要重录基线但收益为零** |
| 玻璃：卡片改实心底 | ✅ | ✅ **强制同意（Apple 明文）** | §4.1。这条不是审美，是规范 |
| 玻璃：光斑减弱 | 12/16% → 8/10% | ⚠️ **不够，见 §4.1 第 3 点** | 光斑真正的问题是**它改变了底色**，不只是"抢注意力" |
| `AppScreen` 去 material | ✅ | ✅ **同意** | 与 HIG「内容层不用 Liquid Glass」一致 |
| 深色单独验 | 要求深色截图 | ✅ **同意且必须** | 深色下光斑让底色更飘，风险更高（§6） |

**一句话**：v2 的四条「诊断」（玻璃、表单太紧、圆角比例、按钮偏方）里，**三条方向对、一条（圆角比例）指标错**。数值我改了 5 个。

---

## 4. Lead 没写到的问题（我查出来 7 条）

### 4.1 【Critical】光斑把页面底色压暗，全站灰色小字跌破 AA

这是我认为**本轮最重要的发现**，而且它是可机器复核的。

`AppColor.background` 定义为 `#F8FAFC` = **(248,250,252)**。但三屏实测，渲染出来的页面底是：

| 屏 | 顶部/底部空白区实测 | 与 token 差 |
|---|---|---|
| `03-login` | **(237,239,244)** | 暗 11 |
| `05-send-parcel` | **(237,239,244)** | 暗 11 |
| `22-order-list` | **(222,224,229)** | 暗 26 |

原因：`AppBackdrop` 在页面上铺两层大半径光斑，**光斑叠在 `background` 之上，把底色整体压暗并染上蓝绿**。

后果 —— 同一个 token，在「标称值」和「真实渲染值」上的对比度差一档：

| token | 标称 `#F8FAFC` 上 | 实测底 237 上 | 实测底 222 上 | AA(4.5) |
|---|---|---|---|---|
| `textSecondary` #6B7280 | 4.62:1 ✅ | **4.20:1 ❌** | **3.66:1 ❌** | 失败 |
| `textDisabled` #9CA3AF | 2.43:1 ❌ | 2.21:1 ❌ | 1.92:1 ❌ | 失败 |
| `textPrimary` #0F172A | 15.9:1 ✅ | 15.52:1 ✅ | 13.52:1 ✅ | 通过 |

**`AppColor.swift:142` 写着「次要文字（实测 4.83:1，达 AA）」—— 那个 4.83 是拿纯白 `#FFFFFF` 算的。** 在真实页面底上只有 3.66–4.20，而在卡片里（玻璃底，见 §4.2）约 **4.51:1**。**全站所有 `caption`(12pt) + `textSecondary` 的组合都不达标。**

这就是用户说的「影响查看效率」最硬的解释：**不是他觉得暗，是它真的低于可读阈值，而且在一屏之内还会随滚动变化**（光斑位置固定、内容滚动 → 同一段文字在不同位置对比度不同）。

**修法（三层，按优先级）**：
1. **光斑再降**：不透明度 12/16% → **6/8%**，blur 110/120 → **150/170**。目标：页面底落在 **(242,244,248) 以内**，即与 token 偏差 ≤6。
2. **`textSecondary` 提深一档**：`#6B7280` → **`#4B5563`**（gray-600）。在 (237,239,244) 上算得 **6.0:1**，在 (222,224,229) 上 **5.2:1**，全场景过 AA。
3. **`textDisabled` 只用于真禁用态**。现在它被用在「装饰箭头」「×」「等待中」这类**有语义但非禁用**的地方，那些位置应当用 `textSecondary`。

> 依据：WCAG 2.1 AA 对小于 18pt 的正文要求 4.5:1；Apple HIG `accessibility.md` 要求「足够对比度」。对比度由我按采样色实算，公式为 WCAG 相对亮度。

### 4.2 【High】卡片底色不是白，且随背景变化 —— 玻璃确实在内容层

HIG 原文（`materials.md › Liquid Glass`，2025-09-09 修订）：

> **"Don't use Liquid Glass in the content layer."** Liquid Glass works best when it provides a clear distinction between interactive elements and content, and including it in the content layer can result in unnecessary complexity and a confusing visual hierarchy.

`layout.md › Visual hierarchy` 说得更直接：

> **"Differentiate controls from content."** Take advantage of the Liquid Glass material ... to provide a distinct appearance for **your controls**.

**Apple 的意思是：玻璃给控制层，实底给内容层。我们现在是反的** —— `CardContainer.swift:160` 对内容卡用 `glassEffect(.regular)`，而按钮是实心黑。

实测印证（`05-send-parcel` 的表单卡）：

| 测点 | 实测 RGB | 说明 |
|---|---|---|
| 卡内左侧 | (244,247,251) | 不是 `#FFFFFF` |
| 卡内中部 | (242,246,250) | |
| 卡内右侧 | (242,246,250) | 比左侧暗 2 |
| 卡外背景 左 | (236,237,242) | |
| 卡外背景 右 | (229,233,238) | 比左侧暗 7 |

**卡片填充跟着背景一起从 244 变到 242** —— 如果是不透明底，三处必须完全相同。这就是「半透明材质」的铁证，也是「文字对比度被背景牵着走」的机制。

**而 `CardContainer.swift:66` 的注释已经承认了这个耦合**：

> 「玻璃是折射，纯白底上会退化成白圆角矩形」→ 所以「页面必须铺 AppBackdrop」。

**这是一个自我维持的循环：为了看见玻璃 → 加光斑 → 底色变暗 → 文字变灰。** 断开它只能从「内容层不用玻璃」这一步下手。

**修法**：`CardContainer` 内容层改 `AppColor.surface` 实心 + 1pt `outline` 描边；玻璃只保留在**导航栏 / TabBar / 浮层 / 模态**。

### 4.3 【Medium】按钮其实已经是胶囊了 —— 别改它

实测 `05-send-parcel` 主按钮：**高 50.3pt**，四角全圆（`03-login` 的 `Sign in`、`Continue with Apple` 同样是胶囊）。

所以「太长方形」**不是按钮造成的**。v2 里「按钮 48 → 52、圆角 14」这一项：**48 已经不是实际值（实测 50.3），改圆角到 14 反而会把胶囊改成方圆角矩形，是退步。**

**结论**：按钮**一处都不要动**。这条帮我排除了一个错误方向。

### 4.4 【High】同一个「标签」概念有两个字号

| 组件 | 标签字体 | 实际 pt | 用在哪些页 |
|---|---|---|---|
| `AppFormRow` | `AppFont.caption` | **12** | 7 页（Login/Register/SendParcel/SendPlace/SendTime/CarryRoute/CarryCapacity） |
| `AppTextField` | `AppFont.subheadline` | **15** | 1 页（LoginStepView） |

同一件事（"这是个什么字段"）在两个组件里差 3pt。用户在登录流程和寄件流程之间切换时，标签的视觉重量会跳。

**修法**：统一到 **`AppFont.footnote` (13pt)**。
- 比 12 大 1pt，读起来不局促；
- HIG 的 Footnote 就是 13pt，是「比正文小一档的说明文字」的标准档；
- **不要用 `subheadline` 15pt** —— 它和 `body` 17pt 只差 2pt，标签会和值抢注意力。

### 4.5 【Medium】2pt 的标签间距是硬编码，破坏 4pt 网格

`AppFormRow.swift:79`：`VStack(alignment: .leading, spacing: 2)` —— 裸数字 2。

这个文件自己在第 3 行就写着「4pt 网格」，第 3 条注释写「标签与值纵向间距 2pt（设计图实测）」。**一个 2pt 的值既不在网格上，也不是 token。** v2 要改到 4，我同意；但请顺便把它变成 token 或至少注释说明为什么曾经是 2。

同类的裸数值还有：
- `AppFormDivider.swift:127`：`frame(height: 0.5)` —— 而 `AppStroke.hairline` 是 **1**。**同一个库里有 0.5 和 1 两种发丝线。**
- `AppFormRow.swift:74`：图标槽 `frame(width: 20)` 裸值，且 `AppFormDivider.swift:129` 用 `20 + AppSpacing.sm` 重复了这个 20。**两处必须同步，改一处就错位。**

### 4.6 【High】层级靠「颜色 + 分割线」，所以画面碎

这是用户「很丑」的第二可能来源，Lead 列在「没查到」里，我补上：

- 表单卡内**每行一条 0.5pt 分割线**，卡片本身还有描边/玻璃边界，等于一行三道水平线。
- 全站文字层级只有「黑 / 灰」两档（`textPrimary` / `textSecondary`），**没有中间档，也没有字重差**（`AppFont` 里 `headline` 是 17 semibold，但表单值用的是 `body` 17 regular，两者几乎同重）。

Uber 的做法是**字号阶梯 + 字重承担层级，留白代替分割线**（Uber: Body 16/400-500，Caption 14，Micro 12；「sections 64–96px apart, but elements within group tightly」）。我们现在是**用线代替留白**。

**修法**：
1. 表单卡内**去掉行间分割线**，改成组内 12pt 留白、组间 24pt（`AppSpacing.md` / `xl`）。
2. 建立第三档文字：新增 **`AppColor.textTertiary`**（比 secondary 再淡一档，仅用于真正的补充说明），让"主 / 次 / 补充"三档成立，而不是两档硬挤。

### 4.7 【Medium】卡片缺节奏：宽度、圆角、内边距全同

25 屏里所有卡片都是「满宽 + 16pt 内边距 + 12pt 圆角」。列表页连续 6 张同构卡，没有一张在视觉上更"重要"。

Uber 有 `content card 8` / `featured 12` 两级，就是为了给「这张比那张重要」留出手段。我们有 `CardContainer.Padding.compact`，但**圆角只有一档**，所以"紧凑"只体现在内边距上。

**修法**：给 `CardContainer` 加 `emphasis` 参数（`.normal` / `.featured`），`featured` 用 16pt 圆角 + 描边。**不改默认值**，只在真有主次的地方用。

---

## 5. 最终规格表（可直接实现）

### 5.1 圆角

| 角色 | token | 现在 | 建议 | 依据 |
|---|---|---|---|---|
| 卡片（内容容器） | `Radius.card` | 12 | **12（保持）** | MD3 劝信息密集卡勿用大圆角；Uber 内容卡 8 |
| 重点卡片 | `Radius.cardFeatured` | — | **16（新增）** | MD3 large 16；Uber featured 12 |
| 输入框 | `Radius.input` | 8 | **8（保持）** | Uber 输入 8；MD3 small 8 |
| 按钮 | `Radius.button` | 12 | **capsule** | Uber 全交互 999；已有 `capsule` token |
| 状态胶囊 / chip | `Radius.chip` | — | **capsule** | 同上 |
| 图标托 | `AppTile.radius` | 8 | **8（保持）** | 28 边长配 8 已在 MD3 small 档 |
| 浮层 / 底部面板 | `Radius.sheet` | — | **20（新增）** | MD3 large 16 / MD3 sheet 常用 28；取 20 与卡片拉开 |

### 5.2 间距

| 项 | 现在（源码真值） | 建议 | 依据 |
|---|---|---|---|
| 标签 ↔ 值 | **2**（裸值） | **4** | 回到 4pt 网格 |
| 表单行上下内边距 | **4**（`xs`） | **10** | 行高 44 → 56；10 与 8/12 同档 |
| 行与行 | 0.5pt 分割线 | **去掉线，组内 12 / 组间 24** | §4.6 |
| 输入框内边距 | 四边 **8**（`sm`） | **12**（`md`，四边统一） | 8 让文字贴边；12 在网格上，且不比卡片 16 更宽 |
| 卡片内边距 | **16** | **16（保持）** | 与 HIG inset grouping 一致；Uber 的 24–32 是 web 尺度 |
| 页面左右边距 | **20** | **20（保持）** | 全站统一，不动 |
| 间距刻度 | 4/8/12/16/24/32 | **保持** | 已是 4pt 网格；**不需要新增 10 这类档位** |

> 关于 v2 想加的「10」：**不要加进间距刻度。** 10 只出现在「圆角 10」这种一次性建议里，而 §5.1 里我已经把 10 全去掉了（保持 8 或 12）。**间距表保持 4/8/12/16/24/32 六档，不加第 7 档。**

### 5.3 字体

| 角色 | token | 现在 | 建议 | 依据 |
|---|---|---|---|---|
| 字段标签（卡内行） | `caption` 12 | 12 | **`footnote` 13** | HIG Footnote=13；与 `subheadline` 15 拉开 |
| 字段标签（独立输入） | `subheadline` 15 | 15 | **`footnote` 13** | 与上一行统一 |
| 表单值 | `body` 17 | 17 | **保持** | HIG Body=17，是 iOS 正文基准 |
| 卡片标题 | `headline` 17 semibold | 17 | **保持** | |
| 补充说明 | `caption` 12 + `textSecondary` | 12 | **`caption` 12 + `textSecondary`（提深后）** | 见 §5.4 |
| 最小字号 | `caption2` 11 | 11 | **11（HIG 底线，不再往下）** | HIG：iOS 最小 11pt |

### 5.4 颜色与材质

| 项 | 现在 | 建议 | 依据 |
|---|---|---|---|
| 内容卡片底 | `glassEffect(.regular)` | **`AppColor.surface` 实心 + 1pt `outline`** | HIG「内容层不用 Liquid Glass」 |
| 导航/TabBar/浮层 | material / glass | **保留** | HIG：玻璃属于控制层 |
| 页面底 | `#F8FAFC` + 光斑（实测 237→222） | **光斑降到 6/8%，blur 150/170**，使实测底 ≥242 | §4.1 |
| `textSecondary` | `#6B7280` | **`#4B5563`** | 实测底上 6.0:1 / 5.2:1，全场景过 AA |
| `textDisabled` | `#9CA3AF` | **保持值，缩小使用范围** | 只给真禁用态 |
| 第三档文字 | 无 | **新增 `textTertiary` = `#6B7280`** | 把现在被滥用的 secondary 语义拆开 |
| 深色模式 | 跟随 | **深色单独定，不复用浅色比例** | 见 §6 |

---

## 6. 深色模式：参数要分开定，不能沿用浅色

浅色下的结论不能直接搬到深色，原因有三个，都有实测/源码依据：

1. **光斑在深色下更显眼**。深色底 `#0B1220` (11,18,32) 上叠 10% 青色光斑，亮度相对变化比浅色大得多。`AppColor.swift:158` 给玻璃卡垫的 `canvas` 在深色是 `#0A1210`，比页面底还暗，说明作者当时已经在补偿。
2. **玻璃折射在深色下更明显** —— v2 §⑧ 自己也写了这一条。
3. **深色下 `textSecondary` #9CA3AF 在 #111827 上约 6.9:1**，反而是够的；真正危险的是**卡片底与页面底只差 1.6:1**（`#111827` vs `#0B1220`），卡片边界靠亮度分不出来，只能靠描边。

**所以深色要单独给的三个值**：
- 卡片底与页面底的对比：建议卡片底提亮到 `#161E2E`（与页面 `#0B1220` 约 2.3:1），或显式用 `outline` 描边；
- 光斑深色不透明度：**6%**（比浅色的 8% 更低）；
- 圆角**不因深浅变化**（形状不跟配色走）。

**验收必须有深色截图**，且要**取一张滚动到光斑最亮处**的，因为深色的风险随位置变化。

---

## 7. 三页新旧对比

> 说明：下表的「改后」是我给的规格推算值，**不是重绘的稿**。本卡边界是「只出文档」，所以我给到可实现的数值与判据，由开发在 T335 落地后重录截图核对。

### 页 1：`03-login`（输入密集页 —— 对应"输入文本的地方很丑"）

| 项 | 改前（实测/token） | 改后（规格） | 变化 |
|---|---|---|---|
| 卡片底 | 玻璃，(245,247,251)，随背景变 | `#FFFFFF` 实心 | 底色稳定，文字对比不再漂 |
| 卡片圆角 | 12 | 12（不变） | — |
| 标签字号 | 12（`caption`） | 13（`footnote`） | +1pt |
| 标签↔值 | 2pt | 4pt | +2pt，回网格 |
| 行上下内边距 | 4pt | 10pt | 行高 ↑12pt，呼吸感 |
| 行间 | 0.5pt 分割线 | 去掉，组内 12pt | 少一道线 |
| 主按钮 | 胶囊 50.3pt 高 | **不变** | 已经对 |
| 底部说明 | `textSecondary` @ 4.20:1 ❌ | 提深后 **6.0:1** ✅ | 过 AA |

### 页 2：`05-send-parcel`（表单卡 + 选择格）

| 项 | 改前（实测） | 改后（规格） | 变化 |
|---|---|---|---|
| 表单卡尺寸 | **360.7 × 208.7pt**，圆角 12 → 比值 **1:17.4** | 同尺寸，圆角 12 | **比值不变**（说明改圆角治不了长方形，§0-2） |
| 卡内三行节距 | 约 68pt（含 16pt 卡内边距） | 行内 +12pt（4→10 上下各加 6） | 单行更舒展，但整卡可能变高 → **需考虑是否同时提交"卡内不再撑满整屏"** |
| 选择格（Documents/Parcel/Box/Fragile） | 约 80×100pt，圆角 12 | 圆角 **12 保持** | MD3 劝信息密集勿大圆角 |
| 卡片底 | (242~245, 246~247, 250~251) | `#FFFFFF` | 稳定 |
| 底部 ⓘ 说明 | 12pt `textSecondary` | 13pt `footnote` + 提深 | 更清楚 |

**这一页暴露一个真问题**：卡片 208.7pt 高、只有 3 行，**卡内留白占比过高，而每行内部又很挤**（2pt 标签间距 + 4pt padding）。**"外面松、里面紧"，这就是「丑」的直接触感来源**，比圆角重要得多。

### 页 3：`22-order-list`（卡片密集页 —— 压力最大的一屏）

| 项 | 改前（实测） | 改后（规格） | 变化 |
|---|---|---|---|
| 页面底 | **(222,224,229)** ← 三屏中最暗 | 光斑降低后 ≥242 | **最需要修的一屏** |
| `textSecondary` 对比 | **3.66:1** ❌ | 提深后 **5.2:1** ✅ | 从"不合格"到"稳过" |
| 列表卡圆角 | 12，全部同档 | 12 + 可选 `featured` 16 | 主次可表达 |
| 卡间节奏 | 全部同宽同高同圆角 | 靠 `featured` + 组间 24pt | 出现节奏 |

---

## 8. 分期建议（与 v2 §6 的差异）

v2 定的是 P1 token → P2 全量重录 → P3 逐页核对。我同意这个骨架，但**建议把"最痛的"提前**：

| 阶段 | 内容 | 为什么提前/保持 |
|---|---|---|
| **P0（新增，先做）** | `textSecondary` 提深 + 光斑降低 + `textTertiary` 新增 | 这是**唯一 Critical**，且**不改变任何布局尺寸** → 不会让基线全红，可以独立合入先止血 |
| P1 | 圆角：`button`→capsule、`input` 保持、新增 `sheet/featured` | 只动 3 处 |
| P2 | 间距：标签 2→4、行 padding 4→10、输入 padding 8→12 | 会让基线变，与 P1 合并成一次重录 |
| P3 | 去分割线 + 分组留白 | 改动面最大，单独一轮 |
| P4 | 全量重录 + 逐页核对 | |
| P5 | 深色单独定值 + 深色截图 | 不能省 |

**P0 与 P1 都不改布局尺寸**，可以连续合入而不触发"全红中间态"。

---

## 9. 验收判据（可机器判）

1. **内容层无玻璃**：`grep -c glassEffect Sources/OnwayUIKit/Primitives/CardContainer.swift` → **0**
2. **卡片底为纯色**：截图上卡内取 ≥9 个点，**极差 ≤ 2**（当前实测极差 2–3，且左 244 / 右 242 随背景变化）
3. **页面底达标**：截图上页面空白区采样，**RGB 三通道 ≥ 242**（当前 237 / 222）
4. **灰色正文过 AA**：`textSecondary` 在**实测页面底**上 ≥ **4.5:1**（当前 4.20 / 3.66）
5. **标签字号唯一**：`grep -c "AppFormRow\|AppTextField" ` 的标签字体只有 `footnote` 一种
6. **无裸数值**：`AppFormRow.swift` 里不再有 `spacing: 2` 与 `width: 20` 字面量
7. **发丝线统一**：全库线宽只有 `AppStroke.hairline` 一个值（现在有 0.5 和 1 两种）
8. **深色截图齐全**：至少登录 / 表单 / 列表三页，且含"滚动到光斑最亮处"的一张

---

## 10. 依据清单

**Apple HIG（原文，本地 123 页镜像 + 官网）**
- `materials.md › Liquid Glass`：「Don't use Liquid Glass in the content layer.」← 支撑玻璃降级的**硬依据**
- `layout.md › Visual hierarchy`：「Differentiate controls from content.」
- `text-fields.md › Best practices`：「Evenly space multiple text fields.」
- `typography.md › Specifications`：Body 17pt、最小 11pt、Footnote 13 / Caption 12
- `accessibility.md`：44×44pt 最小触控目标（我们 `AppTouchTarget.minimum`=44 已达标）
- 官网：<https://developer.apple.com/design/human-interface-guidelines/materials>、<https://developer.apple.com/design/human-interface-guidelines/typography>

**Material Design 3**
- 圆角刻度与角色映射：<https://m3.material.io/styles/shape/corner-radius-scale>
  （含警告：「Be careful not to apply large or full corners to information-dense components, such as cards.」）

**Uber**
- 第三方整理的 Uber token（多份互相一致，**非官方**）：圆角 内容卡 8 / 重点 12 / 交互 999；间距 4–32；卡片内边距 24–32；字号 Display 52 → Micro 12
  <https://www.shadcn.io/design/uber>、<https://github.com/nexu-io/open-design/tree/main/design-systems/uber>
- ⚠️ **Uber 官方 Base Web 的 spacing 文档我取不到**（`baseweb.design/foundations/spacing/` 返回 404）。所以「Uber = 8pt 基准」这一条**来自第三方整理，标为二手证据**。

**本仓源码（真值，未经推断）**
- `mobile_app/Sources/OnwayUIKit/Tokens/AppSpacing.swift`（间距/圆角/tile/touch target）
- `mobile_app/Sources/OnwayUIKit/Tokens/AppTypography.swift`（9 档语义字号）
- `mobile_app/Sources/OnwayUIKit/Tokens/AppColor.swift`（13+ 色，含 textSecondary 的 4.83 注释）
- `mobile_app/Sources/OnwayUIKit/Primitives/CardContainer.swift:160`（glassEffect）
- `mobile_app/Sources/OnwayUIKit/Primitives/AppFormRow.swift:79,91`（2pt / 4pt 硬编码）
- `mobile_app/Sources/OnwayUIKit/Primitives/AppTextField.swift:152`（四边 8pt 内边距）

**像素实测**
- `docs/design/glass-shots-v2/{03-login,05-send-parcel,22-order-list}.png`，1206×2622 @3x（逻辑 402×874pt）
- 测量脚本一次性运行，未提交；关键数字均在 §4 内注明

---

## 11. 我没做/做不了的

1. **没有重绘高保真稿**。本卡 allowed_files 只有本文档，TOKEN 与组件由 T335 改。上表是"可实现的规格"，不是视觉稿。若要真对比图，需另开卡给我截图权限。
2. **没有独立核「160 张基线」这个数**（不在本卡范围）。
3. **Uber 官方 Base Web token 未取到**（404），相关结论标为二手。
4. **Lalamove / Grab 的具体 pt 值没拿到**。Lalamove 2026 改版文章讲的是功能（双排装载、地址拖拽），**没有公开 spacing/radius 数值**。所以对照表里这一列我留空而不是编造 —— 编一个"Grab 用 12"没有任何价值，还会污染下一轮的判断。
5. **深色屏我只看了 token 推导，没有逐张核对 25 张深色图**。深色建议见 §6，落地时需按判据 8 补截图。

---

## 附：你要的那张表（填完）

| 维度 | Apple HIG | Uber（二手） | MD3 | Lalamove/Grab | 我们现状（源码） | 建议 |
|---|---|---|---|---|---|---|
| 间距刻度 | 无公开数值；4pt 网格 + 44pt 触控 | 4/6/8/10/12/14/16/18/20/24/32（base 8） | 4dp 网格 | **未取到公开值** | **4/8/12/16/24/32** | **保持** |
| 表单行高 | 未规定行高；要求"均匀留白" | 未取到行高；卡片内边距 24–32 | 未取到 | **未取到** | 标签 12 + 2 + 值 17 + 上下 4 ≈ **44** | **56**（上下 padding 4→10，标签 2→4） |
| 卡片圆角/高度 | 未规定 | **8（内容）/12（重点）** | 12（card），警告勿对信息密集卡用大圆角 | **未取到** | 12，实测比值 **1:17.4** | **12 保持**；不追比值 |
| 输入框圆角 | 未规定 | **8** | 8（small） | **未取到** | **8** | **8 保持** |
| 字号阶梯 | 34/28/22/20/17/17/16/15/13/12/11 | 52/36/32/24/20/18/16/14/12 | 有独立 type scale | **未取到** | 34/22/20/17/17/16/15/12/11 | 补 **13（footnote）** 用于字段标签 |
| 玻璃/材质用法 | **控制层用 Liquid Glass，内容层禁止** | 无玻璃，纯平面 + 影 | 无玻璃（用 elevation） | **未取到** | **内容卡用 glassEffect** ← 违反 | **内容卡改实心；玻璃留导航/浮层** |
| 层级建立方式 | 字号+字重+对齐 | **字号阶梯+字重+留白**，少用线 | 色彩+高度 | **未取到** | **颜色两档 + 分割线** | **三档文字 + 留白分组，去行间线** |
