# Onway 设计调研：从颜色驱动转向图标驱动

| 项 | 值 |
|---|---|
| 版本 | v1.0 |
| 作者 | Lead 设计 |
| 日期 | 2026-12-08 |
| 触发 | 用户否决颜色驱动方案：「我不希望是以颜色去驱动，而是更多是图标去驱动，因为颜色过多反而 AI 味很重。应该更多是通过简洁的背景色、好看的文字，以及比较有意思的图标」 |
| 定位 | 调研文档，不是设计稿。所有结论都要能落到执行 |
| 上游 | W29（诊断）、W30（三家 token）、`DESIGN-SYSTEM.md` v1.0、`COMPONENTS.md` v1.0 |
| 下游 | 视觉设计师 T32（SF Symbols 图标目录）以本文原则为输入 |

---

## 0. 一句话结论

**用户说的问题是真的，而且根因不是「颜色用多了」，是「让颜色承担了区分职责」。**

颜色一旦成为信息载体，就必然不断加色——6 个状态要 6 色，5 个服务类型又要 5 色，再加优先级、错误、成功、警告，很快就彩虹。而图标可以在同一颜色下承载任意多区分维度。

**本项目的改造方向：把「区分」从颜色手里拿走，交给图标；颜色收敛到 1 个强调色 + 中性阶。**

具体数值见 §5，本文的每条原则都标注了来源或推理过程。

---

## 1. 问题诊断：为什么现在的方案「AI 味重」

先把自己的问题说清楚，否则调研会变成盲目抄别人。

| # | 现象 | 为什么这是 AI 味 | 根因 |
|---|---|---|---|
| 1 | 6 个状态胶囊各一种色（灰/蓝/橙/琥珀/绿/红） | 彩虹式配色是 AI 生成图的头号特征 | 颜色承担了状态区分 |
| 2 | 服务类型徽章也用色区分 | 同屏色相数量失控 | 同上 |
| 3 | 背景用 accent + orange + teal 三色光斑 | 多彩渐变是 AI 味第二大来源 | 玻璃需要采样，随手选了三色 |
| 4 | 匹配度徽章、P/D 圆点、头像都是彩色 | 每个元素都在抢注意力 | 没有「谁是主角」的层级意识 |
| 5 | 状态色既用于胶囊底又用于文字 | 同色相自相冲突（已在 T30 修） | 缺少颜色使用规则 |

**诊断结论**：现在的设计**每个元素都在说话**。用户说「简洁的背景色、好看的文字、有意思的图标」——这三件事恰好是**让界面安静下来**的三个手段。

---

## 2. 七家参考：它们怎么用少颜色 + 图标做区分

除主 agent 已调研的 Grok / Grab / Uber，补充四家。选择理由：都是「信息密度高但视觉安静」的产品，与配送 App 的复杂度接近。

### 2.1 横向对比总表

| 维度 | Grok | Grab | Uber Base | Linear | Notion | Things 3 | Vercel Geist |
|---|---|---|---|---|---|---|---|
| **品牌色数量** | 1 | 1 | 3 | 1 | 1 | 1 | 1 |
| **强调色用途** | 仅链接/选中 | 品牌贯穿 | 品牌贯穿 | <5% 像素 | 品牌 + 图标 | 仅选中/主操作/勾选 | 几乎不用 |
| **主按钮色** | **文字色** | 品牌绿 | 品牌蓝 | 强调色 | 文字色 | 强调蓝 | 文字色（黑） |
| **中性色阶数** | 5 | 8 | Navy 系 | 6 | 7 | 4 | **10** |
| **图标风格** | 细线 1.5px | 圆润填充 | 细线 | 细线 1.5px | 单线 + emoji | 细线 | 细线 |
| **图标尺寸** | 16–22 | 20–24 | 16–24 | 16/20/24 | 16–20 | 17–22 | 16/20/24 |
| **字重策略** | 425/525/650 | 标准 | 4 类 | 300/400/510/590 | 标准 | 标准 | 标准 |
| **圆角** | 6–22 | 8/12/16 | **2–6** | 6–12 | 3–6 | 8–12 | 4–8 |
| **网格** | 4px | 8pt | 4px | 4px | 4px | 4pt | 4px |
| **透明度做层级** | 3–16% | 少 | 少 | 是 | 少 | 少 | 是 |

