# Onway 统一视觉风格（定稿规格）

> **状态**：定稿，可直接实现。本文件是**规格**，不是审查报告（审查见 `VISUAL-REVIEW.md`）。
> **依据**：Apple HIG 原文 / Uber 公开 token / Material 3 / `OnwayUIKit` 源码真值
> **日期**：2026-12-13　**作者**：视觉设计师

## 来源标记（全文通用）

| 标记 | 含义 |
|---|---|
| 【HIG】 | Apple Human Interface Guidelines 原文，附节名 |
| 【Uber】 | Uber token 表（第三方整理，多份一致；官方 Base Web 页 404，**属二手**） |
| 【MD3】 | Material Design 3 官方 |
| 【现状】 | 现在代码里的真值（附文件名行号） |
| 【判断】 | 我的判断，**没有外部出处**，别当成权威 |

---

## 0. 先说一件必须先解决的事：现在有两套 token

这不是风格问题，是**根源**问题。同一款 App 里存在两份设计参数，且数值不同：

| token | DesignPreview（`DKTheme.swift`，**用户指定的视觉基准**） | 生产（`OnwayUIKit`，真实上线的） |
|---|---|---|
| 间距 xs/sm/md/lg/xl/xxl | 8 / 12 / 16 / 20 / 28 / 40 | 4 / 8 / 12 / 16 / 24 / 32 |
| 圆角 card | **16** | **12** |
| 圆角 control / button | 12 | 12 |
| 圆角 tile | **10** | **8** |
| 圆角 sheet | 28 | **无** |
| 主按钮形状 | **胶囊**（`DKPrimaryButton`） | **圆角矩形 12**（`AppButton.swift:98`） |
| 内容卡材质 | `glassEffect`（`CardContainer.swift:160`） | 同左 |

`docs/reviews/UI-AUDIT-20261212.md:5` 记着用户的原话：**「整体以 DesignPreview 为准」**。

所以：**设计基准是胶囊 + 卡片 16 + 大间距；线上跑的是方角按钮 + 卡片 12 + 小间距。** 用户说「没有一个统一风格」，说的就是这个——他看到的两个界面不是同一套东西。

**本规格的立场**：以 DesignPreview 为视觉基准（用户已指定），**把生产 token 改成能产出同样观感的数值**。§1 的刻度表就是唯一答案，两边都往这里收。

生产侧 `AppRadius.capsule` 目前**全项目只用过 1 处**（`OrderDetailView.swift:335`），等于胶囊在线上是死 token。这是要修的。

---

## 1. 风格定位（一句话）

> **Onway 是一把测量工具，不是一本画册：界面像仪表盘一样冷静、精确、可核验，所有注意力都留给"这一单在哪、我要做什么"。**

展开成三条可执行原则：

1. **密度优先，不做气氛。** 参考 Uber：**信息密集、元素紧凑、区块之间才留大空**（【Uber】"sections 64–96px apart, but elements within group tightly"）。不做渐变装饰、不做大插图。
2. **形状只服务两件事：可点、可读。** 可点的东西用胶囊（【Uber】所有交互 999px；【判断】呼应"这是一个按钮"），可读的东西用平底小圆角（卡片 16）。**不为了"好看"改形状。**
3. **颜色只有一个信号色。** 品牌青只表示"可点的文字"与"选中态"，**不用来大面积填充、不用来区分状态**（【现状】`AppColor.swift:73-74` 已立此规矩）。状态用语义色 + 形状 + 文案三重编码。

**一句话的反面**（这不是 Onway）：不学 Uber 的黑白海报感（我们是工具不是品牌广告），不学 iOS 26 的玻璃层叠（信息密度不允许），不做 Material 的大色块（我们是单一品牌色）。

---

## 2. 全局刻度（唯一一套，两边都往这里改）

### 2.1 间距 `AppSpacing`

| token | 值 | 用途 | 出处 |
|---|---|---|---|
| `xs` | **4** | 图标与文字、标签与值 | 4pt 网格【现状】 |
| `sm` | **8** | 组件内紧凑间距、行内元素 | 【现状】+【Uber】scale 含 8 |
| `md` | **12** | 卡片紧凑内边距、组内间距 | 【现状】+【Uber】 |
| `lg` | **16** | **卡片标准内边距**、按钮左右内边距 | 【现状】`cardPadding`；【HIG】inset grouping |
| `xl` | **24** | 区块之间 | 【现状】+【Uber】24 在刻度内 |
| `xxl` | **32** | 大区块、页面首尾 | 【现状】+【Uber】32 |
| `hero`（新增） | **40** | 页面级大留白（如引导页、空态上下） | 【判断】DesignPreview 的 40 需要落点 |
| `pageHorizontal` | **20** | 页面左右边距，全站统一 | 【现状】`AppSpacing.swift:27` |
| `cardPadding` | **16** | 卡片内边距 | 【现状】`AppSpacing.swift:29` |

