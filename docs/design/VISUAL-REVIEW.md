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
> **规则**：本文每个数字都标来源 App，并附可复算命令或文件行号。没标的一律视为未核实；先核当前值，再写结论。

---

## 0. 结论（三句话，已按返工修订）

1. **「按尺寸分级」——我原先写「推翻」，实际应为「一条推翻 + 一条确认」。**
   - **推翻的那条（仍然成立）**：验收判据「圆角 ≥ 高度的 1/7」**自相矛盾** —— 卡片越高越不可能满足，见 §2.1。
   - **确认的那条（我搞错了）**：`VISUAL-LANGUAGE-v2.md` §二 **在 2026-12-13 当天就已更正**为「按元素类型，不按尺寸」，而且**用的就是同一个例子**（`CandidateCard` 78↔92 跨 80pt）。所以「按尺寸分级」这一版并不存在，我是在打一个已经改掉的靶子。
2. **「太长方形」不能用固定圆角/高度比判达标。** 产品当前 `AppRadius.card = 20`（`AppSpacing.swift:56`，T335 后）。按已废弃的旧判据复算：153pt 卡需要 r ≥ 153/7 = **21.86 > 20**，314pt 卡需要 r ≥ **44.86 > 20**，**两张都不达标**；但该判据已在 `VISUAL-LANGUAGE-v2.md:135` 划掉，不能再拿它判定现行设计质量。真正成因见 §4.2。复算：`python3 -c "print(153/7, 314/7)"`。
3. **【已关闭】「玻璃感太重」与旧灰字 AA 问题均已由 T335 修复。** `CardContainer.swift:63` 现在就是**不透明 `surface` + 发丝描边**（v2.0 起不再是玻璃），`AppBackdrop` 已降到 **8%/10%**、blur **140/150**（`AppBackdrop.swift:37,44,51`）；且 `textSecondary` 当前值已是 **#4B5563**（`AppColor.swift:161`）。产品实测：页面底 **248,250,252** 上对比 **7.22:1**，光斑众数底 **237,244,243** 上 **6.78:1**，最暗精确像素底 **235,243,242** 上 **6.71:1**，全过 AA。旧 #6B7280 只保留在 §4.1 的历史对照中。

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

### 2.1 【已废弃，不再作为现行判据】旧「圆角 ≥ 高度的 1/7」为什么不能用

`VISUAL-LANGUAGE-v2.md:135` 已把这条判据划掉并标注「已废弃（2026-12-13）」；它替换为「圆角等于该元素类型的 token 值，读代码核对，不量像素比例」。因此本节只记录其失效原因，不把它当作当前 v2 的验收标准，也不再把它写成我对现行 v2 的推翻。

**为什么这条旧判据不成立**：固定 r=20 时，它只允许高度 ≤ 140pt；卡片内容一多就必然失败，与设计质量无关。

- 153pt（`LoginContent_default.png` 实测卡高）→ 旧判据需要 r ≥ 153/7 = **21.86 > 20**，不达标
- 314pt（`Composition_orderCard.png` 实测卡高）→ 旧判据需要 r ≥ 314/7 = **44.86 > 20**，不达标

