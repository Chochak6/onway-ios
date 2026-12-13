# Onway 视觉审查（T343）

> **作者**：视觉设计师　**日期**：2026-12-13
> **审查对象**：`VISUAL-LANGUAGE-v2.md`（Lead 起草）+ 产品快照实测
> **方法**：Apple HIG 原文 + Uber/Material 公开系统 + `OnwayUIKit` 源码真值 + 逐像素实测
> **边界**：只出规格，不改代码、不改 token。
>
> ## 证据源声明（返工补，T371）
>
> **上一版把设计预览稿的像素当成了产品实测，这是错的。** 本版所有「产品实测」数字一律取自
> **`mobile_app/Tests/OnwayUIKitTests/__Snapshots__/`**（`ImageRenderer` 渲染的真实组件，
> package `OnwayUIKit` + `OnwayUI`），**不是** `docs/design/glass-shots-v2/`。
>
> `glass-shots-v2/` 的产出者是 `mobile_app/DesignPreview/capture.sh:15`
> （`BUNDLE="com.onway.designpreview"`），而 `DesignPreview/DesignKit` **零处 `import OnwayUIKit`**
> —— 它有自己的 token，页面底是 `Color(.systemGroupedBackground)`，**不是** `AppColor.background #F8FAFC`。
> 两者混用会直接算出不同的对比度。
>
> **规则**：本文每个数字都标来源 App。没标的一律视为未核实。

---

## 0. 结论（三句话，已按返工修订）

1. **「按尺寸分级」——我原先写「推翻」，实际应为「一条推翻 + 一条确认」。**
   - **推翻的那条（仍然成立）**：验收判据「圆角 ≥ 高度的 1/7」**自相矛盾** —— 卡片越高越不可能满足，见 §2.1。
   - **确认的那条（我搞错了）**：`VISUAL-LANGUAGE-v2.md` §二 **在 2026-12-13 当天就已更正**为「按元素类型，不按尺寸」，而且**用的就是同一个例子**（`CandidateCard` 78↔92 跨 80pt）。所以「按尺寸分级」这一版并不存在，我是在打一个已经改掉的靶子。
2. **「太长方形」的成因不是卡片圆角太小，也不是「圆角/高度比不达标」。** 产品当前 `AppRadius.card = 20`（T335 后）。产品实测：`LoginContent` 的卡片 **316×153pt，圆角 20 → 1:7.7，已过 1/7**；而 `Composition` 里 314pt 高的卡是 **1:15.7**。所以**判据只在「高卡片」上不可能满足**，不是全站不达标。真正成因见 §4.2。
3. **「玻璃感太重」这条已经被修掉了，不再是 Critical。** `CardContainer.swift:63` 现在就是**不透明 `surface` + 发丝描边**（v2.0 起不再是玻璃），`AppBackdrop` 也已从 12%/16% 降到 **8%/10%**、blur 110/120 → **140/150**。重测后：**产品页面底众数 = `#F8FAFC`(248,250,252)，`textSecondary` 在该底上 4.62:1 —— 通过 AA。** 只有光斑最暗处（237,244,243）才 4.34:1 略微跌破。**所以上一版「全站所有灰色小字不达标」是过头话，降级为局部风险（§4.1）。**

---

## 1. 先纠正三个数字（含我自己要纠正的）

| 项 | 文档/口头流传 | 源码真值 | 出处 |
|---|---|---|---|
| 图标托 | 40×40，圆角 10–12 | **28×28，圆角 8** | `AppSpacing.swift:98-103` |
| 间距刻度 | 4/8/12/16/20/24/32 | **4/8/12/16/24/32**（20 只是 `pageHorizontal`，不是间距档） | `AppSpacing.swift:8-29` |
| 表单行高 | 44–48 | 源码算出约 **44–48 成立**（12 标签 + 2 间距 + 17 值 + 上下各 4）；旧稿「68pt 节距」是 designpreview 表单卡的块高，**不是产品行高**，已作废 | `AppFormRow.swift:79,81,91` |

**关于「319 张基线」**：文档 §5 写 319，Lead 后来说实际是 160。我这次没有独立核这个数（不在本卡范围），**实现前请以实际基线目录计数为准**。

---

## 2. 圆角：一条推翻（判据自相矛盾）+ 一条确认（尺寸分级当天已改掉）

### 2.1 【推翻，仍然成立】「圆角 ≥ 高度的 1/7」这个判据自相矛盾

