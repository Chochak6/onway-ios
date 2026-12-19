# T870 · 玻璃重设计 ②c 控件·反馈与搜索（OnwayUIKit，additive）

- 分支 `feat/T870`（起点 `origin/onway-ios` @ `6b2735e` = T857 基座已合入）。
- 设计依据：`docs/design/new design/redesign-2026-12-19/components/14-feedback.png`、`15-search.png`
  及 `src/html/{14-feedback,15-search}.html` 的 CSS 真值（padding / 圆角 / 字阶 / 色）。
- **纯 additive**：旧 API 的默认外观/默认值一字未改（旧 `.standard`/`.system` 分支保留原视图树），
  默认参数不变 → 旧页面调用点 0 改动、**旧快照 0 张重录 / 0 漂移**；
  所有颜色/圆角/字阶取自 `AppGlassColor / AppGlassRadius / AppGlassType`（`AppGlass*` 基座未改），
  glass 皮肤图标一律走 `AppGlyphView`。
- 验证：`swift build` exit 0；`swift test` **941 passed / 0 failed**（全量套件通过；旧基线逐张比过，0 漂移）；
  `bash scripts/gate.sh` **exit 0**（含 G-13 / G-14 / G-16 逐组件基线覆盖）。

## 1. API（全部是新增可选参数，旧调用不用改）

| 文件 | 新 API | 默认（旧） | 玻璃皮肤（新） |
|---|---|---|---|
| `Primitives/AppToast.swift` | `AppToastStyle { standard, glass }`；`AppToast(message:tone:style:)` | `.standard`：surface 底 + 发丝边 + shadow md，旧像素不变 | `.glass`：`glassStrong` 胶囊（`border-radius:9999`）+ 玻璃描边 + 轻阴影；**行内按内容宽**（无 Spacer）；18pt `AppGlyphView`（success=.check / info=.info）+ 15/600 ink 文案；padding 16×10 |
| `Primitives/AppBanner.swift` | `AppBannerStyle { standard, glass }`；`AppBanner(model:style:)`；`AppBannerModel.subtitle: String?`、`.glyph: AppGlyph?`（默认 nil）；`AppBannerModel(glyph:title:subtitle:actionTitle:onAction:)` 便捷构造 | `.standard`：旧 HStack/配色/AppButton，旧像素不变 | `.glass`：青→蓝渐变玻璃（teal2 .24 → blue .20 浅/.12 深）+ 1pt `glassBorder` + 圆角 22 + padding 16×14；`AppGlyphView` 20 teal + 15/600 ink 标题 + 13 ink2 副行 + 13/600 teal 文字动作 |
| `Primitives/AppAlert.swift` | `AppAlertStyle { system, glass }`；`appAlert(…, style:)`；新 `public struct AppGlassAlertDialog` | `.system`：原 `.alert(...)` 代码一字未动 | `.glass`：overlay 浮层（`ink` .28 遮罩）+ `AppGlassAlertDialog`：`glassStrong` 28 圆角卡 + 22/700 ink 标题 + 15/400 ink2 说明 + loading（clock 图标 + `common.processing`、两钮禁用）/ error（danger 13）行 + 两枚胶囊钮（取消：`glass` 软玻璃；确认：`btnBg`/`btnInk`，破坏性用 `danger`） |
| `Primitives/AppPriceDock.swift` | `AppPriceDockStyle { standard, glass }`；`AppPriceDock(label:amountText:style:)` | `.standard`：旧 caption + 28 semibold，旧像素不变 | `.glass`：`glassStrong` 玻璃卡 28 圆角 + 13 ink2 标签 + 34/700 ink 等宽金额（新字阶 t34，对应新版核对页大金额）；padding 16×14 |
| `Primitives/AppSearchPanel.swift` | `AppSearchPanelStyle { standard, glass }`；`AppSearchPanel(…, style:)`；新 `public struct AppGlassSearchResultsCard`（+ `AppGlassSearchResultItem`）、`public struct AppGlassSearchMessageCard` | `.standard`：旧视图树，旧像素不变 | `.glass`：`AppGlassCanvas` 底 + 22/700 ink 标题 + 44 玻璃关闭圆钮（`AppGlyphView(.close)`）+ `glassStrong` 胶囊搜索条（复用 `GlassSearchInputRow`）+ 玻璃内容卡（引导/搜索中/空结果/失败/结果列表）；结果用 `AppGlassSearchResultsCard`（15-search 板） |
| `Components/AppSearchField.swift` | `AppSearchFieldStyle { standard, glass }`；`AppSearchField(…, style:)`；`AppSearchFieldCopy.clearTitle: String?`（默认 nil） | `.standard`：`bareInput` + 旧下拉，旧像素不变 | `.glass`：`glass` 卡 28 圆角 + padding 12；**不叠灰胶囊**：`AppGlyphView(.search)` 20 `ink3` + `ObservableField`（`bareInput` 内部同一「自绘可见层+原生交互层」输入核，t15 ink）+ 非空时 13/600 teal 文字「清除」（`clearTitle`）；下拉列表用 `AppGlassSearchResultsCard` / `AppGlassSearchMessageCard` |
| `Components/EmptyStateView.swift` | `EmptyStateViewStyle { standard, glass }`；`EmptyStateView(…, style:)` | `.standard`：旧插图圆底/字阶，旧像素不变 | `.glass`：`glass` 玻璃卡 28 圆角（padding 22×16）；62pt `soft` 圆底 + 28pt teal `AppGlyphView`（noData=.truck / noMatch=.search / routeFailure=.warning，三变体仍互异）+ 10pt 上距 17/600 ink 标题 + 3pt 上距 13 ink2 说明；有操作时仍走旧 `actionStack` |