**与 DesignPreview 的换算（改 DesignPreview 时照此收）**：`DK.Space.lg 20 → 16`（页面边距用 `page`）、`xl 28 → 24`、`xxl 40 → 40`、`xs 8 → 8`、`sm 12 → 12`、`md 16 → 16`。

> 为什么是 7 档而不是 Uber 的 11 档：**档位越多，选错的机会越多**。【判断】6–7 档足以覆盖移动端；Uber 的 4/6/10/14/18 是网页断点需要。

### 2.2 圆角 `AppRadius`

| token | 值 | 适用 | 出处 |
|---|---|---|---|
| `sm` | **6** | 极小徽标、进度条端头 | 【现状】 |
| `tile` | **8** | 图标托 28×28 | 【MD3】small=8；【现状】 |
| `input` | **8** | 输入框 | 【Uber】输入 8px；【MD3】small 8 |
| `control` | **12** | 分段控件、小容器、内嵌块 | 【MD3】medium 12（最常用档） |
| `card` | **16** | 所有内容卡片 | 【MD3】large=16 用于 card；【现状】DesignPreview 16 |
| `sheet`（新增） | **28** | 底部面板、模态容器 | 【MD3】extraLarge=28；【现状】DesignPreview 28 |
| `button` | **capsule** | 主/次/危险按钮 | 【Uber】所有交互 999；【现状】DesignPreview 胶囊 |
| `chip`（新增别名） | **capsule** | 状态徽章、分段选中块、头像 | 【Uber】999 + circle |

**两条硬规则**：
1. **可交互 → 胶囊**（按钮、chip、分段）。【Uber】"Sharp corners never appear on interactive elements."
2. **内容容器 → 16**，且**不随高度变化**。【MD3】圆角按组件角色映射，不按尺寸推导。

**与 DesignPreview 的换算**：`DK.Radius.tile 10 → 8`、`control 12 → 12`、`card 16 → 16`、`sheet 28 → 28`。

### 2.3 字号 `AppFont`

保留现有 9 档（全部是 HIG 语义样式，跟随 Dynamic Type），只补一个用途定义：

| token | 实际 | 用途 | 出处 |
|---|---|---|---|
| `display` | `.largeTitle` 34 | 仅欢迎页品牌字 | 【HIG】Large Title 34 |
| `titleLarge` | `.title2` 22 | 页面主标题 | 【HIG】Title2 22 |
| `title` | `.title3` 20 | 区块标题 | 【HIG】Title3 20 |
| `headline` | `.headline` 17 semibold | 卡片标题、按钮文字、列表主行 | 【HIG】Headline 17 |
| `body` | `.body` 17 | 正文、**表单值** | 【HIG】Body 17（iOS 正文基准） |
| `callout` | `.callout` 16 | 次要正文 | 【HIG】Callout 16 |
| `subheadline` | `.subheadline` 15 | 辅助说明 | 【HIG】Subheadline 15 |
| `footnote`（启用） | `.footnote` 13 | **字段标签** | 【HIG】Footnote 13 |
| `caption` | `.caption` 12 | 时间戳、徽章、极小标注 | 【HIG】Caption1 12 |
| `captionSmall` | `.caption2` 11 | 极限标注 | 【HIG】Caption2 11（**iOS 底线，不得更小**） |

**一条规则**：**字段标签统一 `footnote` 13**。现状是 `AppFormRow` 用 `caption` 12（7 页）、`AppTextField` 用 `subheadline` 15（1 页）——同一概念两个字号，这是"散"的直接来源。

### 2.4 行高与触控

| 项 | 值 | 出处 |
|---|---|---|
| 最小触控目标 | **44×44** | 【HIG】`accessibility.md`；【现状】`AppTouchTarget.minimum` |
| 按钮标准高 | **48** | 【现状】`AppTouchTarget.standard`；【判断】比 HIG 底线多 4pt 余量 |
| 列表行最小高 | **56** | 【Uber】表单行 56–64；【判断】iOS 列表行 44 偏紧，56 可容纳"标签+值"两行 |
| 表单行（标签+值） | **56** | 同上 |
| 发丝线 | **1** | 【现状】`AppStroke.hairline`；**禁止再用 0.5**（`AppFormDivider.swift:127` 现在是 0.5，与之冲突） |

### 2.5 迁移映射表 —— **按值对，不按名字对** ⚠️