`VISUAL-LANGUAGE-v2.md` §七 验收判据第 1 条写「任意卡片，圆角 ≥ 高度的 1/7」。

**这条数学上会随卡片变高而自动失效**，与设计意图无关：

- 卡片高 105pt → 需要 r ≥ 15
- 卡片高 140pt → 需要 r ≥ 20
- 卡片高 210pt → 需要 r ≥ 30
- 卡片高 314pt（`Composition_orderCard` 实测）→ 需要 r ≥ **45**，那已经不是卡片是药丸

也就是说**判据把「卡片有多少内容」当成了「圆角该多大」的函数**，而这两件事无关。

**实测佐证（产品）**：`LoginContent_default.png` 卡片 316×153pt、r=20 → **1:7.7（达标）**；
`Composition_orderCard.png` 314pt 高的卡、r=20 → **1:15.7（不达标）**。
同一套 token、同一个 r，一个过一个不过 —— **说明判据测的是内容量，不是设计质量。**

### 2.2 【确认，我原先搞错了】「按尺寸分级」当天已被改掉

我上一版写「推翻按尺寸分级」。**但 `VISUAL-LANGUAGE-v2.md` §二 在 2026-12-13 当天就已更正为「按元素类型，不按尺寸」**，且用来举例的正是我说的那个 `CandidateCard` 78↔92 跨 80pt。

所以这一条不是我的发现，是我没读到更新后的文档就打靶子。**收回「推翻」的说法。**

而 `AppSpacing.swift:42-51` 的注释已经把这件事说透了：

> 这里做一层别名，让组件代码写 `Radius.input` 而不是猜 `md` 还是 `lg` —— **猜错就是视觉漂移，这正是组件库要消灭的东西。**

（这段注释仍然支持「按角色给值」的结论，所以保留；但结论已由 v2 自己给出，不是我推翻的。）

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

Uber 的「不方正」不是靠卡片大圆角，而是靠**「小圆角的内容容器」与「全胶囊的交互控件」之间的对比**。

**更正**：我上一版写「我们的按钮其实已经是胶囊了」——**错的**。那是 `DesignPreview` 的 `DKPrimaryButton(Capsule())`。产品侧 `AppButton.swift:101` 是 `minHeight: 52`，`:98` 用 `AppRadius.button`，T335 后该值是 **14**，**仍不是胶囊**。详见 §4.3。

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
| 主按钮高度 | 48 → 52 | ✅ **已落地 52pt**（`AppButton.swift:101`）；圆角 `AppRadius.button` = **14**（仍非胶囊） | 见 §4.3。旧稿「实测 50.3 / 胶囊」是 designpreview 的值，作废 |
| 玻璃：卡片改实心底 | ✅ | ✅ **强制同意（Apple 明文）** | §4.1。这条不是审美，是规范 |
| 玻璃：光斑减弱 | 12/16% → 8/10% | ⚠️ **不够，见 §4.1 第 3 点** | 光斑真正的问题是**它改变了底色**，不只是"抢注意力" |
| `AppScreen` 去 material | ✅ | ✅ **同意** | 与 HIG「内容层不用 Liquid Glass」一致 |
| 深色单独验 | 要求深色截图 | ✅ **同意且必须** | 深色下光斑让底色更飘，风险更高（§6） |

**一句话**：v2 的四条「诊断」（玻璃、表单太紧、圆角比例、按钮偏方）里，**三条方向对、一条（圆角比例）指标错**。数值我改了 5 个。

---

## 4. Lead 没写到的问题（我查出来 7 条）

### 4.1 【Medium，且 T335 已缓解】灰色小字只在光斑最暗处跌破 AA —— **不是「全站」**

> **本节已按产品实测重写。** 上一版用了 `glass-shots-v2`（designpreview）的像素，且把「光斑最暗点」当成了「页面底色」，得出「全站所有灰字都不达标」——**这个结论过头了，降级为局部风险。**

#### 测量方法（可复核）

- **源 App**：`mobile_app/Tests/OnwayUIKitTests/__Snapshots__/`（产品快照，`OnwayUIKit` 渲染）
- **筛法**：只取「一行内 ≥80% 像素同色」的**纯背景行**（把文字、图标、卡片排除在外）
- **取值**：这些纯背景行的**颜色众数**，不取单点

#### 产品实测结果

