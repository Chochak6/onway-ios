# Onway SF Symbols 图标目录 ICON-CATALOG

| 项 | 值 |
|---|---|
| 版本 | v1.0 |
| 作者 | 视觉设计师 |
| 日期 | 2026-12-08 |
| 上游依据 | `W29`（icon-driven-ruling，颜色驱动 → 图标驱动）、`W30`（Grok/Grab/Uber 三家调研）、`docs/design/DESIGN-SYSTEM.md` v1.0、`docs/design/COMPONENTS.md` |
| 覆盖范围 | 6 状态 + 5 服务类型 + 12 模块入口 + 10 动作，共 **33 个图标** |
| 平台约束 | iOS 16+ / SF Symbols 4.0+ |
| 本文件负责 | 每个图标的名称、语义、尺寸、位置、歧义检查、风格一致性 |

---

## 0. 三条结论

1. **全部 33 个名称都在真机符号库里核验过**，不是凭印象写的。核验方法：读系统 `/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist`（9649 个符号 + 逐符号 iOS 版本），再用 AppKit 渲染成 PNG 逐张看图。**33/33 存在，且 iOS 16 可用。**
2. **`truck.box` 不能用**——它是 iOS 17.0 才有的。项目最低 iOS 16，所以换成 **`box.truck`（iOS 16.0）**。这是本轮唯一一个原方案会直接编译不出图的名称。
3. **`PICKED_UP` 与 `IN_TRANSIT` 现在靠形状区分，不再靠颜色深浅。** `shippingbox`（静止的箱子，立方体）vs `box.truck`（卡车侧面，带车轮）——两者在 16px 下轮廓完全不同，色觉障碍用户也能分。

---

## 1. 全局风格约束

| 项 | 规格 | 依据 |
|---|---|---|
| 变体 | **统一 outline**；唯一例外 `DELIVERED` 用 `.fill` | 见 §2 歧义检查 |
| 线宽 | **1.5pt** 观感（SF Symbols 用 `.regular` 字重即接近此值） | W30 五家参考一致 |
| 尺寸三档 | **16 / 20 / 24 pt** | W30 |
| 着色 | 默认 `textSecondary`；仅「选中/激活」用 `primary`（青绿） | W29 §3.1、Lead 补充第 2 条 |
| 实现 | `Image(systemName:)` + `.font()` 或 `.imageScale()`，**不用固定像素** | 体系 §7.1 |
| 无障碍 | 每个图标带 `accessibilityLabel`；纯装饰标 `accessibilityHidden(true)` | 体系 §7.3 |

### 1.1 尺寸三档的使用分工

| 档 | 用在 | 说明 |
|---|---|---|
| **16pt** | 状态胶囊内、列表副行、行内错误 | 与 `.caption1` 同高 |
| **20pt** | 列表行主图标、模块入口、服务类型徽章 | 与 `.body` / `.headline` 搭配 |
| **24pt** | 页面级操作、空态、Tab 图标（系统自带尺寸不干预） | 与 `.title3` 搭配 |

### 1.2 一条不要照抄的

**Grok 用 425 / 525 / 650 非标准字重，本项目不学。** SwiftUI 语义字号已绑定字重，改字重要写 `Font.system(size:)`，会破坏 Dynamic Type——这正是体系 §0 总则 1 禁止的。

---

## 2. 六状态图标（最关键）

### 2.1 定稿表

| 状态 | SF Symbol | 语义 | 尺寸 | 使用位置 |
|---|---|---|---|---|
| `PENDING` | `clock` | 等待中，还没人接 | 16 | 状态胶囊、订单列表行、订单详情 |
| `ACCEPTED` | `checkmark.circle` | 已被接受，尚未取件 | 16 | 同上 |
| `PICKED_UP` | `shippingbox` | 货物已取到手，静止的箱子 | 16 | 同上 |
| `IN_TRANSIT` | `box.truck` | 在路上，移动的车 | 16 | 同上 |
| `DELIVERED` | `checkmark.seal.fill` | 已送达，盖章完结 | 16 | 同上 |
| `CANCELLED` | `xmark.octagon` | 已取消，八角停止牌 | 16 | 同上 |

### 2.2 三处关键歧义检查（逐条实测，不是推理）

> 方法：把候选符号按 16pt / 20pt / 24pt 真实尺寸渲染成 PNG，再用最近邻放大 10–20 倍看清像素，最后**按 1:1 原尺寸**看人眼实际感受。

#### 检查 A：`ACCEPTED`（`checkmark.circle`）vs `DELIVERED`（`checkmark.seal.fill`）