> ## 不许按名字迁移。
>
> `AppSpacing.xs` 的值是 **4**，它对应的是 **`DK.Space.xxs`（4）**，不是 `DK.Space.xs`（8）。
>
> 按名字对名字（`App.xs → DK.xs`）会让**全站间距整体放大一格**。这个错误**不报错、不红测试、每个值都合法**，只会让所有页面看起来「松了一点」，没人说得清哪里不对。
>
> **规格写错能看出来，映射错看不出来。**

#### 为什么这条比规格本身更危险

规格里的 16 写成了 20，评审一眼能看出「这个卡片太肥」；但映射错是**全局同向偏移**：

- 编译通过 ✅
- 单测全绿 ✅（因为每个 token 都还是合法 CGFloat）
- 快照基线全红 ❌ —— 而且 160 张一起红，看起来像「有人动了组件」，排查方向会被带偏

所以这一节必须**先于** S1–S6 任何一步执行。

#### A. 间距：同值不同名（**前四档差一格**）

| 生产 token | 值 | → 正确对应 | 值 | ❌ 错误按名字对应 | 错误后的值 |
|---|---|---|---|---|---|
| `AppSpacing.xs` | **4** | **`DK.Space.xxs`** | 4 | `DK.Space.xs` | 8（**翻倍**） |
| `AppSpacing.sm` | **8** | **`DK.Space.xs`** | 8 | `DK.Space.sm` | 12 |
| `AppSpacing.md` | **12** | **`DK.Space.sm`** | 12 | `DK.Space.md` | 16 |
| `AppSpacing.lg` | **16** | **`DK.Space.md`** | 16 | `DK.Space.lg` | 20 |
| `AppSpacing.pageHorizontal` | **20** | `DK.Space.page` | 20 | — | 名字不同，反而安全 |
| `AppSpacing.cardPadding` | **16** | `DK.Space.md` | 16 | — | — |

**结论：4/8/12/16 四档整体错位一格。** 20 那档因为名字不同（`page` vs `pageHorizontal`）反而侥幸对上。

#### B. 间距：上段**根本没有对应值**（不能靠映射，必须定值）

16 往上两边就分叉了：

| 值 | 生产 `AppSpacing` | DesignPreview `DK.Space` | 处理 |
|---|---|---|---|
| 20 | （无档位，只有 `pageHorizontal`） | `lg` | **降为 16** 或只用于页面边距 |
| 24 | `xl` | **无** | 保留 24（本规格 §2.1 采用） |
| 28 | **无** | `xl` | **改为 24** |
| 32 | `xxl` | **无** | 保留 32 |
| 40 | **无**（本次新增 `hero`） | `xxl` | 新增 `hero = 40` |

**这不是"映射"，是"两边都要改"**：DesignPreview 的 `lg(20)` 与 `xl(28)` 在目标刻度里没有位置，必须落到 16 与 24。

#### C. 圆角：**同名不同值**（比 A 更危险）

| token 名 | 生产 `AppRadius` | DesignPreview `DK.Radius` | 危险 |
|---|---|---|---|
| **`card`** | **12** | **16** | 🔴 **同名，值差 4** |
| **`tile`** | **8** | **10** | 🔴 **同名，值差 2** |
| `control` | （无此名，用 `lg=12`） | **12** | 名字不同，值相同 |
| `sheet` | （无此名） | **28** | 生产缺这一档 |
| `input` | **8** | （无此名） | — |
| `button` | **12** | （无，用 capsule） | — |
| `capsule` | **9999** | （无此名） | 生产几乎没用（1 处） |

**为什么 C 比 A 更危险**：A 里名字差一格，动手的人会愣一下；C 里 `card` 就是 `card`，**名字完全对上，谁都不会怀疑**，于是 16 被静默写成 12，或者反过来。**越是同名，越要对着数值核。**

#### D. 字号：三种情况都有

| 生产 `AppFont` | 实际 | DesignPreview `DK.Font2` | 实际 | 情况 |
|---|---|---|---|---|
| `body` | 17 | `body` | 17 | ✅ 同名同值（唯一安全的一对） |
| **`title`** | **20**（`.title3`） | **`title`** | **28**（`.title`） | 🔴 **同名不同值，差 8** |
| `headline` | 17 semibold | `section` | 17 semibold | 同值不同名 |
| `subheadline` | 15 | `sub` | 15 | 同值不同名 |
| `caption` | 12 | `tag` | 12 medium | 同值，但 DK 多了 `.medium` 字重 |
| `display` | 34 bold | `display` | 34 bold | ✅ 同名同值 |
| `titleLarge` | 22（`.title2`） | （无） | — | 生产多一档 |
| `callout` | 16 | （无） | — | 生产多一档 |
| `captionSmall` | 11 | `meta` | **13** | 🔴 值不同（11 vs 13） |
| `monoDigits` | 17 mono | `numeric` | **20** mono | 🔴 值不同（17 vs 20） |