## 2. 与组件板逐项对照（14-feedback / 15-search）

| 板 / CSS 真值 | 落地 | 证据（`Tests/OnwayUIKitTests/__Snapshots__/` 同名副本在本目录） |
|---|---|---|
| `.toast{padding:10px 16px;border-radius:9999px;background:var(--glass-strong);border:1px solid var(--gb);font-size:15;font-weight:600}` + 18pt 勾 | `AppToast(.glass)`：AppGlassLevel.glassStrong + capsule + 16/10 padding + `.t15`+semibold + `AppGlyphView(.check, 18)` ink | `AppToast_glass_default(.dark).png` |
| `.banner{border-radius:22px;padding:14px 16px;background:linear-gradient(135deg, rgba(20,184,166,.24), rgba(125,211,252,.20))}` + `.plain` 13/600 teal | `AppBanner(.glass)`：r22、16/14 padding、teal2 .24→blue .20（深 .12）、`AppGlyphView(.route, 20)`、t15 semibold 标题 + t13 ink2 副行 + t13/600 teal 动作 | `AppBanner_glass_default(.dark).png` |
| `.glass.card{padding:22px 16px}` + 62 圆 `soft` 底 + 28 icon + `.t17` 上距 10 + `.t13 muted` 上距 3 | `EmptyStateView(.glass)`：glass level、r28、16/22 padding、62 圆底/28 glyph、`t17`+10、`t13 ink2`+3 | `EmptyStateView_glass_default(.dark).png` |
| `.glass.card{padding:12px}`：放大镜 20 `ink3` + `.t15 ink` 文本 + `.plain` 13 teal「清除」 | `AppSearchField(.glass)`：glass level、r28、12 padding、`AppGlyphView(.search, 20)`、`ObservableField` t15 ink、13/600 teal「清除」 | `AppSearchField_glass_default(_dark)`（空）/ `AppSearchField_glass_filled(_dark)`（Pavilion + 清除） |
| `.glass.card{padding:4px 16px}` 行 `min-height:58`：34 圆角 12 `soft` 托 + pin 18 + `.t15` 600 + `.t13 muted` + 18 chevron | `AppGlassSearchResultsCard`：r28、16/4 padding、行 minHeight 58、34×34 `soft` 圆角 `AppGlassRadius.iconTile` + `AppGlyphView(.pin, 18)` teal、t15 semibold ink、t13 ink2、`AppGlyphView(.chevronRight, 18)` ink3；每行原生 Button | `AppGlassSearchResultsCard_default(.dark).png` |
| 空结果 `.glass.card{padding:16px}` 居中 `.t15 muted` / `.t13 faint` 上距 3 | `AppGlassSearchMessageCard`：r28、16 padding、t15 ink2 + 可选 t13 ink3（间距 3） | `AppGlassSearchMessageCard_default(.dark).png` |
| 组件板未给 Alert / PriceDock 专属图 | 按新设计语言补：玻璃确认卡 / 玻璃价格条（见上表 API）；AppAlert 的旧默认仍是系统 `.alert`，玻璃样式需显式 `style: .glass` | `AppGlassAlertDialog_default(_dark)`、`AppGlassAlertDialog_loading(_dark)`、`AppPriceDock_glass_default(_dark).png` |
| 搜索面板（15-search 的宿主页） | `AppSearchPanel(.glass)`：`AppGlassCanvas` + 22/700 标题 + 44 玻璃关闭钮 + `glassStrong` 胶囊搜索条 + 玻璃消息卡/结果卡；idle 态入基线 | `AppSearchPanel_glass_default(.dark).png` |