**两张卡在旧判据下都不达标**（不是「一个过一个不过」）。现行核对方式是读 token：`AppRadius.card = 20`（`AppSpacing.swift:56`）。
复算命令：`python3 -c "print(153/7, 314/7)"` → `21.857... 44.857...`，均大于 20。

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
// 与当前源码一致（2026-12-13 复核；规则见上）
Radius.card      = 20       // AppSpacing.swift:56；内容卡片（当前值）
Radius.input     = 14       // AppSpacing.swift:52；输入框（当前值）
Radius.button    = 14       // AppSpacing.swift:54；当前值，不是 capsule
Radius.chip      = capsule  // AppRadius.capsule = 9999（AppSpacing.swift:40）；状态徽章/分段控件建议
AppTile.radius   = 8        // 图标托 28×28（AppSpacing.swift:98-102；当前值）
Radius.sheet     = 28       // 建议新增；当前 AppRadius 无 sheet
```

**与 §5.1 对齐**：现行值以源码为准——card **20**、input **14**、button **14**、tile **8**。把 button 改 capsule 或新增 sheet 28 是后续拍板项，不能写成现状；也不再写 card 12 / input 8 作为现行值。


---

## 3. 逐项复核 Lead 的 v2 数值

| v2 项 | v2 值 | 我的判断 | 理由 |
|---|---|---|---|
| 圆角**分级方式** | 按元素类型（§二已更正） | ✅ **确认** | v2 已按类型定值；旧 1/7 判据已在 `VISUAL-LANGUAGE-v2.md:135` 废弃（§2.1） |
| 输入框圆角 | 8 → 14（已落地） | ✅ **同意（已落地）** | 当前 `AppRadius.input = 14`（`AppSpacing.swift:52`）；上一版「保持 8」作废 |
| 卡片圆角 | 12 → 20（已落地） | ✅ **同意（已落地）** | 当前 `AppRadius.card = 20`（`AppSpacing.swift:56`）；不以高度比判达标（§2.1） |
| 按钮圆角 | 12 → 14（已落地） | ✅ **保持 14（非胶囊）** | 当前 `AppRadius.button = 14`（`AppSpacing.swift:54`）；是否改 capsule 是另一个拍板项 |
| 图标托圆角 | 12 → 10 | ⚠️ **不改** | 源码就是 28×28 / 8，文档写 40/12 是错的。8 对 28 边长已在 MD3 small 档，合适 |
| 表单标签↔值间距 | 2 → 4 | ✅ **同意** | 2pt 是硬编码、且不在 4pt 网格上（`AppFormRow.swift:79` 直接写 `spacing: 2`） |
| 表单行上下内边距 | 4 → 10 | ✅ **同意** | 现在 `AppSpacing.xs`=4（`AppFormRow.swift:91`），确实紧 |
| 输入框内边距 | 四边 8 → h14/v12 | ⚠️ **改为统一 12** | 8→非对称 14/12 会引入一个新特例；12 在 4pt 网格上，且与 `AppSpacing.md` 同源 |
| 主按钮高度 | 48 → 52 | ✅ **已落地 52pt**（`AppButton.swift:101`）；圆角 `AppRadius.button` = **14**（仍非胶囊） | 见 §4.3。旧稿「实测 50.3 / 胶囊」是 designpreview 的值，作废 |
| 玻璃：卡片改实心底 | ✅ | ✅ **强制同意（Apple 明文）** | §4.1。这条不是审美，是规范 |
| 玻璃：光斑减弱 | 12/16% → 8/10%（已落地） | ✅ **同意且已落地** | `AppBackdrop.swift:37,44,51` 当前为 8%/10%、blur 140/150（§4.1） |
| `AppScreen` 去 material | ✅ | ✅ **同意** | 与 HIG「内容层不用 Liquid Glass」一致 |
| 深色单独验 | 要求深色截图 | ✅ **同意且必须** | 深色下光斑让底色更飘，风险更高（§6） |

**一句话**：card/input/button 与光斑已由 T335 落地；本表只保留仍未落地的建议（标签间距、行 padding、输入内边距、字体统一等），不再把已落地 token 写成待改。

---

## 4. Lead 没写到的问题（我查出来 7 条）

### 4.1 【已关闭】T335 已修复：当前 textSecondary 在全部产品底色上过 AA

> **本节按当前产品复测后关闭。** 上一版按旧 token #6B7280 与预览稿底色得出「最暗处不达标」；当前 token 已是 **#4B5563**（`AppColor.swift:161`），且光斑已降级（`AppBackdrop.swift:37,44,51`），故旧结论只作历史对照，不再是 Medium 或局部风险。

#### 测量方法（可复核）

- **源 App**：`mobile_app/Tests/OnwayUIKitTests/__Snapshots__/`（产品快照，`OnwayUIKit` 渲染；不是 `com.onway.designpreview`）
- **新鲜度先查**：`git log -1 --format='%h %ad' --date=short -- mobile_app/Tests/OnwayUIKitTests/__Snapshots__/<文件>.png`
  - `LoginContent_default.png`、`Composition_orderCard.png`、`OrderDetailContent_accepted.png`、`AppBackdrop_light.png` = `f27e346 2026-12-13`（当前）
  - `HomeContent_default.png` = `edd7bb3 2026-12-11`（T335 前，**陈旧，本节剔除**；其精确像素含旧色 #6B7280 共 47 个、当前色 #4B5563 为 0 个）
- **纯背景行**：统计一行中**精确同色**像素占比 ≥80% 的行。`AppBackdrop_light.png` 是渐变，最大行同色占比仅 0.416，故精确纯背景行为 **0/200**，不能沿用「众数底」口径，改报精确色范围与最常见色。
- **对比度**：WCAG 相对亮度公式复算，输入 RGB 见下表；当前 token 先查 `grep -n "textSecondary" mobile_app/Sources/OnwayUIKit/Tokens/AppColor.swift` → `:161` 为 `0x4B5563`。

#### 产品实测结果（当前快照）

| 快照 | 精确纯背景行 | 页面底 / 光斑色 | 精确色计数（复核当前 token） |
|---|---|---|---|
| `LoginContent_default.png` | 314/350（90%） | 页面底众数 **rgb(248,250,252)**；R 248..255 | #F8FAFC 75262；当前 #4B5563 23；旧 #6B7280 0 |
| `OrderDetailContent_accepted.png` | 607/720（84%） | 页面色 **rgb(248,250,252)** 精确像素 106299；卡面白色 140180 | 当前 #4B5563 132；旧 #6B7280 0 |
| `AppBackdrop_light.png`（仅光斑层，渐变） | **0/200**；最大行同色占比 0.416 | R 范围 **235..240**；最常见 (237,244,243) 17776px；最暗精确像素 **(235,243,242)** | 不适用（无文字） |

**结论 1：当前产品页面底为 `#F8FAFC`(248,250,252)，与 token 一致。** 旧稿的 (237,239,244) / (222,224,229) 不再作为产品底色：前者未在本轮产品纯背景行中出现，后者未在本轮抽取的当前快照中出现。`HomeContent_default.png` 因是 T335 前陈旧快照，已从本节证据中剔除。