| 快照 | 纯背景行 | 页面底众数 | 纯背景行亮度范围 |
|---|---|---|---|
| `LoginContent_default.png` | 314/350（90%） | **rgb(248,250,252)** | R 248..255 |
| `HomeContent_default.png` | 192/260（74%） | **rgb(248,250,252)** | R 239..248 |
| `AppBackdrop_light.png`（仅光斑层） | 30/200（15%） | rgb(237,244,243) | R 237..238 |

**结论 1：产品页面底就是 `#F8FAFC`(248,250,252)，与 token 一致。**
上一版写的 237 / 222 不是页面底色 —— **237 是 `AppBackdrop_light` 光斑层自己的众数**（最暗那块斑）；**222 在产品快照里根本不出现**，它来自 designpreview 的 `22-order-list`。

#### 对比度（WCAG 相对亮度实算，标来源 App）

| token | on 页面底 248 | on 光斑最暗 237,244,243 | on 卡面 `#FFFFFF` | AA(4.5) |
|---|---|---|---|---|
| `textSecondary` #6B7280 | **4.62** ✅ | **4.34** ❌ | 4.83 ✅ | 仅最暗处失败 |
| `textDisabled` #9CA3AF | 2.43 ❌ | 2.28 ❌ | 2.54 ❌ | 失败 |
| `textPrimary` #0F172A | **17.06** ✅ | 16.01 ✅ | 17.85 ✅ | 通过 |

**结论 2：`textSecondary` 在正常页面底上 4.62:1，通过 AA。** 只有落在光斑最暗处才 4.34，**差 0.16 跌破**。
准确说法是：**「光斑最暗处的 12pt 灰字有局部不合规风险」，不是「全站不达标」。**

**结论 3：`AppColor.swift:142` 那句「实测 4.83:1，达 AA」是对的** —— 它算的是**卡面 `#FFFFFF`**，我实测也是 **4.83**。上一版我说它「拿纯白算所以不成立」是**误判**：卡片正是不透明白底，那个数没错。该句只需补一句「页面底含光斑为 4.34–4.62」，不必推翻。

#### 两处算错（返工改正）

| 项 | 上一版 | 正确值 | 说明 |
|---|---|---|---|
| `textPrimary` on `#F8FAFC` | 15.9 | **17.06** | 我把 `#0F172A` 的相对亮度算低了 |
| 修法 `#4B5563` 的效果 | 6.0 / 5.2 | **7.22 / 6.78** | 上一版借的是 designpreview 的 237/222 两个底 |

> **关于评审给的 6.57 / 5.72**：那两个数建立在 **(237,239,244)** 与 **(222,224,229)** 两个底上，而这两底来自 **designpreview**。按本次返工的核心原则（只用产品像素），我替换成产品实测的 **7.22 / 6.78**。
> 若坚持写 6.57 / 5.72，等于继续引用预览稿底色，与「产品实测必须标明 Bundle」这条规则冲突。**这里选产品实测，并把差异写出来供你判断。**

#### 修法（按优先级，T335 已完成第 1 条）

1. ✅ **光斑已降**：`AppBackdrop.swift:37` 现在是 `scheme == .dark ? 0.10 : 0.08`，blur **140/150**（原 12%/16%、110/120）。已落地。
2. ⬜ **`textSecondary` 提深一档**（未做）：`#6B7280` → **`#4B5563`**。改后产品实测 **7.22:1**（页面底）/ **6.78:1**（最暗处），最差场景也有余量，不再卡在 4.34 边缘。
3. ⬜ **`textDisabled` 只用于真禁用态**：它现在被用在「装饰箭头」「×」这类有语义但非禁用的位置，那些该用 `textSecondary`。

> 依据：WCAG 2.1 AA 对 <18pt 正文要求 4.5:1；Apple HIG `accessibility.md` 要求足够对比度。对比度按 WCAG 相对亮度实算。

### 4.2 【已修复，保留作根因记录】玻璃曾在内容层

> **T335 已把这条修掉。** 保留是因为它解释「为什么用户觉得糊」，但「现状」部分已过期。

HIG 原文（`materials.md › Liquid Glass`，2025-09-09 修订）：

> **"Don't use Liquid Glass in the content layer."** Liquid Glass works best when it provides a clear distinction between interactive elements and content, and including it in the content layer can result in unnecessary complexity and a confusing visual hierarchy.

`layout.md › Visual hierarchy` 说得更直接：

> **"Differentiate controls from content."** Take advantage of the Liquid Glass material ... to provide a distinct appearance for **your controls**.

**Apple 的意思是：玻璃给控制层，实底给内容层。**

