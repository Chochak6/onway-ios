# T857 · 玻璃重设计 ① 基座（OnwayUIKit：AppGlass* token / Canvas / Surface+Card / AppGlyph 图标抽象）

- 分支 `feat/T857`（起点 `origin/onway-ios` @ `bb4cbec`）；**纯 additive**：无任何旧文件被修改（`git status` 0 个 modified tracked 文件），旧 `AppColor/AppRadius/AppFont/AppIcon` 值原样、旧组件默认外观不变、OnwayUI 页面 0 改动、无需重录任何旧快照。
- 设计依据：`docs/design/new design/redesign-2026-12-19/README.md` §2（token）/§3（旧→新映射）、`src/html/*.html` 的 `.t-light/.t-dark` CSS 真值。
- 验证结果：`swift build` exit 0；`swift test` **920 passed / 0 failed**（基线 901 + 新增 19 个 test case；新 14 张快照非更新模式比对通过）；`bash mobile_app/scripts/gate.sh` **exit 0 全部门禁通过**（含 G-16 新 public View 基线覆盖、G-13/G-14 不变）。
- 纯 UIKit 基座卡的证据 = 新组件浅/深快照：下方 14 张 PNG 是 `Tests/OnwayUIKitTests/__Snapshots__/` 中权威基线的副本（同名 `.env.json` sidecar 与 PNG 在权威目录成对存在）。

## 1. 新增文件与 API

### 1.1 `Sources/OnwayUIKit/Tokens/AppGlass.swift`

**`AppGlassColor`**（动态浅/深，`UIColor`/`NSColor` dynamic provider；macOS `ImageRenderer` 同样真实切换深浅）：

| token | 浅 | 深 | 旧值映射 |
|---|---|---|---|
| `canvas` | `#EEF4F4` | `#07110F` | `AppColor.background/canvas` |
| `ink` | `#0F172A` | `#F0F7F5` | `textPrimary` |
| `ink2` | `rgba(15,23,42,.56)` | `rgba(230,245,240,.64)` | `textSecondary` |
| `ink3` | `rgba(15,23,42,.35)` | `rgba(230,245,240,.38)` | `textDisabled` |
| `teal` / `teal2` | `#0F766E` / `#14B8A6` | `#5EEAD4` / `#2DD4BF` | `primary` / 亮青 |
| `soft` / `soft2` | `rgba(15,118,110,.12)` / `rgba(94,234,212,.20)` | `rgba(94,234,212,.16)` / `rgba(45,212,191,.14)` | `primaryContainer` / 选中柔底 |
| `btnBg` / `btnInk` | `#0F172A` / `#FFFFFF` | `#EAF7F2` / `#0B1F1C` | `primaryActionFill/Label` |
| `disabled` / `disabledInk` | `rgba(15,23,42,.09)` / `.32` | `rgba(255,255,255,.08)` / `.32` | 禁用底/字 |
| `danger` / `ok` / `prog` / `blue` | `#B91C1C` / `#15803D` / `#B45309` / `#1D4ED8` | `#F87171` / `#4ADE80` / `#FBBF24` / `#60A5FA` | `danger/success/progress/info` |
| `glassBorder` / `innerHighlight` | `rgba(255,255,255,.80)` / `.92` | `rgba(255,255,255,.12)` / `.10` | 玻璃描边/内高光 |
| `strip` | `rgba(15,23,42,.06)` | `rgba(255,255,255,.07)` | 分隔/条带 |
| `field`（补充） | `rgba(255,255,255,.66)` | `rgba(255,255,255,.07)` | 设计 CSS `--field` 输入槽底 |

**`AppGlassLevel`**（`enum ... CaseIterable: glass / glassStrong / floating / soft / solid`）每档给：

| level | 填充（浅→深） | 描边 | 内高光 | 阴影（light / dark） | 建议圆角 |
|---|---|---|---|---|---|
| `.glass`（L1） | 155° `white .74→.44` / `rgba(38,64,58,.62)→rgba(16,32,30,.54)` | 1pt `glassBorder` | `innerHighlight` 顶边渐隐 | teal `.10` r17 y14 / 黑 `.22` r17 y14 | 28 |
| `.glassStrong`（L2） | `white .90→.64` / `rgba(46,76,69,.78)→rgba(20,38,35,.68)` | 同上 | 同上 | 同上 | 28 |
| `.floating`（L3） | `white .82→.56` / `rgba(43,72,66,.78)→rgba(18,34,32,.64)` | 同上 | 同上 | 黑蓝 `.14` r20 y18 / 黑 `.34` r20 y18 | 36 |
| `.soft`（L4） | `white .44` / `white .06`（实色半透） | 同上 | `innerHighlight .55` | 无 | 16（chip/搜索条可传 `AppRadius.capsule`） |
| `.solid`（L5） | `strip`（中性半透槽） | 不描边 | 无 | 无 | 12 |