**`title` 这一对是全局最贵的坑**：页面主标题在 25 屏里每屏都有，20 与 28 差 8pt，肉眼立刻能看出"头重"。

#### E. 执行纪律（三条）

1. **禁止任何形式的全局重命名**（不做 `sed`/IDE rename）。逐文件、逐处、对着**数值**替换。
2. **每次替换后跑一次数值断言**，把"看起来对"变成"算出来对"：

```swift
// 生产侧：这些值一个都不许动
XCTAssertEqual(AppSpacing.xs, 4)
XCTAssertEqual(AppSpacing.sm, 8)
XCTAssertEqual(AppSpacing.md, 12)
XCTAssertEqual(AppSpacing.lg, 16)

// 设计侧：迁移后必须落在这个刻度上（注意 xxs 不是 xs）
XCTAssertEqual(DK.Space.xxs, 4)   // ← 4 在这里，不在 DK.Space.xs
XCTAssertEqual(DK.Space.xs, 8)
XCTAssertEqual(DK.Space.sm, 12)
XCTAssertEqual(DK.Space.md, 16)
```

3. **先改 DesignPreview，再改生产**（或反过来），**不许并行**。两边同时动，快照红了你分不清是哪边造成的偏移。

#### F. 一句话记忆法

> **间距：数值相等才搬，名字相等不算数。**
> **圆角与字号：名字相等更要核，因为同名的两个值不一样。**

---

## 3. 核心组件规格

每个组件给「尺寸 / 圆角 / 间距 / 字号 / 颜色 / 状态」。状态用**形状+文字+颜色**三重编码，不只靠颜色。

### 3.1 按钮 `AppButton`

**共同**：`minHeight = 48`（`AppTouchTarget.standard`）、`padding.horizontal = 16`（`lg`）、文字 `AppFont.headline`（17 semibold）、**圆角 `capsule`**、宽度默认 `maxWidth: .infinity`。

| 变体 | 填充 | 文字 | 描边 | 出处 |
|---|---|---|---|---|
| **主按钮** | `AppColor.primaryActionFill`（浅 #0F172A / 深 #F8FAFC，**深浅反相**） | `primaryActionLabel`（#FFFFFF / #0F172A） | 无 | 【现状】`AppColor.swift:120-126` |
| **次按钮** | 透明 | `AppColor.primary` | 1pt `AppColor.outline` | 【判断】 |
| **危险按钮** | 透明 | `AppColor.danger` | 1pt `AppColor.danger` | 【现状】`AppButton.swift:184` |
| **文字按钮** | 无 | `AppColor.primary` | 无 | 【现状】`AppButton.swift:202-205` |

**主按钮对比度（必须守住）**：浅色 #0F172A 底 + 白字 = **16.9:1**；深色 #F8FAFC 底 + #0F172A 字 = **16.9:1**。【判断】远高于 AA 4.5，这是反相方案的价值。

| 状态 | 表现 | 出处 |
|---|---|---|
| 常态 | 上述四变体 | — |
| **按下** | 缩放 0.98 + 不透明度 0.9，120ms | 【判断】iOS 无内置按压反馈，需显式给 |
| **禁用** | 填充 `AppColor.border`，文字 `AppColor.textDisabled`，**不可点**；**不降低到看不清** | 【判断】禁用≠隐藏，文字仍需可读 |
| **加载** | 文字替换为 `LoadingIndicator`（16pt），**按钮宽度不变**（防跳动） | 【判断】宽度稳定是硬要求 |

**禁用态对比度警示**：`textDisabled` #9CA3AF 在 `border` #E2E8F0 上只有 **1.9:1**。【判断】禁用按钮可以低于 AA（WCAG 豁免禁用控件），但**如果这个按钮还要被读**（例如"暂不可用，因为…"），就不能用禁用态，要用说明文字。

### 3.2 卡片 `CardContainer`

| 项 | 值 | 出处 |
|---|---|---|
| 圆角 | **16**（`AppRadius.card`） | 【MD3】large 16 |
| 内边距 | **16**（`cardPadding`）/ 紧凑 **12**（`md`） | 【现状】`CardContainer.swift:23-35` |
| 底色 | **`AppColor.surface` 实心**（浅 #FFFFFF / 深 #111827） | 【HIG】"Don't use Liquid Glass in the content layer" |
| 描边 | 仅当卡片与页面底色接近时加 1pt `AppColor.outline` | 【现状】`showsOutline` |
| 阴影 | **浅色无**；深色无 | 【现状】"深色不加阴影" |
| 最小高度 | 由内容撑开，**禁止 `frame(height:)`** | 【现状】`CardContainer` Preview 注释 |