**现状（T335 后，产品）**：`CardContainer.swift:63` 写着「卡片底：v2.0 起是**不透明 surface + 发丝描边**，不再是玻璃」；代码是 `.background(AppColor.surface)`（`:68`）+ `.strokeBorder(AppColor.glassHairline, lineWidth: 1)`（`:71`）。原 `GlassCardSurface` / `glassEffect` 已移除（`:129` 注释记录了它曾存在）。

**产品实测印证「已不透明」**：`OrderDetailContent_accepted.png` 与 `Composition_orderCard.png` 的卡面纯背景行众数都是 **rgb(255,255,255)** —— 纯 `surface`，没有跟着背景漂。

**这条我原先的证据取错了源**：上一版我写「卡内左 244 → 右 242、跟着卡外背景 236 → 229 变」，那是 **designpreview 的画法**（它确实用玻璃）。产品侧当时也没修好（`CardContainer.swift:160` 曾是 `glassEffect(.regular)`），所以**诊断方向对、证据源错**。

**修法（已落地）**：`CardContainer` 用不透明 `AppColor.surface` + 1pt 发丝描边；玻璃只留在导航栏 / TabBar / 浮层 / 模态。

**仍建议**：`glassHairline` 这个名字已名不副实（卡面用实底 + 发丝线，没有玻璃了），可改名 `cardHairline`。

### 4.3 【已撤销】「产品按钮已是胶囊」这条不成立

**上一版我写「产品按钮已经是胶囊了，一处都别动」——错的，撤销。**

我量的 50.3pt / 四角全圆，量的是 **`DesignPreview` 的 `DKPrimaryButton(Capsule())`**（`glass-shots-v2/05-send-parcel.png`），不是产品。

**产品真值（T335 后）**：

| 项 | 值 | 出处 |
|---|---|---|
| 按钮最小高度 | **52pt** | `AppButton.swift:101` `.frame(minHeight: 52)` |
| 按钮圆角 token | **`AppRadius.button` = 14** | `AppSpacing.swift:54` |
| 形状 | **圆角矩形 14，不是胶囊** | 同上 + `AppButton.swift:98` |

所以 **v2 那条「按钮 48 → 52、圆角 14」是对的，而且已经落地**；我上一版说它是「退步」，说反了。

**这也顺手回答了「太长方形」里按钮占多少**：按钮 52 高配 r14，比例 1:3.7，本身不方。真正方的是**卡片**（316×153 那种长条），不是按钮。

**如果确实想要 Uber 那种胶囊感**，那是另一个决定（把 `AppRadius.button` 改成 `capsule`），需要 Lead 拍；在没拍之前，现状 r14 是自洽的。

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

| 角色 | token | 现在（**T335 后真值**） | 建议 | 依据 |
|---|---|---|---|---|
| 卡片（内容容器） | `Radius.card` | **20** | **保持 20** | 已落在 MD3 的 16–20 区间；产品实测 153pt 卡比例 1:7.7 |
| 输入框 | `Radius.input` | **14** | **保持 14** | 与按钮同档，MD3 medium–large |
| 按钮 | `Radius.button` | **14** | **保持 14**（若要 Uber 胶囊感另议，由 Lead 拍） | 52 高配 r14 = 1:3.7，比例不自方 |
| 状态胶囊 / chip | `Radius.capsule` | 9999 | 用于 chip / 分段 | Uber 全交互 999 |
| 图标托 | `AppTile.radius` | **8** | **保持 8** | 28 边长配 8，MD3 small 档 |
| 浮层 / 底部面板 | `Radius.sheet` | **缺** | **新增 28** | MD3 extraLarge 28 |
| 重点卡片 | — | — | **不加半径档**，改用 1pt `primary` 描边 / `primaryContainer` 底 | 圆角不承担层级，否则又回到「按尺寸分级」 |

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
| 内容卡片底 | ✅ **已改**：`AppColor.surface` 实心 + 1pt `glassHairline`（`CardContainer.swift:68,71`） | 保持 | HIG「内容层不用 Liquid Glass」 |
| 导航/TabBar/浮层 | material / glass | **保留** | HIG：玻璃属于控制层 |
| 页面底 | ✅ **已改**：光斑 8%/10%、blur 140/150（`AppBackdrop.swift:37`） | 保持；产品实测底 **248,250,252** | §4.1 |
| `textSecondary` | `#6B7280` | **`#4B5563`** | 产品实测：页面底 **7.22:1** / 光斑最暗处 **6.78:1**，全场景过 AA |
| `textDisabled` | `#9CA3AF`（2.43 / 2.28 ❌） | **保持值，缩小使用范围** | 只给真禁用态 |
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