| 项 | 结果 |
|---|---|
| 共同点 | 都是「勾」 |
| 差异 | 外框形状不同：**正圆** vs **八角星（锯齿边）**；且 `DELIVERED` 是实心、勾被挖空 |
| 16px 实测 | ✅ **能一眼分开**。圆的外框是光滑圆环，星形的外框有 8 个明显齿 |
| 结论 | **保留**。差异是形状差（圆 vs 星）+ 明度差（空心 vs 实心），不是颜色差 |
| 为什么不用 `checkmark.seal`（outline 版） | outline 版的星形齿在 16px 下会糊成一个小锯齿圆，与 `checkmark.circle` 的区分度下降。**用 `.fill` 反而更好分**——这是本轮唯一允许的 `.fill` |

#### 检查 B：`PICKED_UP`（`shippingbox`）vs `IN_TRANSIT`（`box.truck`）

| 项 | 结果 |
|---|---|
| 共同点 | 都和「货」有关 |
| 差异 | **静止的立方体** vs **带两个车轮的车** |
| 16px 实测 | ✅ **区分度最高的一对**。箱子的轮廓是六边形（等轴测立方体），卡车是横向长方形 + 两个圆形车轮 |
| 结论 | **保留**。这一对原本靠琥珀色深浅区分、色觉障碍完全分不出；改图标后彻底解决 |
| ⚠️ 必须换掉的原方案 | **`truck.box` 是 iOS 17.0，项目最低 iOS 16，不能用。** 换 `box.truck`（iOS 16.0），外形语义完全等价 |

#### 检查 C：`PENDING`（`clock`）vs `ACCEPTED`（`checkmark.circle`）vs `CANCELLED`（`xmark.octagon`）

| 项 | 结果 |
|---|---|
| 风险 | 三者都是「外框 + 内符号」结构，远看都是个圆 |
| 16px 实测 | ⚠️ **`clock` 与 `checkmark.circle` 的外框都是正圆**，靠内符号区分（指针 vs 勾）。16px 下内符号仍可辨，但**外框相同**是隐患 |
| 处理 | `CANCELLED` **改用 `xmark.octagon`（八角形）而不是 `xmark.circle`** —— 八角停止牌的外轮廓与正圆明显不同，把三者的外框拉开成「圆 / 圆 / 八角」 |
| 剩余风险 | `clock` 与 `checkmark.circle` 外框仍相同。**接受此风险**，理由：内符号（指针 vs 勾）方向差异大，且两者语义相隔最远（等待 vs 已接受），不会混淆业务含义 |
| 备选方案（若审稿认为不够） | `PENDING` 改 `hourglass`（沙漏，外轮廓完全不同）——**但沙漏在系统里是实心渲染**，会破坏 outline 统一性，所以不推荐 |

### 2.3 状态胶囊的新写法（配合图标驱动）

```
[图标 16pt] [状态文字 .caption1]
```

| 项 | 旧方案（已废弃） | 新方案 |
|---|---|---|
| 底色 | 6 种彩色底 | **无彩色底**（透明或 `surface`） |
| 文字色 | 6 种状态色 | 统一 `textPrimary` |
| 图标色 | — | 统一 `textSecondary` |
| 区分手段 | 颜色 | **图标形状 + 文字** |

> 这是「颜色驱动 → 图标驱动」在状态胶囊上的直接落地。6 个状态不再各占一个色相。

---

## 3. 五服务类型图标

| 类型 | SF Symbol | 语义 | 尺寸 | 使用位置 |
|---|---|---|---|---|
| `EXPRESS` | `bolt` | 闪电 = 最快 | 20 | 服务类型徽章、任务卡片、筛选 |
| `SAME_DAY` | `sun.max` | 太阳 = 当日达 | 20 | 同上 |
| `SCHEDULED` | `calendar` | 日历 = 指定时段 | 20 | 同上 |
| `OPEN_BID` | `tag` | 吊牌 = 价格可议 | 20 | 同上 |
| `PRIORITY` | `exclamationmark.2` | 双感叹号 = 优先 | 20 | 同上 |

### 3.1 歧义检查