#### 对比度（WCAG 相对亮度实算，当前 token）

| token（当前值） | on 页面底 248,250,252 | on 光斑最暗精确像素 235,243,242 | on 卡面 `#FFFFFF` |
|---|---|---|---|
| `textSecondary` **#4B5563**（`AppColor.swift:161`） | **7.22** ✅ | **6.71** ✅（光斑众数底 237,244,243 为 6.78） | 7.56 ✅ |
| `textDisabled` #9CA3AF（light 值，`:164`） | 2.43 ❌ | 2.25 ❌ | 2.54 ❌ |
| `textPrimary` #0F172A | **17.06** ✅ | 15.84 ✅ | 17.85 ✅ |

**结论 2：当前 `textSecondary` 在页面底、光斑最暗处、卡面三处分别为 7.22 / 6.71 / 7.56，均 ≥ 4.5。本条关闭。**
旧 #6B7280 在同三处为 4.62 / 4.29 / 4.83（光斑众数底 237,244,243 为 4.34），只作历史对照，不再描述现状。

**结论 3：`AppColor.swift:145` 起的现行注释已承认旧「4.83:1」只适用于纯白底，并据此把 light 值改为 #4B5563（`:144-161`）。** 4.83 对「旧 #6B7280 + 白卡面」仍成立；对当前 #4B5563 + 白卡面应为 7.56。因此这里不是「只补一句即可」——源码已经重写注释并改值。

#### 第二轮订正（算错与过期前提）

| 项 | 上一版 | 本轮订正 | 说明 |
|---|---|---|---|
| `textPrimary` on `#F8FAFC` | 15.9 | **17.06** | 相对亮度算错 |
| `#4B5563` 的效果 | 6.0 / 5.2（未落地时的推算） | **7.22 / 6.78**（页面底 / 光斑众数底），最暗精确像素底 **6.71** | 已由 T335 落地；按产品像素复算 |
| `textSecondary` 当前值 | #6B7280（未做） | **#4B5563 已落地**（`AppColor.swift:161`） | 上一版查的是过期前提 |

> 早先给出的 6.57 / 5.72 建立在旧底色上，本轮以产品复算的 **7.22 / 6.78**（及最暗精确像素 **6.71**）取代，不再引用旧底色。

#### 状态（T335 已完成第 1、2 条）

