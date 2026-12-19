# 设计文档／设计资产清理记录 CLEANUP

| 项 | 值 |
|---|---|
| 审计基准 | `origin/onway-ios` = **`bb4cbec`**（主干） |
| 日期 | **2026-12-19** |
| 范围 | `docs/design/**`、`docs/screenshots/**`、`mobile_app/DesignPreview/**`、`docs/README.md` 索引 |
| 不动 | `docs/evidence/**`、`docs/reviews/**`、`docs/qa/**`、`docs/backend/**`、`docs/mobile/**`、`docs/api/**`、源码、测试 |

## 用户原话与判据

> 「整理设计文档和文件，已经废弃了，和当前不一样的都删掉，避免老师重复使用之前过去的」

**判据 = 当前主干 `bb4cbec` 的真实 App**：

- 中文界面；浅底 `AppColor.background` = `#F2F2F7` / 深 `#000000`，`surface` = `#FFFFFF` / `#1C1C1E`，`primary` = `#0F766E` / `#5EEAD4`
- 白卡 + 发丝描边（CardContainer 默认 0.5pt `glassHairline`；`showsOutline` 时叠 1pt `outline`）；`AppRadius`：`sm 8 / md 10 / lg 14 / input 14 / button 14 / card 24 / sheet 36 / capsule 9999`；胶囊主按钮（源码默认高 50）、蓝色选中三 Tab（首页 / 订单 / 我的）
- 原生 SwiftUI 组件（`OnwayUIKit/Primitives/` 29 个）
- Sender 三步：寄件主页 → Step 1 of 3 包裹 → Step 2 of 3 时间 → Step 3 of 3 核对 → 提交 → 首页浮卡 / 匹配
- Carrier 三步：承运主页 → Step 1 of 3 运力 → Step 2 of 3 时间 → Step 3 of 3 核对 → 发布路线 → 回首页 + 悬浮卡「正在匹配订单」

**两条特别保留指示（来自 Lead，2026-12-19）**

1. `docs/design/glass-shots-v2/**`（50 张）**整个目录保留**——用户明确说「旧版本设计图，但里面的设计风格很好，要以它为参考风格重出一套设计」。
2. `docs/design/glass-shots/**`（16 张）**先保守保留**。

> ⚠️ 保留 ≠ 当前 App 界面。`glass-shots-v2/`、`glass-shots/` 都是**旧版英文界面**的历史风格参考；任何页面/交互以主干源码与当前真机截图为唯一依据。

---

## 1. 删除清单（`git rm`，共 103 个文件，历史可恢复）

> 注：`docs/design/COMPONENTS.md` 原计划删除，因 CI「文档完整性」把 `docs/design/COMPONENTS.md` 列为必需文档（`.github/workflows/ci.yml`），T850 已恢复并**改写为现行组件规格 v2.0**；**T853/T856 按 T852 复审逐条对 `bb4cbec` 源码更正，现行版为 v2.1**（见 §2）；旧版 v1.0 内容不再保留在现行树。

### 1.1 `docs/design/` 顶层旧设计文档（13 个删除）

| 路径 | 为什么删 |
|---|---|
| `docs/design/APPLE-UI-COMPONENTS.html` | 自称「Design System v3 · Apple Commercial Spec」，但仍是 390×844 画板、card 20 / input 12 / button 50、示例写着「Step 1 of 4 / Parcel details」——与当前 `AppRadius`（card 24 / input 14 / button 14、393×852）和当前三步流程都不一致 |
| `docs/design/DESIGN-BRIEF.md` | 2026-12-08 初始基线（v0.1）：写「本期只做移动端（Flutter）」「390×844」；当前已锁定 iOS 原生 SwiftUI |
| `docs/design/DESIGN-SYSTEM.md` | v1.0（2026-12-08）13 token 体系，开头自己标「§1 与 §6.1 已被推翻」；画板 390×844、13 个色值 token；当前 token 以 `OnwayUIKit/Tokens/` 为准 |
| `docs/design/IA-FLOW.md` | v0.3（2026-12-10）28 条旧页面编号（A/B/C/O 组）与旧导航；与当前三 Tab + 首页「寄件/承运」分段 + 三步流程不一致 |
| `docs/design/INTERACTION-AUDIT.md` | 2026-12-13 针对旧 23 屏结构（B9/B10/B11/C8…、`path.removeAll()` 时代）的审查；页面编号与多处结论已不适用于当前 App |
| `docs/design/SCREENS.md` | v1.1（2026-12-10）26 页逐页规格：390×844、13 token 标注、旧 B/C 页面；当前页面结构（Sender 三步 / Carrier 三步 / 浮卡）已完全不同 |
| `docs/design/STATE-MATRIX.md` | v0.1（2026-12-08）旧 28 条编号七态矩阵，随旧 IA 一并过时 |
| `docs/design/UI-PREVIEW.md` | 旧版英文 UI 预览交付说明（称 glass-shots-v2 为「完整 UI 预览」，25 页旧英文界面）；会误导评审以为是当前 App 界面 |
| `docs/design/UI-PREVIEW.html` | 同上：内嵌旧英文界面截图的自包含预览页（约 5 MB） |
| `docs/design/UI-PREVIEW.pdf` | 同上：旧预览 PDF（29 页 A4） |
| `docs/design/UIKIT-MAPPING.md` | 2026-12-08 的 `DK*` 预览组件 ↔ `OnwayUIKit` 映射表；预览工程 `DesignPreview` 已过时并移除（见 1.3） |
| `docs/design/VISUAL-LANGUAGE-v2.md` | 2026-12-13 的 v2 视觉语言（card 20、图标托 10、玻璃层降级方案）；当前 `AppRadius.card = 24`、`sheet = 36`，且组件表面已实心化，规格已被后续 T769/T795 取代 |
| `docs/design/VISUAL-REVIEW.md` | 2026-12-13 对 v2 玻璃拟态/色彩走查的评审记录；所评审的 v2 规范已过时 |