## 7. 三页对比（改为产品快照；原版全部取自预览稿，已废）

> **本节的源已换**：上一版拿 `glass-shots-v2/{03-login,05-send-parcel,22-order-list}` 做对比，那是 **designpreview**。
> 本版改用 `Tests/OnwayUIKitTests/__Snapshots__/` 里的产品快照，并标出每个数字的来源 App。
> 「改后」是规格值，不是重绘稿（本卡边界只出文档）。

### 页 1：`LoginContent_default.png`（表单页 —— 对应「输入文本的地方很丑」）

产品实测：卡片 **316×153pt**、圆角名义 **20**（圆弧拟合 **20.75**）→ 比值 **1:7.7**；页面底众数 **rgb(248,250,252)**；卡面众数 **rgb(255,255,255)**。

| 项 | 改前（产品实测 / 源码） | 改后（规格） | 变化 |
|---|---|---|---|
| 卡面底 | **`#FFFFFF` 不透明**（已修，原为玻璃） | 保持 | ✅ 已达标 |
| 卡片圆角 | **20**（`AppRadius.card`） | 保持 | ✅ 1:7.7 已过 1/7 |
| 标签字号 | **`caption` 12**（`AppFormRow.swift:81`） | **`footnote` 13** | +1pt，与独立输入框统一 |
| 标签↔值 | **2pt 裸值**（`AppFormRow.swift:79`） | **4pt**（`xs`） | 回 4pt 网格 |
| 行上下内边距 | **4pt**（`AppFormRow.swift:91`） | **10pt** | 行高 ↑12，呼吸感 |
| 行间 | **无分割线**（`AppFormRow` 已是卡内行式） | 保持无 | ✅ 已达标 |
| 主按钮 | **52pt 高 / r14 不是胶囊**（`AppButton.swift:101`、`AppRadius.button`） | 保持，或由 Lead 决定是否改 `capsule` | 现状自洽 |
| 底部说明 | `textSecondary` 12pt，页面底 **4.62:1 ✅** | 提深至 `#4B5563` → **7.22:1** | 从"刚过线"到"有余量" |

### 页 2：`Composition_orderCard.png`（卡片密集页 —— 「长方形」最明显的一屏）

产品实测：卡片 **312×314pt**、圆角 **20** → 比值 **1:15.7**；卡面众数 **rgb(255,255,255)**。

| 项 | 改前（产品实测） | 改后（规格） | 变化 |
|---|---|---|---|
| 卡片圆角 | **20** | 保持 | **比值 1:15.7 —— 这正是「圆角≥高度1/7」判据不成立的地方**（§2.1） |
| 卡片高度 | **314pt** | 不强制压 | 「长方形」感来自高卡片，不是圆角 |
| 卡内留白 | 16pt（`cardPadding`） | 16pt 保持 | 已符合 HIG inset grouping |
| 卡片可点态 | 有 `isInteractive`，按下缩放 | 加 1pt `primary` 描边表达选中 | 形状变化比换底色可靠 |
| 卡间节奏 | 全部同宽同高同圆角 | 加 `featured`(16) 一档给主次 | 出现节奏 |

**这一页给出本轮最实用的一条**：`Composition_orderCard` 的 314pt 高卡在 r=20 下是 1:15.7，而 `LoginContent` 的 153pt 卡是 1:7.7。**同一套 token、同一个 r，一个达标一个不达标** —— 证明那种比值判据测的是内容量，不是设计质量。

### 页 3：`HomeContent_default.png` + `AppBackdrop_light.png`（页面底 / 光斑压力最大处）

产品实测：`HomeContent` 页面底众数 **rgb(248,250,252)**，纯背景行亮度范围 **R 239..248**；`AppBackdrop_light`（仅光斑层）众数 **rgb(237,244,243)**，范围 **R 237..238**。

| 项 | 改前（产品实测） | 改后（规格） | 变化 |
|---|---|---|---|
| 页面底 | **`#F8FAFC` 248,250,252** | 保持 | ✅ 与 token 一致 |
| 光斑最暗处 | **237,244,243** | 8%/10% 已落地（`AppBackdrop.swift:37`） | ✅ 已缓解 |
| `textSecondary` 对比 | 页面底 **4.62 ✅** / 最暗处 **4.34 ❌** | `#4B5563` → **7.22 / 6.78** | 最差场景也有余量 |
| `textDisabled` | 2.43 / 2.28 ❌ | 只用于真禁用态 | 收窄使用面 |