1. ✅ **光斑已降**：`AppBackdrop.swift:37` 为 `scheme == .dark ? 0.10 : 0.08`，blur **140/150**（`:44,51`；原 12%/16%、110/120）已落地。
2. ✅ **`textSecondary` 已提深**：`#6B7280` → **`#4B5563`** 已落地（`AppColor.swift:161`）。产品实测 **7.22:1**（页面底）/ **6.78:1**（光斑众数底）/ **6.71:1**（最暗精确像素底）。
3. ⬜ **`textDisabled` 只用于真禁用态**（仍建议）：它现在被用在「装饰箭头」「×」这类有语义但非禁用的位置，那些该用 `textSecondary`。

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
| 卡片（内容容器） | `Radius.card` | **20** | **保持 20** | 已落在 MD3 的 16–20 区间；153pt 旧判据需 r≥21.86（判据已废弃，见 §2.1） |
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
| 补充说明 | `caption` 12 + `textSecondary` | 12 | **`caption` 12 + `textSecondary`（当前 #4B5563）** | 见 §5.4 |
| 最小字号 | `caption2` 11 | 11 | **11（HIG 底线，不再往下）** | HIG：iOS 最小 11pt |

### 5.4 颜色与材质

| 项 | 现在 | 建议 | 依据 |
|---|---|---|---|
| 内容卡片底 | ✅ **已改**：`AppColor.surface` 实心 + 1pt `glassHairline`（`CardContainer.swift:68,71`） | 保持 | HIG「内容层不用 Liquid Glass」 |
| 导航/TabBar/浮层 | material / glass | **保留** | HIG：玻璃属于控制层 |
| 页面底 | ✅ **已改**：光斑 8%/10%、blur 140/150（`AppBackdrop.swift:37`） | 保持；产品实测底 **248,250,252** | §4.1 |
| `textSecondary` | **#4B5563（当前，`AppColor.swift:161`）** | **保持** | 产品实测：页面底 **7.22:1** / 光斑众数底 **6.78:1** / 最暗精确像素底 **6.71:1**，全场景过 AA |
| `textDisabled` | `#9CA3AF`（light 值，`:164`；页面底 2.43 / 最暗处 2.25 ❌） | **保持值，缩小使用范围** | 只给真禁用态 |
| 第三档文字 | 无 | **新增 `textTertiary`（色值待定）**：须落在当前 #4B5563 与 #9CA3AF 之间，并满足 AA | 把现在被滥用的 secondary 语义拆开 |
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

产品实测：卡片 **316×153pt**、圆角名义 **20**（圆弧拟合 **20.75**）；153pt 按旧判据需 r≥21.86>20（判据已废弃，现行只核 token=20）；页面底众数 **rgb(248,250,252)**；卡面众数 **rgb(255,255,255)**。

| 项 | 改前（产品实测 / 源码） | 改后（规格） | 变化 |
|---|---|---|---|
| 卡面底 | **`#FFFFFF` 不透明**（已修，原为玻璃） | 保持 | ✅ 已达标 |
| 卡片圆角 | **20**（`AppRadius.card`，`AppSpacing.swift:56`） | 保持 | 不以高度比判达标（旧 1/7 判据已废弃，§2.1） |
| 标签字号 | **`caption` 12**（`AppFormRow.swift:81`） | **`footnote` 13** | +1pt，与独立输入框统一 |
| 标签↔值 | **2pt 裸值**（`AppFormRow.swift:79`） | **4pt**（`xs`） | 回 4pt 网格 |
| 行上下内边距 | **4pt**（`AppFormRow.swift:91`） | **10pt** | 行高 ↑12，呼吸感 |
| 行间 | **无分割线**（`AppFormRow` 已是卡内行式） | 保持无 | ✅ 已达标 |
| 主按钮 | **52pt 高 / r14 不是胶囊**（`AppButton.swift:101`、`AppRadius.button`） | 保持，或由 Lead 决定是否改 `capsule` | 现状自洽 |
| 底部说明 | `textSecondary`（当前 #4B5563）12pt，页面底 **7.22:1 ✅** | 保持 | 已有余量 |

### 页 2：`Composition_orderCard.png`（卡片密集页 —— 「长方形」最明显的一屏）

产品实测：卡片 **312×314pt**、圆角 **20**；314pt 按旧判据需 r≥44.86>20（判据已废弃，现行只核 token=20）；卡面众数 **rgb(255,255,255)**。