- 填充用 `AnyShapeStyle`（玻璃档 `LinearGradient` 从右上去左下，近似 CSS `155deg`；soft/solid 为动态半透明色）。
- 阴影折半近似 CSS blur（与旧 `AppShadow` 同一约定：SwiftUI radius ≈ CSS blur/2）。深色只用低透黑，不加浅色重影；soft/solid 无阴影。
- 公开属性：`fill` / `outlineColor` / `innerHighlightColor` / `shadowColor` / `shadowRadius` / `shadowOffsetY` / `suggestedRadius`。

**`AppGlassRadius`**：`card 28` / `sheet 36` / `field 16` / `iconButton 14` / `iconTile 12`（胶囊继续用 `AppRadius.capsule` 9999）。

**`AppGlassType`**（`Font` + 行高/字重/字距；Token 层唯一固定字号处）：

| case | size | lineHeight | weight | tracking |
|---|---|---|---|---|
| `.t40` | 40 | 46 | `.bold` (700) | −0.8 |
| `.t34` | 34 | 41 | `.bold` | −0.4 |
| `.t22` | 22 | 28 | `.bold` | −0.2 |
| `.t17` | 17 | 22 | `.semibold` (600) | 0 |
| `.t15` | 15 | 21 | `.regular` | 0 |
| `.t13` | 13 | 18 | `.regular` | 0 |
| `.t11` | 11 | 14 | `.regular` | 0 |

属性：`size` / `lineHeight` / `weight` / `tracking` / `font`（`Font.system(size:weight:)`）/ `lineSpacing`（SwiftUI 无精确 line-height：按默认行高≈1.2×字号折算 `max(0, lineHeight − 1.2×size)`，只影响多行）；便捷 modifier `.appGlassType(.t17)` 一次套 font+tracking+lineSpacing。G-13 只扫 `Sources/OnwayUI`，新页面请写 `.appGlassType(.t17)` 或 `AppGlassType.t17.font`，不要裸写 `Font.system(size:)`。
旧→新映射完整列在 `AppGlass.swift` 文件头（按 README §3：`display→t40/t34`、`titleLarge→t22`、`headline/title→t17`、`body/subheadline→t15`、`caption→t13`、`caption2→t11`）。

### 1.2 `Sources/OnwayUIKit/Primitives/AppGlassCanvas.swift`

`public struct AppGlassCanvas: View`（`init()`），纯 SwiftUI `RadialGradient`，无图片/无第三方模糊：
- 浅：`#EEF4F4` + 4 层：右上 `rgba(94,234,212,.38)` 340×310 at 90% 2%；左上 `rgba(167,243,208,.42)` 310×360 at 2% 26%；右下 `rgba(125,211,252,.30)` 390×430 at 78% 90%；左下 `rgba(20,184,166,.16)` 260×280 at 8% 78%。
- 深：`#07110F` + 3 层：右上 `rgba(20,184,166,.24)` 340×320 at 88% 4%；左上 `rgba(45,212,191,.16)` 320×360 at 4% 30%；右下 `rgba(56,189,248,.14)` 400×440 at 80% 92%。
- 实现：正圆 `RadialGradient` 到 `rx × 0.70` 处透明（对应 CSS `transparent 70%`），纵向 `scaleEffect(ry/rx)` 拉成椭圆并 `.position` 到相对中心；参数逐条取 CSS `.t-light/.t-dark`。自动 `ignoresSafeArea()` 铺整屏、`accessibilityHidden(true)`。页面用法：`.background(AppGlassCanvas())`。

### 1.3 `Sources/OnwayUIKit/Primitives/AppGlassSurface.swift`