| 状态 | 表现 | 出处 |
|---|---|---|
| **常态** | 实心底 + 16 圆角 | — |
| **可点**（`isInteractive`） | 常态 + 按下缩放 0.98 + `accessibilityElement(children: .combine)` | 【现状】`CardContainer.swift:83` |
| **选中** | 1pt `AppColor.primary` 描边 + `primaryContainer` 极淡底（#CCFBF1 / #0B3B36） | 【判断】形状变化比换底色更可靠 |
| **禁用** | 内容整体 `textDisabled`，**不加深遮罩**（遮罩会把文字压到不可读） | 【判断】 |

**卡片间关系**：卡片与页面底必须可区分。浅色 `#FFFFFF` on `#F8FAFC` 只有 **1.04:1**，【判断】**这就是为什么"卡片轮廓看不清"**——靠 1pt `outline` 或阴影补，不要靠调底色。

### 3.3 输入框 `AppTextField` / 表单行 `AppFormRow`

**两种形态，用途不同，不许混**：

| 形态 | 用在 | 圆角 | 内边距 | 底色 | 描边 |
|---|---|---|---|---|---|
| **卡内行式**（`AppFormRow` + `bareInput`） | 登录、注册、寄件四步 | 无（卡片即容器） | 行上下 **10**、标签↔值 **4** | 无 | **无** |
| **独立输入框**（`AppTextField`） | 单独出现的输入 | `input` **8** | 四边 **12**（`md`） | `surface` | 1pt `outline` |

**卡内行式（主力形态，7 个页面在用）**：

| 项 | 值 | 出处 |
|---|---|---|
| 行高 | **56** | §2.4 |
| 行上下内边距 | **10** | 【判断】原为 4（`xs`），过紧 |
| 标签字号 | **`footnote` 13** | 【HIG】Footnote 13 |
| 标签色 | `AppColor.textSecondary` | 【现状】 |
| 标签↔值间距 | **4**（`xs`） | 【判断】原为裸值 2，不在 4pt 网格 |
| 值字号 | **`body` 17** | 【HIG】Body 17 |
| 值色 | `AppColor.textPrimary` | 【现状】 |
| 图标槽 | **20** 宽（`frame(width: 20)`），与标签左缘对齐 | 【现状】`AppFormRow.swift:74` |
| 行间 | **无分割线**；组内间距 12，组间 24 | 【判断】见 §5 |

| 状态 | 表现 | 出处 |
|---|---|---|
| **空** | 显示 placeholder，色 `textDisabled`；**标签始终可见** | 【HIG】`text-fields.md`：标签需始终存在 |
| **聚焦** | 行底 `primary.opacity(0.14)` 浅色块（负 padding 外扩，布局零变化）；描边 1pt→1.5pt（仅独立输入框） | 【现状】`AppTextField.swift:86-93`、`:230-238` |
| **已填** | 值用 `textPrimary`，标签保持 `textSecondary` | 【判断】 |
| **错误** | 描边 `AppColor.danger` 1pt + 行内错误文案（`caption` 12 + `danger`），**已填内容必须保留** | 【现状】`AppTextField.swift:76` |
| **禁用** | 值 `textDisabled`，底 `background`；**标签仍可见** | 【HIG】标签不消失 |

**错误态优先级高于聚焦态**：【现状】`strokeColor` 注释已立此规矩（错误 > 聚焦 > 常态），别改。

### 3.4 列表行 `AppListRow`

| 项 | 值 | 出处 |
|---|---|---|
| 最小高 | **56** | §2.4 |
| 左右内边距 | **16** | 【现状】`lg` |
| 图标托 | **28×28**，圆角 **8**（`AppTile`） | 【现状】`AppTile.size/radius` |
| 图标与主文字间距 | **8**（`sm`） | 【现状】`AppListRow.swift:55` |
| 主文字 | `AppFont.body` 17 | 【现状】 |
| 次文字 | `AppFont.caption` 12，`textSecondary` | 【现状】 |
| 尾部值 | `AppFont.subheadline` 15 | 【现状】`AppListRow.swift:86` |
| 箭头 | `AppIcon.Nav.forward`，`textDisabled`，**纯装饰、读屏隐藏** | 【现状】与 `SendParcelView.swift:499-502` 同一处理 |

| 变体 | 表现 | 出处 |
|---|---|---|
| **常态** | 图标托 + 主文字 +（可选）次文字 | — |
| **可点** | 常态 + 按下底色 `tileFill` + 尾部箭头 | 【判断】 |
| **带图标** | 有 `28×28` 底托；**无图标时不占位**（不留 28pt 空洞） | 【判断】 |
| **带箭头** | 只表示"可进入下一层"；**不可点时不许画箭头** | 【判断】死箭头是可访问性缺陷 |
| **分组标题** | `AppFont.caption` 12 + `textSecondary` + 全大写或句首大写，上下间距 8/8 | 【HIG】列表分组用次级文字而非分割线 |