---

## 8. 分期建议（与 v2 §6 的差异）

v2 定的是 P1 token → P2 全量重录 → P3 逐页核对。我同意这个骨架，但**建议把"最痛的"提前**：

| 阶段 | 内容 | 为什么提前/保持 |
|---|---|---|
| **P0（新增，先做）** | `textSecondary` 提深 + `textTertiary` 新增 | 光斑降低已由 T335 做完；剩下这两项**不改变布局尺寸** → 不会让基线全红，可独立合入。属于「局部合规余量」，**不再是 Critical** |
| P1 | 圆角：`button`→capsule、`input` 保持、新增 `sheet/featured` | 只动 3 处 |
| P2 | 间距：标签 2→4、行 padding 4→10、输入 padding 8→12 | 会让基线变，与 P1 合并成一次重录 |
| P3 | 去分割线 + 分组留白 | 改动面最大，单独一轮 |
| P4 | 全量重录 + 逐页核对 | |
| P5 | 深色单独定值 + 深色截图 | 不能省 |

**P0 与 P1 都不改布局尺寸**，可以连续合入而不触发"全红中间态"。

---

## 9. 验收判据（可机器判）

> 状态按 **T335 合并后** 的产品真值标注。✅ = 已通过。

1. ✅ **内容层无玻璃**：`grep -c glassEffect Sources/OnwayUIKit/Primitives/CardContainer.swift` → **0**（已通过，`:129` 只剩注释）
2. ✅ **卡片底为纯色**：产品快照卡内取 ≥9 点，**极差 ≤ 2**；实测 `OrderDetailContent` / `Composition_orderCard` 卡面众数 **rgb(255,255,255)**，纯 `surface`
3. ✅ **页面底达标**：产品快照页面空白区（整行 ≥80% 同色的纯背景行）众数 **rgb(248,250,252)**，三通道 ≥242 ✓（旧稿写的 237/222 是 designpreview 的值，已作废）
4. 🔶 **灰色正文过 AA**：`textSecondary` 在**产品实测页面底 248** 上 **4.62:1 ✅**；但在**光斑最暗处 237,244,243** 上 **4.34:1 ❌**。→ **判据应写成「≥4.5 于页面底，且最暗光斑处不低于 4.5」**，后者目前未达成，靠 `#4B5563`（7.22 / 6.78）修
5. ⬜ **标签字号唯一**：`AppFormRow` 用 `caption` 12、`AppTextField` 用 `subheadline` 15 → 应收敛为 `footnote` 13 一种
6. ⬜ **无裸数值**：`AppFormRow.swift:79` 的 `spacing: 2` 与 `:74` 的 `frame(width: 20)` 应改为 token
7. ⬜ **发丝线统一**：`AppFormDivider.swift:127` 是 `height: 0.5`，而 `AppStroke.hairline` 是 **1** → 应收敛到一个值
8. ⬜ **深色截图齐全**：至少登录 / 表单 / 列表三页，且含「滚动到光斑最亮处」的一张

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
| 卡片圆角/高度 | 未规定 | **8（内容）/12（重点）** | 12（card）/16–20 可用，警告勿对信息密集卡用大圆角 | **未取到** | **20**（T335 后）；产品实测 153pt 卡 **1:7.7**、314pt 卡 **1:15.7** | **保持 20**；**不追比值**（该判据随卡高失效，§2.1） |
| 输入框圆角 | 未规定 | **8** | 8（small） | **未取到** | **14**（`AppRadius.input`，T335 后） | **保持 14**（与按钮同档；若回 8 需连按钮一起降） |
| 字号阶梯 | 34/28/22/20/17/17/16/15/13/12/11 | 52/36/32/24/20/18/16/14/12 | 有独立 type scale | **未取到** | 34/22/20/17/17/16/15/12/11 | 补 **13（footnote）** 用于字段标签 |
| 玻璃/材质用法 | **控制层用 Liquid Glass，内容层禁止** | 无玻璃，纯平面 + 影 | 无玻璃（用 elevation） | **未取到** | ✅ **已改**：内容卡不透明 `surface` + 发丝描边（`CardContainer.swift:68,71`） | 保持；玻璃只留导航/浮层 |
| 层级建立方式 | 字号+字重+对齐 | **字号阶梯+字重+留白**，少用线 | 色彩+高度 | **未取到** | **颜色两档 + 分割线** | **三档文字 + 留白分组，去行间线** |