- `View.glassSurface(_ level: AppGlassLevel = .glass, radius: CGFloat = AppGlassRadius.card, showsOutline: Bool = true) -> some View`：填充（level.fill）+ 顶边内高光（`innerHighlightColor` → 透明 1pt 描边）+ `.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))` + 可选 1pt `glassBorder` 描边 + 轻阴影。
- **为什么不用 Material**：`.ultraThinMaterial`/`.regularMaterial` 在不同系统/渲染器下色调不可精确对应 README 的 rgba 渐变，且 `ImageRenderer` 离屏快照对 Material 稳定性差；选半透明动态渐变 + 描边 + 内高光 + 轻阴影，token 可逐项核对、快照稳定、原生 SwiftUI。将来若要真机背景模糊，只需在 `glassSurface` 的 background 里叠一层原生 Material，页面调用点不变。
- `public struct AppGlassCard<Content: View>: View`：默认 `level: .glass`、`radius: 28`、`padding: AppSpacing.cardPadding(16)`、内容左对齐撑满可用宽度；支持 `AppGlassCard { … }`、`AppGlassCard(.glassStrong) { … }`、`AppGlassCard(level: .soft, radius: AppGlassRadius.field, padding: 12) { … }`。

**给后续卡片（T858+）的调用示例**

```swift
// 页面底
.background(AppGlassCanvas())

// 玻璃卡
AppGlassCard { /* 默认 L1 / 圆角 28 / 内边距 16 */ }
AppGlassCard(.glassStrong) { /* L2 强调卡 */ }

// 任意内容套表面（chip / 胶囊 / 图标钮 / 输入槽…）
Text("拼单").padding(.horizontal, 16).frame(height: 38)
    .glassSurface(.soft, radius: AppRadius.capsule)
Image(systemName: "chevron.right").frame(width: 44, height: 44)
    .glassSurface(.glassStrong, radius: AppGlassRadius.iconButton)

// 文字与颜色
Text("寄件").appGlassType(.t40).foregroundStyle(AppGlassColor.ink)
Text("说明").appGlassType(.t15).foregroundStyle(AppGlassColor.ink2)
Text("下一步").appGlassType(.t17).foregroundStyle(AppGlassColor.btnInk)
// 背景 .background(AppGlassColor.btnBg)，禁用 .background(AppGlassColor.disabled)

// 图标（换图前统一入口）
AppGlyphView(.truck, size: 22).foregroundStyle(AppGlassColor.teal)
```

### 1.4 `Sources/OnwayUIKit/Tokens/AppGlyph.swift`

- `public enum AppGlyph: String, CaseIterable, Sendable, Hashable`：**79 个语义 key**，覆盖导航/动作（back/forward/close/more/filter/search/plus/minus/edit/share/chevrons…）、Tab（home/send/carry/orders/me/map/swap）、状态反馈（clock/calendar/check/checkCircle/warning/info/star/bell/settings/offline/retry…）、人/账号（phone/lock/password/user/userChecked/displayName/email…）、运力货物路线（truck/van/suv/lorry/car/walk/bike/motorcycle/box/parcel/documents/fragile/pickup/dropoff/pin/route/weight/size/capacity/distance/match/timeline/fuel/temp/money/wallet/card/qrcode…）。
- `symbolName`：全部映射现有有效 SF Symbols（同义复用 `AppIcon` 同符号，如 `pickup=mappin.and.ellipse`、`dropoff=flag.checkered`、`truck=box.truck`、`swap=arrow.up.arrow.down`、`car=car.side`、`suv=suv.side`、`van=box.truck`、`lorry=truck.pickup.side`、`walk=figure.walk`、`bike=bicycle`、`motorcycle=motorcycle`…）；**当前界面仍用这些 SF Symbols**，`AppIcon` 未改。
- `assetNames`：`["glyph-\(rawValue)", rawValue]`（先 `glyph-<key>`，再裸 `<key>`）。
- `public struct AppGlyphView: View` `init(_ glyph: AppGlyph, size: CGFloat = 20, weight: Font.Weight = .medium)`：**先查 Media.xcassets imageset**（`AppGlyphAssetLookup.image(for:)` 按 assetNames 顺序；iOS `UIImage(named:in:.module)`、macOS `Bundle.module.image(forResource:)`，命中后 `.alwaysTemplate`/`isTemplate` 渲染并 `.resizable().scaledToFit().frame(size)`）→ **没有则回退 `Image(systemName: glyph.symbolName).font(.system(size: size, weight: weight))`**。颜色由调用方 `.foregroundStyle(AppGlassColor.teal / .ink …)` 决定。
- **换图指引**（也写在源文件头 1–20 行）：把单色模板图标加进 `Sources/OnwayUIKit/Resources/Media.xcassets` 同名 imageset（优先 `glyph-home` 这类 `glyph-<rawValue>`，或裸 `home`）即可自动生效，不改页面；只换某语义的回退 SF Symbol 改 `symbolName` switch 一行；macOS 快照宿主若读不到 SPM 编译的 assets，可同时把同名 PNG 放 `Resources/`。**当前没有 `glyph-*`/语义同名 imageset，全部走 SF Symbol 回退**（资源命中分支待用户给第一套新图标时验证）。