### 1.2 `docs/design/preview/` 旧首版预览图（10 个）

`01-primitives.png`、`02-status-chips.png`、`03-service-badges.png`、`04-candidate-cards.png`、`05-order-cards.png`、`06-vehicle-spec.png`、`07-address-rows.png`、`08-empty-states.png`、`09-typography.png`、`10-colors.png`

- 全部是 2026-12-08 首版预览（旧 `DK*` 组件、旧 13 色 token、390×844）；与当前 App 界面不一致。

### 1.3 `mobile_app/DesignPreview/**` 旧 SwiftUI 设计预览工程（35 个文件）

`README.md`、`capture.sh`、`DesignPreview.xcodeproj/project.pbxproj`、`DesignPreview/DesignPreviewApp.swift`、`DesignPreview/DesignKit/{DKChrome,DKData,DKIcon,DKTheme}.swift`、`DesignPreview/Screens/{A1Welcome,A2Register,A3Login,B10Cancel,B11Timeline,B1Parcel,B2Places,B3Time,B4Review,B5Matches,B6CandidateDetail,B9OrderDetail,C1Route,C2Capacity,C3Restrictions,C4AvailableJobs,C5TaskDetail,C8Progress,C9Complete,CarryHome,D1Profile,D2TrackOrder,O1OrderList,SendHome,StateGallery}Screen.swift`、`scripts/{check-symbols.sh,extract-symbols.py}`

- 是 2026-12-08 的 **iOS 26 Liquid Glass 设计预览工程**（旧英文 25 屏、`DK*` 画图组件），`capture.sh` 输出的是 `docs/design/glass-shots-v2/` 那套旧版英文稿。
- **不在当前 App 的构建目标内**：`mobile_app/scripts/gate.sh` 明确写明只查 `OnwayApp/`，DesignPreview 是「设计基准工程，不在范围内」；`OnwayApp/OnwayApp.swift` 等处仅注释提及，无编译依赖。
- 作为旧设计稿源码（老设计稿、旧组件命名、旧流程），按要求删除；`glass-shots-v2/` 的 PNG 仍保留作风格参考。若日后要复现旧图，可从 git 历史恢复。

### 1.4 `docs/screenshots/**` 旧版 App 截图（45 个）

| 路径 | 数量 | 为什么删 |
|---|---|---|
| `docs/screenshots/app-first-launch.png` | 1 | 旧 `DesignPreview` 的英文 Liquid Glass 注册页（状态栏还显示 ◀ DesignPreview），与当前中文 App 不一致 |
| `docs/screenshots/f01-revision/*.png` | 5 | 2026-12-09 认证页修订的旧版前后对比截图（旧英文玻璃风格） |
| `docs/screenshots/interaction/*.png` | 39 | 2026-12-09 前后 QA 交互截图（登录/注册/错误态旧版本；含 ios27-* 旧版） |

- 全部是旧英文版 App（`DesignPreview`/早期认证页）的截图，不是当前 `bb4cbec` 中文三步流程的界面。保留会让评审误以为是现行 UI。

---

## 2. 保留清单