### 3.5 选择器 / 选择格 `AppChoiceGrid` · `AppSegmentedControl`

| 项 | 选择格（图标+文字格） | 分段控件 |
|---|---|---|
| 尺寸 | 宽等分，高 **≥72**，含图标 24 + 文字 13 | 高 **40**，全宽 |
| 圆角 | `control` **12** | `chip` **capsule** |
| 未选 | 底 `tileFill`，文字 `textSecondary` | 文字 `textSecondary` |
| 选中 | 底 `primaryContainer` + **1pt `primary` 描边** + 文字 `primary` | 底 `surface` + 阴影无 + 文字 `textPrimary` |
| 禁用 | 底 `tileFill` @50%，文字 `textDisabled` | 文字 `textDisabled` |
| 出处 | 【判断】+【现状】`AppChoiceGrid` | 【Uber】分段为胶囊；【现状】`AppSegmentedControl` |

**规则**：选中态**必须有描边或形状变化**，不能只换底色——浅色 `primaryContainer` 与 `tileFill` 亮度接近，只换底色在户外看不清。【判断】

### 3.6 空态 `EmptyStateView`

| 部位 | 规格 | 出处 |
|---|---|---|
| 图标 | SF Symbol 48pt，`textSecondary`，置于 **96×96** 圆形 `primaryContainer` 底 | 【判断】圆底给"落点"，避免图标飘在空白里 |
| 标题 | `AppFont.title` 20 semibold，`textPrimary` | 【HIG】Title3 20 |
| 说明 | `AppFont.subheadline` 15，`textSecondary`，最多 2 行，居中 | 【HIG】Writing：空态要邀请下一步 |
| 主操作 | 主按钮（胶囊，48 高），宽度 `maxWidth: .infinity` 或 240 | 【判断】 |
| 上下留白 | 40（`hero`） | 【判断】 |
| 文案要求 | 说明**为什么空** + **能做什么**，不用"暂无数据" | 【HIG】`writing.md`：空态要邀请下一动作 |

### 3.7 状态徽章 `StatusChip`

| 项 | 值 | 出处 |
|---|---|---|
| 形状 | **胶囊**（`chip`） | 【Uber】999 |
| 内边距 | 上下 **4**（`xs`）、左右 **8**（`sm`） | 【现状】`StatusChip.swift:95-96` |
| 字号 | **`caption` 12** | 【现状】`StatusChip.swift:90` |
| **高度** | **不设固定高度**（禁止 `frame(height: 24)`） | 【现状】`StatusChip.swift:94`：固定高度会裁掉 AX 大字号 |
| 结构 | 可选 **6pt 圆点** + 文字 | 【现状】`StatusChip.swift:108` |

**业务状态 → 语义色映射**（颜色 + 文字双编码，不靠颜色单独区分）：

| 业务状态 | 语义色 | 文字（示例） |
|---|---|---|
| `DELIVERED` | `AppColor.success` #15803D / #4ADE80 | Delivered |
| `PICKED_UP` / `IN_TRANSIT` | `AppColor.progress` #B45309 / #FBBF24 | In transit |
| `PENDING` / 待接单 | `AppColor.info` #1D4ED8 / #60A5FA | Waiting |
| `CANCELLED` | `AppColor.danger` #B91C1C / #F87171 | Cancelled |
| `ACCEPTED` | `AppColor.textSecondary` | Accepted |

出处：【现状】`AppColor.swift:186-193`（三个语义色）+【判断】映射表。

---

## 4. 页面模板（三类）

### 4.1 列表页（订单列表 `22-order-list`）

```
┌─ 页面底 AppColor.background（无光斑、无玻璃）────────┐
│ ← 20pt                                          │
│  Order list                    ← titleLarge 22   │
│  {次级说明}                     ← subheadline 15  │
│                                                 │
│  ┌─ 卡片 card 16 · padding 16 ─────────────┐    │
│  │ [托28] 主文字 body 17      [chip]  [›] │    │
│  │       次文字 caption 12                │    │
│  │       分割线 1pt outline（仅卡内分行）  │    │
│  │ [托28] 主文字 …                        │    │
│  └────────────────────────────────────────┘    │
│          ↕ 卡片间 12（同组）/ 24（跨组）          │
│  ┌─ 卡片 ────────────────────────────────┐    │
│  └────────────────────────────────────────┘    │
└─────────────────────────────────────────────────┘
```

- 页面左右 `pageHorizontal 20`；首元素距标题 `24`（`xl`）；卡片间 `12`
- 列表**不用** `List` 系统控件（要自定义卡片节奏），但**保留**滑动返回
- 空态用 §3.6
- 强调：【判断】**卡片之间必须留 12pt 缝**——紧贴会造成"一整块白板"，这是"太长方形"的成因之一