| 组合 | 检查结果 |
|---|---|
| `bolt` vs 任何状态图标 | ✅ 无冲突。闪电是纯折线，没有外框 |
| `sun.max` vs `bolt` | ✅ 能分。太阳是中心圆 + 8 条放射线，闪电是 Z 形折线 |
| `calendar` vs `clock`（PENDING 状态） | ⚠️ 两者都是「圆角方框类」→ 但 `clock` 是正圆、`calendar` 是圆角矩形，**外框不同**，可接受 |
| `tag` vs `calendar` | ✅ 能分。吊牌是斜的菱形带孔，日历是正的圆角矩形 |
| `exclamationmark.2` vs `exclamationmark.triangle`（错误态） | ⚠️ **必须注意**：`exclamationmark.2` 是两根竖杠无外框，`exclamationmark.triangle` 是三角框内一根。**外观差异足够**，且两者不同屏出现（服务类型 vs 错误提示），可接受 |

### 3.2 服务类型的呈现方式

**图标 + 文字，不用彩色徽章。**

```
[图标 20pt, textSecondary] [类型文字 .subheadline, textPrimary]
```

旧方案的 5 种彩色徽章全部废弃。

---

## 4. 12 模块入口图标（M-01 ~ M-12）

> 模块定义来自 `docs/product/PRODUCT.md` §3.1。

| 模块 | 名称 | SF Symbol | 语义 | 尺寸 |
|---|---|---|---|---|
| **M-01** | 注册与登录 | `person.crop.circle.badge.plus` | 人像 + 加号 = 新账号 | 20 |
| **M-02** | 我的账号 | `person.crop.circle` | 人像 = 账号 | 20 |
| **M-03** | 地图与选点 | `map` | 折叠地图 | 20 |
| **M-04** | 发布寄件请求 | `shippingbox.and.arrow.backward` | 箱子 + 回收箭头 = 交出包裹 | 20 |
| **M-05** | 管理我的寄件 | `list.bullet.rectangle` | 清单 = 我的请求列表 | 20 |
| **M-06** | 发布承运路线 | `point.topleft.down.curvedto.point.bottomright.up` | 两点曲线 = 路线 | 20 |
| **M-07** | 浏览可接任务 | `tray.and.arrow.up` | 收件盘 + 箭头 = 可领取 | 20 |
| **M-08** | 智能匹配与建议价 | `sparkles` | 星光 = 智能推荐 | 20 |
| **M-09** | 接单与订单归属 | `hand.tap` | 点按 = 接单动作 | 20 |
| **M-10** | 状态更新与追踪 | `arrow.triangle.2.circlepath` | 循环箭头 = 状态流转 | 20 |
| **M-11** | 订单历史 | `chart.bar` | 柱状 = 历史统计 | 20 |
| **M-12** | 统一结果表达 | `exclamationmark.triangle` | 三角警示 = 错误语义 | 20 |

### 4.1 歧义检查（模块之间 + 模块 vs 状态）

| 风险组合 | 检查结果 | 处理 |
|---|---|---|
| **M-04 `shippingbox.and.arrow.backward` vs `PICKED_UP` `shippingbox`** | ⚠️ **同一屏可能同时出现**（寄件表单里选包裹类型 + 顶部状态） | 实测 20px 下：纯箱子是等轴测立方体，带箭头版左侧多一个明显回退箭头。**能分**，但**必须靠位置区分**：状态图标只在胶囊内，模块图标只在入口卡片内，两者不混排 |
| **M-10 `arrow.triangle.2.circlepath` vs 动作 `arrow.clockwise`（刷新）** | ⚠️ 两者都是圆形箭头 | `arrow.triangle.2.circlepath` 是**两个**箭头首尾相接（循环），`arrow.clockwise` 是**单**箭头（刷新）。20px 下箭头数量可辨。**且两者不同语义场景**（模块入口 vs 列表刷新），可接受 |
| **M-03 `map` vs M-06 路线图标** | ✅ 能分。地图是折叠纸状，路线是两点曲线 |
| **M-08 `sparkles` vs 任何状态** | ✅ 无冲突，星光是唯一的多点星形 |
| **M-09 `hand.tap` vs M-07 `tray.and.arrow.up`** | ✅ 能分。手形 vs 托盘，轮廓完全不同 |

### 4.2 模块入口的呈现方式

```
[图标 20pt, textSecondary] [模块名 .body, textPrimary] [chevron.right]
```

**不用彩色图标块，不用彩色背景圆。** 这是「简洁背景色 + 好看文字 + 有意思图标」的落地。

---

## 5. 常用动作图标