| 项 | 改前（产品实测） | 改后（规格） | 变化 |
|---|---|---|---|
| 卡片圆角 | **20** | 保持 | **旧判据需 r≥44.86>20（判据已废弃，§2.1）；现行按 token=20 核对** |
| 卡片高度 | **314pt** | 不强制压 | 「长方形」感来自高卡片，不是圆角 |
| 卡内留白 | 16pt（`cardPadding`） | 16pt 保持 | 已符合 HIG inset grouping |
| 卡片可点态 | 有 `isInteractive`，按下缩放 | 加 1pt `primary` 描边表达选中 | 形状变化比换底色可靠 |
| 卡间节奏 | 全部同宽同高同圆角 | **不新增半径档**；用 1pt `primary` 描边 / `primaryContainer` 底表达主次 | 与 §5.1 一致，圆角不承担层级 |

**这一页给出本轮最实用的一条**：同一套 token、同一个 r=20，153pt 卡按旧判据需 r≥21.86、314pt 卡需 r≥44.86，**两张都不达标**（且判据已废弃）。这证明高度比判据测的是内容量，不是设计质量；现行只核 token 值。

### 页 3：`AppBackdrop_light.png`（光斑渐变压力处；`HomeContent_default.png` 已剔除）

产品实测：`AppBackdrop_light.png` 是渐变，**精确纯背景行 0/200**（最大行同色占比 0.416），R 范围 **235..240**；最常见色 (237,244,243)，最暗精确像素 **(235,243,242)**。页面底 248,250,252 以当前快照 `LoginContent_default.png` / `OrderDetailContent_accepted.png` 为准（见 §4.1）。
`HomeContent_default.png` 为 `edd7bb3 2026-12-11` 的 T335 前陈旧快照（精确像素含旧 #6B7280 47 个、当前 #4B5563 0 个），**本页不采用**。复核命令：`git log -1 --format='%h %ad' --date=short -- mobile_app/Tests/OnwayUIKitTests/__Snapshots__/HomeContent_default.png`。

| 项 | 改前（产品实测） | 改后（规格） | 变化 |
|---|---|---|---|
| 页面底 | **`#F8FAFC` 248,250,252** | 保持 | ✅ 与 token 一致 |
| 光斑最暗处 | **(235,243,242)**（众数色 237,244,243；R 235..240） | 8%/10% 已落地（`AppBackdrop.swift:37`） | ✅ 已缓解 |
| `textSecondary` 对比 | 当前 #4B5563：页面底 **7.22 ✅** / 光斑众数底 **6.78 ✅** / 最暗点 **6.71 ✅** | 保持 | 全过 AA（已关闭） |
| `textDisabled` | 2.43 / 2.25 ❌ | 只用于真禁用态 | 收窄使用面 |


---

## 8. 分期建议（与 v2 §6 的差异）

v2 定的是 P1 token → P2 全量重录 → P3 逐页核对。我同意这个骨架，但**建议把"最痛的"提前**：

| 阶段 | 内容 | 为什么提前/保持 |
|---|---|---|
| **P0（已完成，仅剩第三档拍板）** | `textSecondary` 已改 #4B5563；`textTertiary` 是否新增待 Lead 定 | 前两项已由 T335 落地且不改变布局尺寸；本条关闭，**不再是 Critical** |
| P1 | 圆角收口：保持 card 20 / input 14 / button 14；`sheet` 28 是否新增单独拍板，不新增 featured 半径 | 与 §5.1 及源码一致 |
| P2 | 间距：标签 2→4、行 padding 4→10、输入 padding 8→12 | 会让基线变，与 P1 合并成一次重录 |
| P3 | 去分割线 + 分组留白 | 改动面最大，单独一轮 |
| P4 | 全量重录 + 逐页核对 | |
| P5 | 深色单独定值 + 深色截图 | 不能省 |

**已完成的 P0 不再占用排期；P1 只在新增 `sheet` 时才可能影响基线。**

---

## 9. 验收判据（可机器判）

> 状态按 **T335 合并后** 的产品真值标注。✅ = 已通过。