### 4.2 表单页（寄件四步 `05-send-parcel`）

```
┌─ 页面底 ────────────────────────────────────────┐
│ ←                                               │
│  Parcel details                ← titleLarge 22   │
│  Step 1 of 4                   ← subheadline 15  │
│  ▬▬▬▬ ──── ──── ────          ← 步骤条 4pt 高    │
│                                                 │
│  What are you sending?         ← title 20        │
│  [选择格][选择格][选择格][选择格]  ← §3.5        │
│                                                 │
│  ┌─ 卡片 card16 · padding 16 ──────────────┐    │
│  │                                         │    │
│  │  [20] 标签 footnote 13  textSecondary   │    │
│  │       值 body 17        textPrimary     │    │
│  │        ↕ 标签↔值 4 · 行上下 10 → 行高 56 │    │
│  │  （无分割线，组内留白 12）                 │    │
│  │                                         │    │
│  │  [20] 标签 …                            │    │
│  └─────────────────────────────────────────┘    │
│  ⓘ 说明文字 caption 12 · textSecondary · 上下8   │
│                                                 │
│  ┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓              │
│  ┃          Continue             ┃ ← 胶囊 48 高  │
│  ┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛              │
└─────────────────────────────────────────────────┘
```

- **主按钮在滚动内容末尾**，不做固定底栏（【现状】与 C8/B9 一致）
- 字段组之间 `24`（`xl`），组内**不分线**
- 说明文字距卡片 `8`（`sm`），色 `textSecondary`
- **一屏只放一组字段**（4 步各一屏），不要堆三组

### 4.3 地图页（追踪 / 承运路线 `15-carry-route`）

```
┌─ 地图（占位版式，不接 MapKit）───────────────────┐
│ [胶囊] Navigate to drop-off · 9.4 / 18min        │  ← 地图胶囊 chip
│  ░░░░░░░░░░░░░░░░░░░░░  ← 地图块，圆角 control12 │
│  ░░  P ┄┄┄┄ D  ░░░░░░░░                          │
│  ░░░░░░░░░░░░░░░░░░░░░                            │
└───────────────────────────────────────────────────┘
  ↕ 12
┌─ 卡片：当前态 ───────────────────────────────────┐
│ [24] 标题 title 20                                │
│      副文案 subheadline 15 · textSecondary        │
│   ●━━●────○────○  ← 里程碑条（实心/光环/空心）    │
│   标签 caption 12                                 │
└───────────────────────────────────────────────────┘
  ↕ 12
┌─ 卡片：对方 ── [托28] 名称 + 次行 ── Call [›] ───┐
└───────────────────────────────────────────────────┘
  ↕ 12
┌─ 卡片：路线三段 KeyValue ────────────────────────┐
└───────────────────────────────────────────────────┘
  ↕ 16
┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓
┃        Open in Maps            ┃ ← 胶囊
┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛
```

- 地图块**高度 128**（`xxl × 4`→【判断】取 128，落在 4pt 网格）
- 浮层胶囊**叠在地图左上**，不遮 P/D 标记
- **地图上不画车辆实时位置**（【现状】M-10 已裁定）
- 底部主按钮**只在承运方出现**；寄件方无主按钮，只留一行说明

---

## 5. 什么不要做（会让风格立刻散掉）

1. **不要把玻璃用在卡片上。** 【HIG】`materials.md`："Don't use Liquid Glass in the content layer." 玻璃只给导航栏、TabBar、浮层。卡片一律实心 `surface`。
2. **不要在页面上叠彩色光斑做大背景。** 实测光斑会把页面底从 `#F8FAFC` 压到 237 / 222，直接吃掉灰色文字的对比度。【判断】**要么去掉光斑，要么把页面底定义成它实际显示的颜色**，不能定义一套、渲染另一套。
3. **不要给卡片 `frame(height:)`。** 卡片由内容撑开（【现状】`CardContainer` 注释）。固定高度必然在 AX 大字号下裁字。
4. **不要用固定高度的 chip。** （【现状】`StatusChip.swift:94` 明令禁止 `frame(height: 24)`。）
5. **不要一个概念两个字号。** 字段标签就是 `footnote 13`，卡片标题就是 `headline 17`。出现第二种写法就是漂移。
6. **不要用颜色单独表达状态。** 每个状态必须"颜色 + 文字"，必要时再加形状。色盲用户与灰度截图都要能分辨。
7. **不要给不能点的东西画箭头。** 死箭头比没箭头更糟（【现状】已在 `SendParcelView.swift:495-498` 立规）。
8. **不要在卡片里再套描边容器。** 卡片就是容器；卡内再有白框 = 两层边界，视觉上"表格化"。
9. **不要引入第二个品牌色。** 品牌青 `primary` 只做"可点/选中"信号；状态色只做语义。**没有"装饰色"。**
10. **不要写死字号。** 只用 `AppFont` 语义样式；`Font.system(size:)` 会断 Dynamic Type。
11. **不要用 0.5pt 和 1pt 混着画线。** 发丝线只有 `AppStroke.hairline = 1`。
12. **不要为"好看"改圆角。** 圆角由角色决定（§2.2），不随元素尺寸推导——否则同一张卡多一行内容就得换圆角。