| 动作 | SF Symbol | 语义 | 尺寸 | 使用位置 |
|---|---|---|---|---|
| 取消 | `xmark` | 关闭/放弃（非破坏性） | 20 | 弹层关闭、放弃草稿 |
| 编辑 | `pencil` | 修改 | 20 | 表单回改、编辑入口 |
| 删除 | `trash` | 移除 | 20 | 删除草稿、删除地址 |
| 分享 | `square.and.arrow.up` | 系统分享 | 20 | 分享订单 |
| 联系 | `phone` | 打电话 | 20 | 联系对方、联系承运方 |
| 重试 | `arrow.clockwise` | 重新请求 | 20 | 错误态 Retry |
| 刷新 | `arrow.triangle.2.circlepath` | 下拉刷新 | 20 | 列表下拉刷新 |
| 搜索 | `magnifyingglass` | 查找 | 20 | 订单搜索 |
| 筛选 | `line.3.horizontal.decrease` | 递减线条 = 筛选 | 20 | 订单筛选、任务筛选 |
| 返回 | `chevron.left` | 系统返回 | 系统默认 | `NavigationStack` 自动，不手写 |

### 5.1 三条动作图标的硬规矩

1. **破坏性动作（删除、取消订单）不能只用图标。** 必须有文字标签，且用 `danger` 色 + 二次确认。图标是辅助，不是唯一信息载体。
2. **`xmark` 与 `xmark.octagon`（CANCELLED 状态）必须分开用。** `xmark` 是「关掉这个弹层」，`xmark.octagon` 是「这单已取消」。前者是动作，后者是状态。
3. **返回图标不手写。** `NavigationStack` 自带 `chevron.left` + 上一页标题，手写会破坏系统返回手势的一致性。

### 5.2 动作图标歧义检查

| 风险组合 | 检查结果 |
|---|---|
| `xmark` vs `xmark.octagon`（CANCELLED） | ⚠️ **必须严格区分场景**：`xmark` 只在弹层/工具栏出现（无外框），`xmark.octagon` 只在状态胶囊出现（有八角框）。**同屏不同时出现** |
| `arrow.clockwise`（重试）vs `arrow.triangle.2.circlepath`（刷新） | 单箭头 vs 双箭头，20px 下可辨。语义也不同：重试是「再来一次同一请求」，刷新是「重新拉取」 |
| `magnifyingglass` vs `line.3.horizontal.decrease` | ✅ 完全不同的形状，无风险 |
| `trash` vs `pencil` | ✅ 无风险 |

---

## 6. 完整核对表（开发直接抄）

| 分组 | 数量 | 全部 iOS 16 可用 | 全部 outline（除 DELIVERED） |
|---|---|---|---|
| 六状态 | 6 | ✅ | ✅ 仅 `checkmark.seal.fill` 例外（见 §2.2 检查 A） |
| 五服务类型 | 5 | ✅ | ✅ |
| 12 模块入口 | 12 | ✅ | ✅ |
| 10 动作 | 10 | ✅ | ✅（`chevron.left` 由系统提供） |
| **合计** | **33 个位置 / 32 个唯一符号** | **✅ 33/33** | **✅ 32/33 outline** |

### 6.0 一个符号被两处复用（有意为之，需知悉）

`arrow.triangle.2.circlepath` 同时出现在两个位置：

| 位置 | 语义 | 场景 |
|---|---|---|
| **M-10 模块入口** | 状态更新与追踪（业务模块） | Tab / 入口卡片 |
| **动作·刷新** | 重新拉取列表 | 列表下拉刷新 |

**为什么允许复用**：两者都是「循环/再来一轮」的语义，视觉上不需要区分；且**使用位置天然隔离**——模块图标只在入口卡片/导航内，刷新只在列表下拉或错误态 Retry 旁，不会同屏并列。

**如果审稿认为需要区分**，动作侧的「刷新」可改为 `arrow.clockwise`，但那样会和「重试」撞车（见 §5.2），所以**保持复用是更优解**。

### 6.1 核验方法与证据