## 3. 快照基线（22 张，全新增；旧基线 0 改动）

权威目录 `mobile_app/Tests/OnwayUIKitTests/__Snapshots__/`（PNG + 同名 `.env.json`）；本目录为 PNG 副本。
尺寸 393×N（内容宽 353 = 新设计 393 屏 − 左右 20；玻璃样本垫 `AppGlassCanvas` 底 + pageHorizontal 20）。

| 文件 | 尺寸 | 看守内容 |
|---|---|---|
| `AppToast_glass_default.png` / `_dark.png` | 393×84 | 玻璃 Toast 行内胶囊（浅/深 ink、图标 18） |
| `AppBanner_glass_default.png` / `_dark.png` | 393×120 | 路线摘要玻璃横幅（青蓝渐变两主题、副行单行、动作 13/600 teal） |
| `AppGlassAlertDialog_default.png` / `_dark.png` | 393×250 | 玻璃确认弹窗卡（危险按钮红底白字、取消软玻璃） |
| `AppGlassAlertDialog_loading.png` / `_loading_dark.png` | 393×270 | loading 两钮禁用 + 进行中行（clock 图标；无 ProgressView 黄条伪影） |
| `AppPriceDock_glass_default.png` / `_dark.png` | 393×150 | 玻璃价格条（t13 label / t34 等宽金额） |
| `EmptyStateView_glass_default.png` / `_dark.png` | 393×260 | 玻璃空态（62 圆底 truck / t17 / t13） |
| `AppSearchField_glass_default.png` / `_dark.png` | 393×100 | 玻璃搜索条空态（放大镜 + 占位，无清除） |
| `AppSearchField_glass_filled.png` / `_dark.png` | 393×100 | 玻璃搜索条已填（Pavilion + 清除） |
| `AppGlassSearchResultsCard_default.png` / `_dark.png` | 393×230 | 玻璃结果卡 3 行（34 图标托 / pin / t15+t13 / chevron / minHeight 58） |
| `AppGlassSearchMessageCard_default.png` / `_dark.png` | 393×110 | 玻璃空结果卡（t15 ink2 + t13 ink3 副句） |
| `AppSearchPanel_glass_default.png` / `_dark.png` | 393×300 | 玻璃面板 idle（canvas / 22 标题 / 44 圆钮 / glassStrong 搜索条 / 消息卡） |