1. ✅ **内容层无玻璃**：`CardContainer` 当前底为 `AppColor.surface`（`:68`）；`glassEffect` 仅出现在 `:129` 的历史注释中。复核：`grep -n glassEffect mobile_app/Sources/OnwayUIKit/Primitives/CardContainer.swift`
2. ✅ **卡片底为纯色**：产品快照卡内取 ≥9 点，**极差 ≤ 2**；实测 `OrderDetailContent` / `Composition_orderCard` 卡面众数 **rgb(255,255,255)**，纯 `surface`
3. ✅ **页面底达标**：产品快照页面空白区（整行 ≥80% 同色的纯背景行）众数 **rgb(248,250,252)**，三通道 ≥242 ✓（旧稿写的 237/222 是 designpreview 的值，已作废）
4. ✅ **灰色正文过 AA（已关闭）**：`textSecondary` 当前 **#4B5563**（`AppColor.swift:161`）在页面底 248 上 **7.22:1**、光斑众数底上 **6.78:1**、最暗精确像素底上 **6.71:1**，均 ≥4.5。旧 #6B7280 的 4.62 / 4.34 只作历史对照。复算：`grep -n "textSecondary" mobile_app/Sources/OnwayUIKit/Tokens/AppColor.swift` + WCAG 公式（§4.1）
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
- `mobile_app/Sources/OnwayUIKit/Tokens/AppColor.swift`（13+ 色；`textSecondary` 当前值见 `:161`，旧 4.83 注释来源见 `:145-146`）
- `mobile_app/Sources/OnwayUIKit/Primitives/CardContainer.swift:68`（`AppColor.surface` 底）、`:129`（`GlassCardSurface` 已移除的历史注释）
- `mobile_app/Sources/OnwayUIKit/Primitives/AppFormRow.swift:79,91`（2pt / 4pt 硬编码）
- `mobile_app/Sources/OnwayUIKit/Primitives/AppTextField.swift:152`（四边 8pt 内边距）

**像素实测**
- 产品快照（当前，`f27e346 2026-12-13`）：`LoginContent_default.png`（精确纯背景行 314/350；#F8FAFC 75262px；当前 #4B5563 23px；旧 #6B7280 0px）、`OrderDetailContent_accepted.png`（607/720；#4B5563 132px；旧 #6B7280 0px）、`Composition_orderCard.png`（#4B5563 72px；旧 #6B7280 0px）、`AppBackdrop_light.png`（精确纯背景行 **0/200**，最大行同色占比 0.416，R **235..240**）
- 陈旧快照（剔除）：`HomeContent_default.png`（`edd7bb3 2026-12-11`，T335 前；旧 #6B7280 47px、当前 #4B5563 0px）。复核命令：`git log -1 --format='%h %ad' --date=short -- mobile_app/Tests/OnwayUIKitTests/__Snapshots__/HomeContent_default.png`
- `glass-shots-v2/`（designpreview）**不作为本版像素证据**，仅在返工说明中作历史对照
- 对比度按 WCAG 相对亮度公式复算，输入 RGB 与结果见 §4.1；每个关键数字旁均附命令或文件行号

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
| 卡片圆角/高度 | 未规定 | **8（内容）/12（重点）** | 12（card）/16–20 可用，警告勿对信息密集卡用大圆角 | **未取到** | **20**（T335 后）；产品实测 153pt 卡旧判据需 r≥21.86、314pt 卡需 r≥44.86（判据已废弃） | **保持 20**；**不追比值**（该判据随卡高失效，§2.1） |
| 输入框圆角 | 未规定 | **8** | 8（small） | **未取到** | **14**（`AppRadius.input`，T335 后） | **保持 14**（与按钮同档；若回 8 需连按钮一起降） |
| 字号阶梯 | 34/28/22/20/17/17/16/15/13/12/11 | 52/36/32/24/20/18/16/14/12 | 有独立 type scale | **未取到** | 34/22/20/17/17/16/15/12/11 | 补 **13（footnote）** 用于字段标签 |
| 玻璃/材质用法 | **控制层用 Liquid Glass，内容层禁止** | 无玻璃，纯平面 + 影 | 无玻璃（用 elevation） | **未取到** | ✅ **已改**：内容卡不透明 `surface` + 发丝描边（`CardContainer.swift:68,71`） | 保持；玻璃只留导航/浮层 |
| 层级建立方式 | 字号+字重+对齐 | **字号阶梯+字重+留白**，少用线 | 色彩+高度 | **未取到** | **颜色两档 + 分割线** | **三档文字 + 留白分组，去行间线** |
