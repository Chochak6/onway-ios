# Onway 车型 + 货物统一风格图标 ICON-SET-VEHICLE-CARGO

| 项 | 值 |
|---|---|
| 版本 | v1.0 |
| 作者 | 视觉设计师 |
| 日期 | 2026-12-14 |
| 任务 | T490（用户要求：专门设计、车型与货物统一风格） |
| 上游依据 | `ICON-CATALOG.md`（SF Symbols 目录、1.5pt 观感、三档尺寸）、`AppIcon.swift`（现有目录）、`TransportMode`（车型枚举）、`ParcelKind`（货物枚举） |
| 资产 | `docs/design/icons/`（15 个 SVG 源文件）+ `icon-sheet-vehicle-cargo.png` 并排预览 |
| 平台 | SVG 源文件供设计与实现转码；颜色走 `currentColor`，不内嵌色值 |

---

## 0. 结论先行

这套图标不是另起炉灶：它沿用仓内既有语言——**24 网格、统一描边、圆头圆角、单色、轮廓表意**——只补仓里没有的五个车型和五个货物类别。画法故意和 SF Symbols 同族：侧面剪影、低细节、轮毂用一个实心点收尾。混排时先看轮廓和线宽，不看来源。

同时纠正一个旧说法：`documents` 不是“不存在的符号导致 Documents 格空白”。仓内 `AppIcon.Cargo.documents = "doc.text"` 早已登记且真实存在；缺的不是名字，而是**两类共用的统一风格源文件**。本套 SVG 就是补这一层，不改现有 SF Symbols 映射（那是代码卡的范围）。

---

## 1. 为什么这么定

### 1.1 和 SF Symbols 同族，但不复制

SF Symbols 的强项是系统一致性，弱项是车型/货物没有成套语义：`car.side`、`box.truck` 能用，但自行车、步行、文件、易碎没有成组的表达。新图标全部用**侧面轮廓 + 一个识别配件**：

- 车型：车身轮廓不变，靠轮数、车厢高度、配送箱区分（van 的高货厢、motorcycle 的后箱、walking 的怀抱包裹）；
- 货物：外轮廓不变，靠一个内部记号区分（文件折角、箱体胶带、酒杯裂纹、衣服领口）。

这样新图标不需要解释“为什么长这样”，和系统符号并排时先认出类别，再认出是 Onway 的画法。

### 1.2 线宽取 1.8（不是照抄 1.5）

`ICON-CATALOG` 记的 1.5pt 是 SF Symbols 在语义字号下的观感。对独立 SVG（没有字体字重兜底），1.5 在 20pt 会发虚、16pt 下内部记号会断。统一取 **1.8** 是为了小尺寸：24pt 时不显粗，20pt 时内部记号仍连通。这是唯一一处主动偏离，理由是“源文件直出显示”，不是字重漂移。

### 1.3 只用一个实心元素：轮毂点

全套只有轮毂中心点是实心（`fill="currentColor" stroke="none"` 的小圆）。原因只有一条：车轮如果画成空圆轮廓，20pt 下轮毂会糊成一团黑；一个点反而把“轮”的语义钉住。货物图标不使用任何填充，避免“这个实心那个描边”的漂移。

---

## 2. 统一规则

| 项 | 规则 | 为什么 |
|---|---|---|
| 网格 | `viewBox="0 0 24 24"`，活区 `2.5 – 21.5` | 与 SF Symbols 的 24 基准同尺，并排不显大一圈 |
| 线宽 | `1.8`，全部图标一致 | 20pt 不断线；见 §1.2 |
| 端点/转角 | `linecap="round"`、`linejoin="round"` | 与 SF Symbols 的圆润观感一致；尖角只出现在刻意折线（自行车架、文件折角） |
| 圆角 | 容器角半径 1.0–2.2；轮廓转角靠圆端点自然收口 | 不逐个发明圆角值 |
| 颜色 | `stroke="currentColor"`；轮毂点 `fill="currentColor"`；无渐变、无第二色 | 浅色用 `textPrimary/textSecondary`，深色自动跟随；与 §1.3 同理 |
| 视觉重心 | 车型基线 `y=16.5–17.8`，货物中线 `y≈12` | 同排并列时不上下跳；车型“贴地”、货物“居中”符合阅读习惯 |
| 车轮语言 | 空圆轮廓 + 中心实心点；轮径 4（r=2），自行车轮径 4.6–6.2 | 轮毂点是全套唯一实心记号（§1.3） |
| 内部记号 | 每图至多一处（胶带/折角/裂纹/领口/车窗断口） | 第二处记号在 20pt 必糊 |
| 方向 | 全部朝右或正向，不镜像 | 同组并列时方向一致；镜像只留给页面级返回箭头 |

### 2.1 尺寸与清晰度（每个图标都要过）

验收尺寸是 **24pt 与 20pt**（仓内列表行主图标档）。另附 16pt 观察档，仅供状态胶囊参考，不作为本套交付目标。

| 尺寸 | 要求 | 判定方法 |
|---|---|---|
| 24pt | 轮廓 + 一处内部记号可辨 | 预览图大格逐个看 |
| 20pt | 轮廓可辨；内部记号允许弱化但不断裂 | 预览图右栏 20pt 行逐个看 |
| 16pt | 只保证轮廓不糊成团（观察档） | 预览图右栏 16pt 行；糊的图标不进胶囊 |