## 2. 快照基线（14 张，全部新增；旧基线 0 改动）

权威目录 `mobile_app/Tests/OnwayUIKitTests/__Snapshots__/`（每张 PNG 同名 `.env.json` sidecar 由 `SnapshotHarness` 录制，环境 `macOS 27.2.1 arm64`）；本目录为副本。

| 文件 | 尺寸 | 看守内容 |
|---|---|---|
| `AppGlassCanvas_default.png` / `AppGlassCanvas_default_dark.png` | 358×230 | L0 画布：浅色 4 层柔光 / 深色 3 层低亮光斑 + 基色 |
| `AppGlassCard_glass.png` / `AppGlassCard_glass_dark.png` | 358×168 | L1 通用玻璃卡 + `AppGlassType`/`AppGlassColor` 文字 |
| `AppGlassCard_glassStrong.png` / `AppGlassCard_glassStrong_dark.png` | 358×168 | L2 强调玻璃（更实/更亮） |
| `AppGlassCard_floating.png` / `AppGlassCard_floating_dark.png` | 358×168 | L3 浮层底（TabBar/Sheet 用） |
| `AppGlassCard_soft.png` / `AppGlassCard_soft_dark.png` | 358×168 | L4 软玻璃（无重阴影） |
| `AppGlassCard_solid.png` / `AppGlassCard_solid_dark.png` | 358×168 | L5 实底槽（`strip`，不描边不投影） |
| `AppGlyphView_default.png` / `AppGlyphView_default_dark.png` | 358×200 | `AppGlyphView` 16 个代表语义（SF Symbols 回退现状、teal/ink 前景色） |

测试实现：`Tests/OnwayUIKitTests/AppGlassSnapshotTests.swift`（`AppGlassCanvas` 2 + `AppGlassCard` 5 档×2 + `AppGlyphView` 2 = 14 次 `SnapshotHarness.assert`，9 个 test method）。已逐张目检：非空白、无裁切、文字清晰、浅/深层次可辨（glass/strong/floating 浅底更实、深底墨绿玻璃；soft 轻透；solid 中性槽；Glyph 图标全部渲染）。

## 3. 测试（新增 19 cases）与门禁

- `Tests/OnwayUIKitTests/AppGlassTests.swift`：
  - `AppGlassTokenTests` 5 条：radius 5 值；5 档顺序；7 档字阶 size/lineHeight/tracking；字重；级别圆角/阴影策略。
  - `AppGlyphTests` 5 条：**每个 glyph 的 SF Symbol 名非空**、**每个 glyph 的 SF Symbol 在系统符号库真实存在**（`NSImage(systemSymbolName:)`，防写错名渲染空白）、目录覆盖卡片点名语义、assetNames 查找顺序、首资源名一一对应唯一。
- 验证命令：`swift build` exit 0；`swift test` **920 passed / 0 failed**（901 + 19；whereof 14 新快照非更新模式通过，旧快照与旧单测全过）；`bash mobile_app/scripts/gate.sh` **exit 0**（G-13 旧页面不改、G-14 仍 6/白名单 6、G-16 新 View `AppGlassCanvas`/`AppGlassCard`/`AppGlyphView` 各 ≥2 基线、G-22 等全过）。
- 边界核对：`git status --short` 无 modified tracked 文件；仅新增 4 源文件 + 2 测试文件 + 14 PNG/14 env sidecar + 本证据目录。未改旧 `AppColor/AppRadius/AppFont/AppIcon` 值、未动 OnwayUI 页面、未删旧文件、未改 L10n。

## 4. 已知边界/说明

- `.soft`/`.solid` 的 `AppGlassLevel` 属性为统一 API 给出 outline/highlight 色，但按 README L4/L5 口径：soft 无重阴影（内部高光弱化为 0.55）、solid 不描边/不高光/无阴影。
- 纹理是 155° 线性渐变 + 光斑画布，不含真实 backdrop blur；见 §1.3 取舍理由。Material 可在以后真机验证后再于 modifier 内叠加，不动页面 API。
- 目前没有自定义坐标图（`glyph-*` imageset）；`AppGlyphView` 全部走 SF Symbol 回退分支。imageset 命中分支未用真实资源验证（遵循「现在保持现有 SF Symbols」）。