| 路径 | 数量 | 为什么留 |
|---|---|---|
| `docs/design/glass-shots-v2/**` | 50 | **Lead 明确指示保留**：用户欣赏其设计风格（通透玻璃、柔和光斑、大圆角、大标题），将作为新设计稿（T846）的**风格参考**。⚠️ 这是**旧版英文界面**，不是当前 App 的 UI 依据 |
| `docs/design/glass-shots/**` | 16 | **Lead 指示先保守保留**（旧 Liquid Glass 初版预览）。同样不作为当前 UI 依据，待后续决定 |
| `docs/design/icons/**` | 16 | 当前图标源：15 个 SVG（`cargo-*` 9 个 + `vehicle-*` 6 个）与 `icon-sheet-vehicle-cargo.png`。当前源码 `OnwayUIKit/Tokens/AppIcon.swift` 仍在引用同名资源（`cargo-documents/parcel/box/fragile/other/food/furniture/electronics/clothing`、`vehicle-car/motorcycle/van/bicycle/walking/car-cargo`），且 `Media.xcassets` 内是对应拷贝——仍是现行图标资产 |
| `docs/design/ICON-CATALOG.md` | 1 | **存疑暂留**：2026-12-08 的 33 个 SF Symbols 图标「名称/语义/尺寸/位置」目录；符号名本身可能仍在用，但文内引用的旧页面/旧五色体系已过时。拿不准不删，列疑点（见 §3） |
| `docs/design/COMPONENTS.md` | 1 | **恢复并改写（T850）**：旧 v1.0（2026-12-08）已过时；因 `.github/workflows/ci.yml:127` 必需文档清单要求其必须存在，PR #297 CI「文档完整性」红。已按 `bb4cbec` 的 `OnwayUIKit/Tokens/` + `Primitives/`（29 原语）+ `Components/` + `Carry` 现行页面级组件重写为**现行组件规格 v2.1（2026-12-19；T850 初版 v2.0，T853/T856 按复审对源码更正）**：颜色/圆角/间距/字阶真值、每个组件用途/尺寸/圆角/token/关键态；顶部写明「以主干 bb4cbec 为准；旧版规格已随 T844 清理」并指向本文件。**CI 必需文档，不得删除** |
| `docs/design/CLEANUP.md` | 1 | 本记录（新增） |

**保留文件数**：`docs/design` 现有 84 个既有文件（glass-shots-v2 50 + glass-shots 16 + icons 16 + ICON-CATALOG.md 1 + COMPONENTS.md 1）+ 本文件 = 85。

---

## 3. 疑点 / 需要 Lead 或后续卡裁决

1. **`docs/design/ICON-CATALOG.md` 是否删除或重写**：符号名可能仍有效，但文档基于旧的五色、旧页面编号。本卡保守未删；建议后续按 `AppIcon.swift` 的当前图标清单重写，或直接删除只留源码。
2. **`docs/qa/T49-INTERACTION-REPORT.md` 引用已删的 `docs/screenshots/interaction/`（40 张）**：该报告在禁区 `docs/qa/**`，本卡未改。删截图后该 QA 报告里的相对链接会失效；这些截图是历史 QA 证据，不是现行设计文档。若 Lead 认为 QA 证据仍需可点开，可从 git 历史恢复 `docs/screenshots/interaction/` 并只把它当历史。
3. **代码注释仍提到 `DesignPreview`**：`OnwayApp/OnwayApp.swift`（约 L35、L370）、`OnwayUIKit/Primitives/AppButton.swift`（L35）、`AppFormRow.swift`、`AppChoiceGrid.swift`、`AppColor.swift`、`OnwayUI/…` 多处注释以 DesignPreview 为设计基准；`mobile_app/scripts/gate.sh` 多处注释说明它不在门禁范围。均非编译依赖，本卡不改源码/测试；建议后续清理注释。
4. **`docs/mobile/README.md` L345 仍把 `docs/design/glass-shots-v2/*.png` 列为「设计图的渲染效果」**：该目录按 Lead 指示保留作风格参考，但它是旧英文稿而非当前 App 界面；docs/mobile 不在本卡允许修改范围，未改。
5. **`docs/design/APPLE-UI-COMPONENTS.html` 的部分 token 数值与当前 `AppColor` 重合**（`#F2F2F7`/`#FFFFFF`/`#0F766E` 等），但圆角（card 20 / input 12 / button 50）与示例流程（Step 1 of 4）均与当前不符，因此判为旧稿删除。若 Lead 认为它仍是当前规格，可从 git 历史恢复后再校正。
6. **`docs/design/glass-shots/`（16 张）** 按指示保留，但内容为 2026-12-08 首版 Liquid Glass 英文预览，与当前 App 不一致；是否后续也删除待用户/Lead 定。

---

## 4. 索引更新

- `docs/README.md`：目录树移除已删除的 `screenshots/`；「相关文档」新增指向本记录与风格参考的说明，并新增 `design/COMPONENTS.md`（现行组件规格 v2.1；T850 恢复改写，T853/T856 更正）；其余 `backend/_TEMPLATE.md`、`mobile/_TEMPLATE.md`、`api/BACKEND-SPEC.md`、`mobile/ARCHITECTURE.md`、`product/PRODUCT.md`、`DEVELOPMENT-WORKFLOW.md` 链接均仍有效。
- `docs/design/README.md` 不存在（无需更新）。

## 5. 统计

| 目录 | 清理前 | 删除 | 保留 |
|---|---|---|---|
| `docs/design`（顶层 + 4 子目录） | 107 | 23（顶层 13 + preview 10） | 84（含 T850 重写的 COMPONENTS.md）+ CLEANUP.md |
| `docs/screenshots` | 45 | 45 | 0 |
| `mobile_app/DesignPreview` | 35 | 35 | 0 |
| **合计** | **187** | **103** | **84（+1 新文档 = 85）** |