新增测试文件 `Tests/OnwayUIKitTests/T870GlassFeedbackSearchSnapshotTests.swift`：12 个 test case
（11 个快照用例 + 1 个 additive API 契约 `testLegacyCallSitesKeepDefaults`）。
**未放宽任何旧断言/容差**；多行均按新字阶（`AppGlassType`）固定字号，不依赖旧动态字体。

## 4. 近似与已知边界（如实交代）

1. **`AppBanner` 渐变端点**：设计浅端 `rgba(125,211,252,.20)`（sky-300）；`AppGlassColor` 无 sky token，
   用语义最近的 `blue`（浅 #1D4ED8 / 深 #60A5FA）取 .20/.12 —— 浅色端比设计略深偏蓝，整体青→蓝方向一致。
   深色起点设计为 `rgba(20,184,166,.24)`，token `teal2` 深色 #2DD4BF 略亮（.24）——属基座 token 取值。
2. **`AppBanner` 圆角 22 / 若干 padding 10/12/14/22**：`AppGlassRadius` 只有 5 档（28/36/16/14/12），
   设计 `.banner border-radius:22px` 无对应档 —— 不改 T857 基座，在 `AppBannerGlassMetrics.radius = 22`
   局部命名并注明；其余 padding 亦按设计 CSS 原值局部命名（设计稿网格值）。
3. **`AppSearchField(.glass)` 用 `ObservableField` 而非 `bareInput`**：`AppTextField.bareInput` 自带
   `AppColor.segmentTrack` 胶囊底（无法通过参数去掉，AppTextField.swift 属 T858）；玻璃板要求「玻璃上直接
   放文字」。`ObservableField` 是 bareInput 内部同一输入核（自绘可见层 + 原生交互层），本卡在
   `GlassSearchInputRow` 补回与 bareInput 同口径的焦点双向同步，并保留 `.onTapGesture` 点整行聚焦
   （与 ObservableField 自身点击聚焦同义，不是伪装按钮；页面层 G-14 不受影响）。待 T858 给
   `bareInput` 加 glass/无底槽后可回迁。
4. **`AppGlassAlertDialog` loading 态**：未放系统 `ProgressView`（`ImageRenderer` 离屏会退化成黄色
   占位符 → 基线会是假像素），用 clock 语义图标 + `common.processing` + 两钮禁用置灰表达；真机上语义
   （两钮禁用、进行中提示、error 行内显示）保留。旧 `.system` 分支仍用系统 ProgressView/alert 未改。
   同理 `AppGlassSearchMessageCard(showsProgress:)` 用 clock 图标代替 ProgressView。
5. **`EmptyStateView(.glass)` 操作按钮**仍是 `AppButton`（旧皮肤）：AppButton 属 T858 表单控件卡，
   本卡不改；玻璃空态不带操作时与 14-feedback 板一致（入基线）。页面接入时按钮将随 T858 的 glass 样式。
6. **`AppGlassSearchMessageCard` 副句**：设计空结果有第二行「试试更短的关键词」；`AppSearchPanelCopy`
   没有该字段（不新增 L10n key），组件 API 提供可选 `detail`，页面未注入时只显示主句；基线用 demo
   文案演示两行形态。`AppSearchPanel(.glass)` 的 noResult/idle 只渲染主句。
7. **`AppSearchPanel(.glass)` 的结果/失败态**依赖 `MKLocalSearchCompleter` 运行时数据，快照只拍
   idle 态（与 T802 旧 `AppSearchPanel_default` 同一口径，不伪造搜索状态）；结果行/空结果形态由
   `AppGlassSearchResultsCard_*` / `AppGlassSearchMessageCard_*` 基线看守。
8. **未接入任何页面**：本卡仅改 OnwayUIKit 原语，旧页面继续走 `.standard`/`.system`（0 改动、0 漂移）。
   纯 UIKit 基座的证据 = 上述新基线（同 T857 先例：不交模拟器页面截图；页面换肤由 T859+ 页面卡接入）。