### 2.2 逐家要点

**Grok** — 最激进的「反强调」

| 项 | 做法 | 对我们的意义 |
|---|---|---|
| 主按钮 | 文字色，不是品牌色 | **整屏只有一处蓝**。这是克制的结果 |
| 强调色 | `#1084FE` 仅链接/选中 | 强调色 = 交互反馈，不是装饰 |
| 图标 | 细线 1.5px，单色 text-secondary | 图标本身不承担情绪，只承担识别 |
| 层级 | 白色 5–16% 透明填充 | 用透明度而非新色相做层级 |
| 画布 | 暖近黑 `#1E1D1D` | 带棕调的黑比冷灰有温度 |

> 来源：[Grok DESIGN.md](https://brands.nickharty.com/xai)、[aiwebstyle Grok 分析](https://www.aiwebstyle.com/styles/grok.html)

**Grab** — 单一品牌色贯穿

| 项 | 做法 | 对我们的意义 |
|---|---|---|
| 品牌色 | `#00B14F` 绿，一个用到底 | 不按服务类型分色 |
| 图标 | 圆润填充型 | 比细线亲切，适合生活服务 |
| 浅色为主 | 默认 light theme | 配送类 App 用户多在户外看，浅底更稳 |
| 网格 | 8pt | 简单好记，但比 4px 粗 |

> 来源：[Grab DESIGN.md](https://brands.nickharty.com/grab)、[Grab 设计系统分析](https://www.oppadu.com/tools/design-systems-site/brand/grab.html)

**Uber Base** — 激进简洁

| 项 | 做法 | 对我们的意义 |
|---|---|---|
| 色数 | **3 色**（Blue/Navy/Red） | 上限参考 |
| 圆角 | **2–6px 极小** | 工程感，但我们做卡片不合适 |
| 字体 | 4 类角色，比舒适值大一号 | 「bigger type than feels comfortable」 |
| 决策 | 「Fewer choices, faster decisions」 | 少选项 = 减少决策瘫痪 |

> 来源：[Uber Base 分析](https://www.linkedin.com/posts/subhra-saha-594774212_learninginpublic-designsystems-figma-activity-7481069247121539072-eB-t)

**Linear** — 细节克制的极致

| 项 | 做法 | 对我们的意义 |
|---|---|---|
| 强调色 | `#5E6AD2` 紫，**占屏 <5% 像素** | 给出量化上限 |
| 中性色 | `#08090A` 暖黑 / `#F7F8F8` 近白 / 多级灰 | 中性阶承担全部层级 |
| 字重 | 300 / 400 / **510** / 590 | 510 是 Linear 标志性中间字重 |
| 字体 | Inter Variable + `cv01`/`ss03` OpenType | 字重微调比换字体更有效 |
| 发丝线 | `rgba(255,255,255,0.06)` | 分割线极淡，几乎不可见 |

> 来源：[Linear AGENT.md](https://github.com/manavarya09/design-extract/blob/7d37734ef93c57daf358638322ffcb2c45118b3d/website/public/gallery/linear-app/linear-app-AGENT.md)、[Linear 风格拆解](https://github.com/ConardLi/garden-skills/blob/main/skills/web-design-engineer/references/style-recipes/linear.md)

**Notion** — 暖中性 + 图标承担个性

| 项 | 做法 | 对我们的意义 |
|---|---|---|
| 画布 | `#FFFFFF` 纯白 | 最干净的底 |
| 表面 | `#F7F6F3` 象牙 | 暖调表面，不是冷灰 |
| 文字 | `#37352F` 棕调近黑 | 不是纯黑，久看不刺眼 |
| 弱化 | `#787774` | 只有一个弱化灰，不搞多级 |
| 边框 | `#E9E9E7` | 极淡 |
| 强调 | `#2383E2` 蓝 | 只给链接与选中 |
| 图标 | **单线 + emoji 作页面图标** | 「个性」由图标承载，不由颜色承载 |
| 语义色 | 红/绿各 1 | 只在必要处 |

> 来源：[Notion DESIGN.md](https://github.com/opencoworkai/open-codesign/blob/ca833517a009bb194b95c7620005a8dc8b57bf88/apps/desktop/resources/templates/brand-refs/notion/DESIGN.md)

**Things 3** — 单一蓝色 + 大量留白

| 项 | 做法 | 对我们的意义 |
|---|---|---|
| 画布 | 纯白 `#FFFFFF` | — |
| 强调 | `#4F97FF` 蓝，**只用于三处**：选中、主操作、勾选填充 | 强调色用途清单化 |
| 第二色 | `#FFD60A` 仅 Today 星标 | 第二色只服务一个功能 |
| 表面 | `#F5F6F8` 极浅 | 卡片与底差异极小 |
| 分割线 | `#ECECEC` 发丝级 | — |
| 理念 | 「serene productivity」，界面应该消失 | 与用户诉求完全一致 |
| OS 26 | 已适配 Liquid Glass，「a touch of glass」 | **印证玻璃与少色可共存** |

> 来源：[Things 3 DESIGN.md](https://github.com/feimacode/open-design-agent-kit/blob/f99b3caeb91b7410d54610f3a2e41744adfccff7/packages/content/assets/open-design/design-systems/things-3-ios/DESIGN.md)、[Things for OS 26](https://culturedcode.com/things/blog/2025/09/things-for-os-26/)、[aiwebstyle Things 3](https://www.aiwebstyle.com/styles/things-3.html)

**Vercel Geist** — 灰阶系统化

| 项 | 做法 | 对我们的意义 |
|---|---|---|
| 色阶 | **10 个 scale**（Gray / Gray-alpha / Blue / Red / Amber / Green / Teal） | 色相少但每色阶步数多 |
| 灰阶用途 | 文字、图标、填充、边框、分割线**全部走灰阶** | 灰阶是主力，不是辅助 |
| 边框 | 「Draw each border once」 | 同一处不重复画边框 |
| 阴影 | 半透明材质阴影 | — |
| 品牌色 | 几乎不用，只在营销页渐变 | 产品界面里没有品牌色 |

> 来源：[Vercel Geist Colors](https://vercel.com/geist/colors)

### 2.3 七家共同点（这是最有价值的部分）

| # | 共同点 | 数据支撑 | 对我们的约束 |
|---|---|---|---|
| 1 | **品牌色 ≤ 1 个**（Uber 3 个是上限例外） | 7 家中 6 家为 1 | 我们收到 1 |
| 2 | **强调色只做交互，不做装饰** | Grok/Things/Linear 都明确限定用途 | 强调色不许用于「区分类型」 |
| 3 | **图标是细线单色** | 5 家细线，Grab 填充是唯一例外 | 用 SF Symbols 细线（系统默认） |
| 4 | **层级靠透明度/灰阶，不靠色相** | 全部 7 家 | 我们删掉 6 色状态 |
| 5 | **图标尺寸落在 16/20/24** | 5 家明确这三个值 | 定 3 档，不散 |
| 6 | **4px 或 8pt 网格** | 全部 | 我们用 4pt |
| 7 | **主按钮不一定用品牌色** | Grok/Notion/Vercel 用文字色 | 给我们的选项 |

**没有任何一家用彩虹色区分状态。** 这是本次调研最硬的结论。

---

## 3. 图标的规格：从参考里提炼可执行值

### 3.1 线宽

| 来源 | 线宽 | 画布 |
|---|---|---|
| Grok | 1.5px | 16–22 |
| Linear | 1.5px | 24 |
| Vercel | 1.5px | 16/20/24 |
| 马来西亚政府 DS（MYDS） | 1.5px @20×20 | 20 |
| Solar Icons（社区标准） | **1.5px 为标准，含圆点** | 24 |

**结论：1.5px 是行业事实标准。**

### 3.2 光学对齐（容易忽略但影响观感）

> 「圆形图标占 24×24 画布的 20×20 内安全区；方形图标占 18×18 内安全区以匹配视觉重量。」
> 来源：[9 Universal Icon Rules](https://mail.iconstash.io/Listicles/enterprise-saas-icon-rules/)

**SF Symbols 已内置这套光学对齐**，我们直接用系统图标即可，不要自绘。

### 3.3 尺寸档位

| 档 | 尺寸 | 用途 |
|---|---|---|
| S | 16pt | 行内徽章、密集列表 |
| M | 20pt | 列表项、Tab |
| L | 24pt | 卡片标题、模块入口 |

**只允许这三档。** 与 Linear/Vercel/Keyline 一致。

---

## 4. 文字层级：非标准字重的价值

### 4.1 参考做法

| 产品 | 字重 | 特点 |
|---|---|---|
| Grok | 425 / 525 / 650 | 比 400/700 细腻，中间档更丰富 |
| Linear | 300 / 400 / 510 / 590 | 510 是标志性中间档 |
| Uber | 4 类角色 | 少而明确 |
| Apple HIG | Regular / Medium / Semibold / Bold | 系统四档 |

### 4.2 关键洞察

**Grok 和 Linear 都用「非整数中间字重」**，因为 400 与 500 之间的视觉差在高密度界面里刚好够用，而 400→600 的跳跃太粗。

**但这对我们不适用**——原因见 §5.3：我们用 SwiftUI 语义字号，字重绑定在样式里，不能随意改数值。

---

## 5. 本项目的具体方案（核心章节）

前面是别人的做法，这一节是**我们怎么做**。

### 5.1 颜色收敛：从 6 色到 1 色

| 项 | 现在 | 改为 | 理由 |
|---|---|---|---|
| 状态胶囊 | 6 种色底 + 6 种色字 | **无色底 + 状态图标 + 单色文字** | 图标承担区分，颜色退出 |
| 服务类型 | 彩色徽章 | **图标 + 次级文字** | 同上 |
| 匹配度 | 蓝色胶囊 | **图标 + 数字**（`checkmark.seal` + 96%） | 同上 |
| P/D 圆点 | 蓝/橙实色 | **单色描边圆 + 字母** | 起终点靠 P/D 字母区分，不靠色 |
| 主按钮 | 青绿 `#0F766E` | **文字色**（浅底近黑 / 深底近白） | 学 Grok，整屏只有一处强调 |
| 强调色 | 青绿 + 橙 + teal | **1 个**（建议保留青绿 `#0F766E`，语义延续「低碳/顺路」） | 品牌延续性 |
| 背景 | 三色光斑 | **单色微光**（见 §6） | 消除多彩感 |
| 语义色 | success/progress/danger/info 四色 | **保留但降级**：仅用于图标着色，不用于填充 | 见 5.2 |

**收敛后色相总数：1 强调 + 4 语义（降级使用）+ 中性阶。**

对比现在：强调 1 + 状态 6 + 服务 5 + 语义 4 = 16 个色相 → **收敛到 5 个，降幅 69%**。

### 5.2 语义色怎么「降级」而不是「删除」

语义色不能全删——错误提示必须是红的，否则用户识别不了。

**规则：语义色只用于图标与文字，绝不用于大面积填充。**

| 用途 | 允许 | 禁止 |
|---|---|---|
| 错误提示 | 红色图标 + 红色文字 | 红色背景块 |
| 成功反馈 | 绿色图标 | 绿色大按钮 |
| 警告 | 琥珀图标 | 琥珀横幅底 |

**理由**：填充面积决定视觉重量。同一种红，画一个 16pt 图标 vs 填满一个按钮，后者会让整屏变红。Grok 和 Things 都是这个做法——语义色出现，但都是小面积。

### 5.3 状态如何用图标区分（本项目最关键的设计）

6 个状态必须有 6 个**形状差异明显**的图标。这是整个改造的核心。

| 状态 | SF Symbol | 形状特征 | 是否易混淆 |
|---|---|---|---|
| `PENDING` | `clock` | 圆形+指针 | 独特性高 |
| `ACCEPTED` | `checkmark.circle` | 圆形+勾 | 与 delivered 有风险 |
| `PICKED_UP` | `shippingbox` | 方形箱体 | 独特性高 |
| `IN_TRANSIT` | `truck.box` | 横向车形 | 独特性高 |
| `DELIVERED` | `checkmark.seal` | 锯齿圆章 | 与 accepted 有风险 |
| `CANCELLED` | `xmark.circle` | 圆形+叉 | 独特性高 |

**两个混淆风险要处理**：

| 风险对 | 问题 | 解法 |
|---|---|---|
| `ACCEPTED` vs `DELIVERED` | 都是「勾」 | `ACCEPTED` 用 `checkmark.circle`（空心圆勾），`DELIVERED` 用 `checkmark.seal.fill`（实心章）。**实心 vs 空心是形状差，不是颜色差** |
| `PICKED_UP` vs `IN_TRANSIT` | 都是「货」 | 箱子是**静止**（`shippingbox`），车是**运动**（`truck.box`）。语义差清晰 |

> **注意**：`PICKED_UP` 与 `IN_TRANSIT` 在旧方案里靠琥珀色深浅区分，色觉障碍下不可分。改用图标后这个问题彻底消失——这是图标驱动的一个额外收益，值得写进给用户的说明。

### 5.4 服务类型图标

| 类型 | SF Symbol | 语义 |
|---|---|---|
| `EXPRESS` | `bolt` | 快 |
| `SAME_DAY` | `sun.max` | 当日 |
| `SCHEDULED` | `calendar` | 预约 |
| `OPEN_BID` | `tag` | 可议价 |
| `PRIORITY` | `exclamationmark.2` | 优先 |

**服务类型与状态必须形态不同**：

| | 状态 | 服务类型 |
|---|---|---|
| 图标位置 | 胶囊内，与文字同行 | 文字前，无容器 |
| 有无底色 | 无（改造后） | 无 |
| 文字色 | `.primary` | `.secondary` |
| 字号 | `.caption` | `.caption` |

**靠「有无容器」与「文字色」区分两类信息，不靠颜色。**

### 5.5 文字层级：用 SwiftUI 语义样式，不自定义字重

| 层级 | 样式 | 用途 | 与 Grok 的差异 |
|---|---|---|---|
| L1 | `.headline`（17 semibold） | 业务对象名 | Grok 用 525，我们用系统 semibold |
| L2 | `.subheadline`（15 regular） | 重要值、副标 | — |
| L3 | `.caption`（12 regular） | 辅助说明 | — |
| L4 | `.caption2`（11 regular） | 元数据 | — |

**为什么不学 Grok 的 425/525/650**：

| 原因 | 说明 |
|---|---|
| SwiftUI 语义字号已绑定字重 | `.headline` 固定 semibold，改字重要写 `Font.system(size:)`，违反硬约束 |
| Dynamic Type 会失效 | 自定义字重通常伴随自定义尺寸，不跟随系统字号 |
| 收益递减 | 4 档语义样式已能覆盖我们的信息层级；Grok 需要 6 档是因为它信息密度更高 |

**这是「参考别人的原则，不照抄别人的数值」的例子。** 取它的「层级要细腻」，不取它的具体字重值。

### 5.6 间距与圆角

| 项 | 现在的值 | 建议 | 理由 |
|---|---|---|---|
| 网格 | 4pt | **保留 4pt** | 与 Linear/Uber/Vercel 一致 |
| 卡片圆角 | 24 | **降到 16** | 24 偏「消费级」，16 更工程感；Uber 用 2–6 极端，16 是折中 |
| 输入圆角 | 12 | **10** | 与 16 形成 16:10 比例 |
| 胶囊 | ∞ | **保留 ∞** | 状态与服务类型都用胶囊形态 |
| 卡片间距 | 24 | 24 | 不变 |
| 区块间距 | 32 | 32 | 不变 |

**圆角比例：16（卡片）: 10（输入）: ∞（胶囊）。** 比原来的 24:12 更收敛，接近 Things 3 的 8–12 与 Linear 的 6–12。

### 5.7 一句话规则卡（给视觉设计师执行用）

```
颜色：1 强调色（青绿）+ 中性阶；语义色只着色图标，不填充
状态：图标 + 文字，无彩色底；6 状态 6 个形状不同的图标
类型：图标 + 次级文字，无容器
图标：SF Symbols 细线，单色，三档 16/20/24
文字：4 档语义样式，不自定义字重
圆角：卡片 16 / 输入 10 / 胶囊 ∞
网格：4pt
主按钮：文字色（不是强调色）
```

---

## 6. 与 Liquid Glass 的冲突与解法

### 6.1 冲突是什么

| 约束 A | 约束 B | 冲突点 |
|---|---|---|
| 玻璃需要**可采样背景**才显形（W26 裁定） | 用户要求**少颜色** | 可采样内容通常靠彩色光斑提供，但彩色光斑 = AI 味 |

实测证据（T26 的教训）：纯白底上 `.glassEffect` 会退化成一块白圆角矩形，完全看不出玻璃。

### 6.2 四个候选方案对比

| 方案 | 做法 | 优点 | 缺点 | 判定 |
|---|---|---|---|---|
| A | 三色光斑（现状） | 玻璃效果最强 | 用户已否决，AI 味重 | ❌ 否决 |
| B | **单色微光**（accent 5–8%） | 玻璃可见 + 色相唯一 | 需调不透明度找平衡 | ✅ **推荐** |
| C | 纯背景 + 玻璃靠内容自身 | 最干净 | 玻璃几乎不可见，退化为描边卡片 | ⚠️ 备选 |
| D | `.regularMaterial` 系统材质 | 不采样背景，绝对稳定 | 失去 Liquid Glass 特性，用户要玻璃 | ❌ 否决 |

### 6.3 推荐方案 B 的具体参数

| 参数 | 值 | 理由 |
|---|---|---|
| 光斑数量 | **2 个**（不是 3 个） | 1 个太平，3 个太花 |
| 色相 | **只用 accent（青绿）** | 单色，符合收敛原则 |
| 不透明度 | **浅色 6–8% / 深色 10–12%** | 低于 5% 玻璃采样不到；高于 12% 又开始显色 |
| 模糊半径 | 100–120 | 保持柔和，避免边界可见 |
| 位置 | 对角分布（左上 + 右下） | 给玻璃提供两个方向的色差 |

**为什么深色要不透明度更高**：深色底更暗，同样 6% 的色差在深底上不可见，需提高。

### 6.4 一个更彻底的替代方案（备选）

如果单色微光仍嫌不够干净：

| 做法 | 说明 |
|---|---|
| 背景纯色 | 无光斑 |
| 玻璃只用 `.clear` | 极透明，靠描边与内容分层 |
| 卡片加发丝描边 | `outline` 1pt，参考 Linear 的 `rgba(255,255,255,0.06)` |
| 放弃「玻璃透背景」 | 接受玻璃退化为「半透明 + 描边」 |

**代价**：失去 Liquid Glass 的光学特性，用户明确要玻璃，风险高。**列为备选，不推荐。**

---

## 7. 落地影响：现有文档要改什么

| 文档 | 改动 |
|---|---|
| `DESIGN-SYSTEM.md` v1.0 | §1 色彩从 13 token 收敛；§6.1 状态胶囊 6 色表作废，改为图标方案 |
| `COMPONENTS.md` v1.0 | `StatusChip` / `ServiceTypeBadge` 重写；`CandidateCard` 等去掉彩色元素 |
| `ComponentShowcase.swift` | 按新规范重做（T30 产物需返工） |
| `GlassBackdrop.swift` | 三色光斑 → 单色双光斑 |
| 视觉设计师 T32 | SF Symbols 图标目录以 §5.3 / §5.4 为基础 |

### 7.1 一个必须说清的取舍

**这次改造会让界面「不那么好看」吗？**

短期看，会——颜色确实更少、更素。但：

| 维度 | 改造前 | 改造后 |
|---|---|---|
| 一眼记住 | 颜色多，但记不住哪个色对应什么 | 图标形状可记忆 |
| 色觉障碍可用性 | `PICKED_UP`/`IN_TRANSIT` 不可分 | 完全可分 |
| 扩展性 | 每加一种状态就要加一色 | 加状态只需加图标 |
| 「AI 味」 | 重 | 无 |

**图标驱动的真正收益不是「更好看」，是「可扩展且不失控」。** 这条建议写进给用户的说明。

---

## 8. 给用户的一句话总结

> 我们现在的 6 个状态用 6 种颜色区分，这确实是 AI 生成图的典型特征。调研了 Grok、Grab、Uber、Linear、Notion、Things 3、Vercel 七家产品，**没有一家用彩虹色区分状态**——它们都只用 1 个强调色，靠图标和文字层级做区分。
>
> 所以我们要做的不是「换一套更好看的颜色」，是**把区分这件事从颜色手里拿走，交给图标**。改完之后：颜色从 16 个色相收敛到 5 个；6 个状态用 6 个形状不同的图标区分（顺带解决了色觉障碍用户分不清「已取件」和「运输中」的问题）；主按钮改用文字色，整屏只有一处强调色。

---

## 附：参考来源汇总

| 产品 | 来源 |
|---|---|
| Grok | [DESIGN.md](https://brands.nickharty.com/xai)、[aiwebstyle](https://www.aiwebstyle.com/styles/grok.html) |
| Grab | [DESIGN.md](https://brands.nickharty.com/grab)、[oppadu 分析](https://www.oppadu.com/tools/design-systems-site/brand/grab.html) |
| Uber Base | [LinkedIn 分析](https://www.linkedin.com/posts/subhra-saha-594774212_learninginpublic-designsystems-figma-activity-7481069247121539072-eB-t) |
| Linear | [AGENT.md](https://github.com/manavarya09/design-extract/blob/7d37734ef93c57daf358638322ffcb2c45118b3d/website/public/gallery/linear-app/linear-app-AGENT.md)、[style recipe](https://github.com/ConardLi/garden-skills/blob/main/skills/web-design-engineer/references/style-recipes/linear.md) |
| Notion | [DESIGN.md](https://github.com/opencoworkai/open-codesign/blob/ca833517a009bb194b95c7620005a8dc8b57bf88/apps/desktop/resources/templates/brand-refs/notion/DESIGN.md) |
| Things 3 | [DESIGN.md](https://github.com/feimacode/open-design-agent-kit/blob/f99b3caeb91b7410d54610f3a2e41744adfccff7/packages/content/assets/open-design/design-systems/things-3-ios/DESIGN.md)、[OS 26 适配](https://culturedcode.com/things/blog/2025/09/things-for-os-26/)、[aiwebstyle](https://www.aiwebstyle.com/styles/things-3.html) |
| Vercel Geist | [Colors](https://vercel.com/geist/colors) |
| 图标规格 | [9 Universal Icon Rules](https://mail.iconstash.io/Listicles/enterprise-saas-icon-rules/)、[MYDS Icon](https://design.digital.gov.my/en/docs/design/icon)、[Solar Icons](https://solar-icons.dev/docs/v2/community/contributing) |

## 变更记录

| 版本 | 日期 | 变更 |
|---|---|---|
| v1.0 | 2026-12-08 | 首版。诊断 5 项 AI 味来源；调研 7 家产品（补充 Linear/Notion/Things 3/Vercel）；提炼 7 条共同点；给出本项目 7 项具体方案（颜色收敛 16→5 色相、状态图标化、圆角 24→16、主按钮改文字色）；对比 4 个玻璃冲突解法并推荐单色微光 6–8%。 |