---

## 6. 落地顺序（把两套 token 收成一套）

| 步 | 动作 | 影响面 |
|---|---|---|
| **S1** | `AppRadius.button → capsule`、`AppRadius.card 16`、新增 `sheet 28` / `chip` | 所有按钮与卡片，**视觉变化最大、收益最大** |
| **S2** | `AppSpacing` 加 `hero 40`；`AppFormRow` 标签 `footnote 13`、标签↔值 4、行上下 10 | 7 个表单页 |
| **S3** | `CardContainer` 去 `glassEffect` 改实心；`AppBackdrop` 光斑降到 6/8% | 全部页面 |
| **S4** | `AppFormDivider` 0.5 → `AppStroke.hairline`；`AppTextField` 四边 12 | 局部 |
| **S5** | DesignPreview 的 `DKTheme` 按 **§2.5 迁移映射表**对齐（**按值对，不按名字对**；`App.xs(4)` ↔ `DK.xxs(4)`）。目的：让它继续当"设计基准"而不是"另一套实现" | 设计预览 |
| **S6** | 全量重录基线 + 深色补齐 | 160 张（以实际计数为准） |

**S1 单独就能回答用户"太长方形"**：全站按钮从 12 方角变胶囊，是观感变化最明显的一步，且不动任何布局尺寸。

---

## 7. 数值出处汇总（外部依据 / 我的判断，分开列）

### 有外部出处

| 数值 | 出处 |
|---|---|
| 卡片圆角 16 | 【MD3】shape scale large=16，用于 card |
| 输入框圆角 8 | 【Uber】inputs radius 8；【MD3】small=8 |
| 按钮胶囊 | 【Uber】所有交互元素 999px；【HIG】"Differentiate controls from content" |
| sheet 28 | 【MD3】extraLarge=28 |
| 图标托 8 | 【MD3】small=8 |
| 最小触控 44 | 【HIG】`accessibility.md` |
| 字号 34/28/22/20/17/17/16/15/13/12/11 | 【HIG】`typography.md` iOS Large 默认档 |
| 正文 17 / 最小 11 | 【HIG】iOS 默认 17pt、最小 11pt |
| 表单行 56 | 【Uber】表单行 56–64（区间下沿） |
| 卡片内边距 16 | 【HIG】inset grouped 惯例 |
| 内容层不用 Liquid Glass | 【HIG】`materials.md` 原文 |
| 间距刻度含 4/8/12/16/24/32 | 【Uber】scale 含这些值 |

### 我的判断（**没有外部出处，请当作我的意见**）

| 数值/规则 | 我的理由 |
|---|---|
| 间距 7 档（含新增 `hero 40`） | 档位多则选错多；40 给页面级留白一个落点 |
| `control 12` 用于分段/小容器 | MD3 medium 12 是最常用档，但**具体用在哪是我的分配** |
| 表单行上下内边距 10 | 4pt 网格内，10 能让 56 行高成立且不显空 |
| 标签↔值 4 | 回到网格；2 会显得标签"粘"在值上 |
| 卡片间 12 / 组间 24 | 让卡片有缝，避免连成白板 |
| 选择格高 ≥72 | 图标 24 + 文字 13 + 上下留白 |
| 选中态加 1pt 描边 | 浅色下 `primaryContainer` 与 `tileFill` 亮度太近 |
| 地图块高 128 | 4pt 网格内，能同时放折线与两个 pin |
| 空态图标 48pt / 圆底 96 | 视觉重量与 `title 20` 匹配 |
| 按下缩放 0.98 / 120ms | iOS 无内置按压反馈，需显式补 |
| 状态色映射表 | `AppColor.swift` 三个语义色在那儿，**怎么映射到业务状态是我的分配** |
| S1–S6 顺序 | 按"视觉收益 / 改动风险"排 |

### 明确搜不到

- **Uber 官方 Base Web 的 spacing 文档**：`baseweb.design/foundations/spacing/` 返回 **404**。本文件所有 Uber 数值来自多份第三方整理的 `DESIGN.md`（互相一致），**属二手证据**。
- **Lalamove / Grab 的 spacing / radius 公开值**：**没有**。它们只公开功能改版文章，不含设计 token。所以本文件**没有引用它们**，不编。