```
数据源：/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist
        9649 个符号，每个带引入版本（year_to_release 映射到 iOS 版本）

核验结果：
  clock                                iOS 13.0  ✅
  checkmark.circle                     iOS 13.0  ✅
  shippingbox                          iOS 14.0  ✅
  box.truck                            iOS 16.0  ✅  ← 原方案 truck.box 是 iOS 17.0，已换
  checkmark.seal.fill                  iOS 13.0  ✅
  xmark.octagon                        iOS 13.0  ✅
  bolt / sun.max / calendar / tag      iOS 13.0  ✅
  exclamationmark.2                    iOS 14.0  ✅
  person.crop.circle.badge.plus        iOS 13.0  ✅
  person.crop.circle                   iOS 13.0  ✅
  map                                  iOS 13.0  ✅
  shippingbox.and.arrow.backward       iOS 16.0  ✅
  list.bullet.rectangle                iOS 14.0  ✅
  point.topleft.down.curvedto...up     iOS 14.0  ✅
  tray.and.arrow.up                    iOS 13.0  ✅
  sparkles                             iOS 13.0  ✅
  hand.tap                             iOS 14.0  ✅
  arrow.triangle.2.circlepath          iOS 14.0  ✅
  chart.bar                            iOS 13.0  ✅
  exclamationmark.triangle             iOS 13.0  ✅
  xmark / pencil / trash               iOS 13.0  ✅
  square.and.arrow.up / phone          iOS 13.0  ✅
  arrow.clockwise                      iOS 13.0  ✅
  magnifyingglass                      iOS 13.0  ✅
  line.3.horizontal.decrease           iOS 15.0  ✅
  chevron.left                         iOS 13.0  ✅
```

---

## 7. 深浅色验证

| 项 | 结果 |
|---|---|
| 单色 template 渲染 | ✅ 全部图标用 `isTemplate` 单色，深色下自动反白 |
| `checkmark.seal.fill` 深色 | ✅ 白色实心星 + **挖空的勾**（勾露出背景色），清晰可辨 |
| 是否需要在深色下换图标 | ❌ 不需要。同一套符号，`.foregroundStyle` 自动适配 |

> ⚠️ 一个测试陷阱（我踩过并更正）：如果用 `NSImage.SymbolConfiguration(paletteColors:)` 直接把深色前景色套到 `.fill` 符号上，会把整个星形刷成实心白块、勾完全消失——**看起来像图标坏了，其实是渲染方式用错了**。正确做法是 template 单色 + `.foregroundStyle`。这条写下来，避免开发用错方式测试后误判图标有问题。

---

## 8. 与旧方案（颜色驱动）的对照

| 项 | 旧（废弃） | 新 |
|---|---|---|
| 状态区分 | 6 种彩色胶囊底 | 6 个图标形状 + 文字 |
| 服务类型 | 5 种彩色徽章 | 5 个图标 + 文字 |
| 一屏色相数 | 5–7 个 | **≤ 2 个**（`primary` 青绿仅选中态 + 中性灰） |
| 主按钮 | 青绿底 | **文字色底**（深色浅灰 / 浅色炭黑） |
| 强调色 | 青绿 + 橙 + teal 光斑 | **单一青绿 `primary`**，只给链接/选中/勾选 |
| 图标色 | 彩色 | `textSecondary`，选中才转 `primary` |

---

## 9. 待确认

| # | 项 | 我的临时口径 |
|---|---|---|
| 1 | `clock` 与 `checkmark.circle` 外框同为圆形，是否接受 | 接受。内符号差异足够，且语义相隔最远。若审稿不通过，备选 `hourglass`（但它是实心渲染，会破坏 outline 统一性） |
| 2 | M-04 `shippingbox.and.arrow.backward` 与状态 `shippingbox` 同屏的风险 | 靠位置隔离：状态图标只在胶囊内，模块图标只在入口卡片内，不混排 |
| 3 | 线宽 1.5pt 在 SF Symbols 里对应的字重档 | 用 `.regular`（接近 1.5pt 观感）。若实际偏细，可上 `.medium`，但**全 App 必须统一一档** |
| 4 | 是否需要为 12 模块入口做自定义彩色底圆 | **不做**。用户明确要「简洁背景色」，彩色底圆会重新引入色相 |
| 5 | `checkmark.seal.fill` 是唯一 `.fill`，是否破坏统一性 | 有意为之。它解决了 ACCEPTED/DELIVERED 都是勾的问题，是**功能性例外**不是风格随意 |

---

## 变更记录

| 版本 | 日期 | 变更 |
|---|---|---|
| v1.0 | 2026-12-08 | 首版。33 个图标（6 状态 + 5 服务类型 + 12 模块入口 + 10 动作），全部名称在系统符号库核验（9649 符号 / 逐符号 iOS 版本），全部 iOS 16 可用。**修正原方案一处硬缺陷：`truck.box` 是 iOS 17.0，换 `box.truck`（iOS 16.0）**；`CANCELLED` 由 `xmark.circle` 改 `xmark.octagon` 拉开外轮廓；`DELIVERED` 保留 `.fill` 以强化与 `ACCEPTED` 的区分。附三组歧义实测（16/20/24pt 真实渲染 + 最近邻放大）、深浅色验证、与旧颜色方案的对照。 |