按此判定：**15 个图标全部在 24/20 通过**；16pt 下 `vehicle-walking`、`cargo-fragile` 的内部记号（怀抱包裹折线、杯身裂纹）会弱化，所以只推荐 20pt 及以上使用，16pt 胶囊继续用 SF Symbols。

---

## 3. 图标清单

### 3.1 车型（对应 `TransportMode` 五类）

| 文件 | 语义 | 识别特征（唯一记号） | 24pt | 20pt | 备注 |
|---|---|---|---|---|---|
| `vehicle-car.svg` | car | 车窗断口 + 双轮毂 | ✅ | ✅ | 与 `car.side` 区分靠断口短线 |
| `vehicle-motorcycle.svg` | motorcycle | 后置配送箱（左上） | ✅ | ✅ | 全套唯一“车 + 货”组合车型 |
| `vehicle-van.svg` | van | 高货厢 + 矮车头 | ✅ | ✅ | 对应 C2 的 van/medium/large 家族 |
| `vehicle-bicycle.svg` | bicycle | 双等轮 + 三角架 | ✅ | ✅ | 无轮毂实心点，靠轮廓区分 |
| `vehicle-walking.svg` | walking | 怀抱包裹（左） | ✅ | ✅ | 16pt 弱化，仅 20pt+ |
| `vehicle-car-cargo.svg` | car + cargo（扩展） | 车顶货箱 | ✅ | ✅ | 不是枚举值；给 C2 “带货小车”场景预留 |

> `TransportMode` 只有五类（`car / motorcycle / van / bicycle / walking`）。C2 的十个车型芯片（`small`、`fourWheel`、`miniVan`、`iveco` 等）是体量分档，不另画图标，继续用文字芯片——体量差异画不成图标，硬画只会和 van 撞车。

### 3.2 货物（对应 `ParcelKind` 五项 + 四个扩展）

| 文件 | 语义 | 识别特征（唯一记号） | 24pt | 20pt | 备注 |
|---|---|---|---|---|---|
| `cargo-documents.svg` | documents | 折角 + 双横线 | ✅ | ✅ | 补上“Documents 格有图标、无风格”的缺口 |
| `cargo-parcel.svg` | parcel | 等轴箱 + 中心胶带 | ✅ | ✅ | 默认包裹，与 `cube.box` 同族不同画 |
| `cargo-box.svg` | box | 正面箱体 + 上沿 | ✅ | ✅ | 与 parcel 靠视角区分（正面 vs 等轴） |
| `cargo-fragile.svg` | fragile | 高脚杯 + 裂纹折线 | ✅ | ✅ | 不用警告三角，避免“一看像报错” |
| `cargo-other.svg` | other | 开放板条箱 | ✅ | ✅ | 对应「其他 + 自填品名」 |
| `cargo-food.svg` | food（扩展） | 提袋 + 筷子 | ✅ | ✅ | 枚举外预留，不进 ParcelKind |
| `cargo-furniture.svg` | furniture（扩展） | 扶手椅正面 | ✅ | ✅ | 枚举外预留 |
| `cargo-electronics.svg` | electronics（扩展） | 设备框 + 听筒/键线 | ✅ | ✅ | 枚举外预留 |
| `cargo-clothing.svg` | clothing（扩展） | 双层叠衣 + 领口弧 | ✅ | ✅ | 枚举外预留 |

> 扩展四项（food/furniture/electronics/clothing）是按用户点名的方向预留的**风格样板**，不是让代码立刻新增枚举。`ParcelKind` 仍是五项；新枚举要等产品口径，不在本卡。

---

## 4. 和现有 SF Symbols 的关系

| 场景 | 用哪套 | 理由 |
|---|---|---|
| B1 四格、状态胶囊、服务类型 | 现有 SF Symbols（`AppIcon`） | 已全量核验、可直接渲染，本套不替换 |
| 车型/货物需要同族并排（筛选、图例、空态） | 本套 SVG | 两类共用同一引擎（网格/线宽/基线），并排不跳 |
| 16pt 胶囊 | SF Symbols | walking/fragile 内部记号在 16pt 弱化（§2.1） |

落地时转码路径只有一条：SVG 按 `currentColor` 导入为模板图（`UIImage(systemName:)` 的同级用法），由调用方给 `foregroundStyle`（默认 `textSecondary`，选中 `primary`）。**禁止**在视图里给图标单独调色值或第二种线宽。

---

## 5. 文件索引

```
docs/design/icons/
  vehicle-car.svg          vehicle-motorcycle.svg   vehicle-van.svg
  vehicle-bicycle.svg      vehicle-walking.svg      vehicle-car-cargo.svg
  cargo-documents.svg      cargo-parcel.svg         cargo-box.svg
  cargo-fragile.svg        cargo-other.svg
  cargo-food.svg           cargo-furniture.svg      cargo-electronics.svg
  cargo-clothing.svg
  icon-sheet-vehicle-cargo.png   ← 并排预览（由上方 SVG 直接渲染）
```

全部 SVG 已通过 XML 解析校验，且都带 `stroke-width="1.8"` 与 `currentColor`（轮毂点为唯一例外，见 §1.3）。
