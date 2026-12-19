# T860 · 玻璃重设计 ④ 寄件主页（含并入 T842 地址编辑方案 B）· 证据

设备：iPhone 17 模拟器 · iOS 26.0（UDID `B636A314-0B70-42BE-88F1-CA37E1750BE4`）
构建：本分支 `feat/T860`（`xcodebuild -scheme OnwayApp -destination 'id=B636A314…' -derivedDataPath /tmp/t860-dd`）
语言：英文（模拟器默认）· 浅/深各测

## 截图（浅/深）

| 文件 | 说明 |
|---|---|
| `01-home-empty-light.jpg` | 寄件主页空态（浅）：薄荷光斑画布、玻璃 Send/Carry 分段、大标题 `Send`、两块玻璃 P/D tile、玻璃地图钮、玻璃互换圆钮、玻璃 `Send as`、禁用 `Next` 胶囊 + 提示「Add a pickup and a drop-off to continue.」 |
| `02-home-empty-dark.jpg` | 同上（深）：墨绿玻璃 + 亮青点缀，文字/描边随深浅切换 |
| `03-home-pickup-filled-light.jpg` | **T842 闭环**：点 P 行 → 地址详情 → Address 行 → 地图选点 → 填联系人 → Confirm 后回首页：P 行显示 `Bulatan Sultan Muhammad, …` + `Amir Rahman · +60 12-987 6543`；提示自动变「Add a drop-off location to continue.」，Next 仍禁用 |
| `04-home-pickup-filled-dark.jpg` | 同上（深） |
| `05-address-detail-empty-light.jpg` | 地址详情弹窗（`Pickup details`，玻璃画布）：Address 触发行（文字 + › + 玻璃地图钮）、Floor and unit no.（0/120 计数）、Contact name *、Contact number *、Confirm 禁用 |
| `06-address-detail-filled-focus-light.jpg` | 同一弹窗填完态：Address 已被地图选点回填、姓名/电话已填、电话框聚焦（3pt teal 光环 + 外扩光晕）、Confirm 变实底可点；键盘同时可见（说明字段焦点/键盘避让正常） |
| `07-address-search-sheet-light.jpg` | 点 Address 行叠出的纯搜索抽屉（`Edit pickup address`）：grabber、玻璃关闭圆钮、搜索输入、`Choose on map` 玻璃行、空态引导句。全部 23 个新 key 已解析为英文（不是 key 原文） |
| `08-map-picker-pin-light.jpg` | `Choose on map` → 关搜索抽屉 → `MapPickerView`：顶部玻璃搜索条、底部 L3 玻璃浮层面板（`Pickup` 行已解析出 `Bulatan Sultan Muhammad, 吉隆坡, Kuala Lumpur`，Confirm 可用）。静态玻璃是半透明渐变（无 backdrop 模糊，见下） |

> 截图取自 `xcrun simctl io … screenshot`（1206×2622），压成 1000 宽 JPEG 入库（原始 PNG 在模拟器机运行时生成，未保留）。

## 改了什么

### 寄件主页（`OnwayUI/Home/HomeContent.swift`、`HomeView.swift`）

- 页面壳：旧 `AppScreen(title: "")`（纯色 canvas + 隐藏导航栏）→ `ZStack { AppGlassCanvas(); ScrollView { VStack { HomeContent } } }`
  + `.safeAreaInset(edge: .bottom) { AppFooterBar { homeFooter } }`（原 `AppScreen` footer 的「进行中小卡 / 承运匹配卡」逻辑整段搬进 `homeFooter`，一字未改行为）+ `.toolbar(.hidden)`。
- `HomeContent`：分段与 `Send as` 走 `AppSegmentedControl(glass: true)`；新增大标题块 `titleBlock`（`AppGlassType.t40`，复用既有 key `home.title.send` = `Send`，无新文案）；P/D tile 由 `AppColor.addressTileFill` 实底 → `.glassSurface(.glass, radius: AppGlassRadius.card)`；地图钮 → `AppPlainButton` + `AppGlyphView(.map)` + `.glassSurface(.glassStrong, radius: AppGlassRadius.iconButton)`（44pt 热区 `contentShape` 保留）；互换钮 → `AppGlyphView(.swap)` + `.glassSurface(.glassStrong, circle)`；全部文本 `AppFont.*`→`AppGlassType.*`、`AppColor.*`→`AppGlassColor.*`；圆标 P=`soft`/`teal`、D=`teal`/`btnInk`；`Next` 走 `AppButton(..., glass: true)`。
- T842：`HomeSendAddress.floorUnit` 字段；点 P/D 行 → `openAddressEdit(.pickup/.dropoff)` → `HomeAddressEditSheet`（原生 `.sheet` + `NavigationStack`，草稿 `HomeAddressDetailDraft` 从当前地址载入）；Address 行 → `addressSubRoute = .search(side)` 叠 `HomeAddressSearchSheet`；`Choose on map` → 先关搜索、`onDismiss` 接力开 `MapPickerView`；搜索/地图回填只调 `applyAddressSelection`（只写 name/region/coordinate，楼层/联系人/电话原样保留）；Confirm → `applyingToHomeAddress()` 写回 `pickupAddress` / `dropoffAddress`。旧的 `contactSheetTarget` / `AppContactSheet` / `contactSheetConfig` / `.appSheet(` 全部删除。
- 玻璃化细节：详情弹窗内容铺 `AppGlassCanvas`，`ZStack(alignment: .topLeading)`（实测默认居中会让表单悬空 ~120pt，已修）；关闭钮 `AppGlyphView(.close)`。

### 新增/改造的页面组件

| 文件 | 改动 |
|---|---|
| `Home/HomeAddressEditSheet.swift` | 既有 T796 内容层 + T842 的草稿转换 `init(address:)` / `applyingToHomeAddress()` / `copy.title`；样式：`AppTextField(glass: true)` ×3、`AppButton(glass: true)`、Address 行 `.glassSurface(.glassStrong, radius: AppGlassRadius.field)`（高 48）、图标 `AppGlyphView(.map/.chevronRight)`、字阶/色改 `AppGlass*` |
| `Home/HomeAddressSearchSheet.swift`（新，32 行→ T842 版本 + 玻璃化） | 复用 `AppSearchModel` / `model.resolve`，64pt 两行候选、`Choose on map` 支线、四态分支；`AppGlassCanvas` 底 + `glassSurface` 行/按钮/浮层、`AppGlassColor/Type` |
| `Map/MapPickerView.swift` | 底部浮层面板 `.glassSurface(.floating)`、顶部 `AppSearchField(style: .glass)`（T870 玻璃皮肤）、距离胶囊/`pointsCard`（`CardContainer(glass: .glassStrong)`）/`AppButton(glass:true)` ×2 /文字/图标（`AppGlyphView(.pickup/.dropoff/.route/.distance)`）全玻璃 |
| `Send/SendPlaceView.swift` | 玻璃页壳：`AppGlassCanvas` + `ScrollView` + `AppGlassPageHeader`（返回圆钮→`dismiss()`）+ `AppFooterBar` 玻璃主按钮（`.toolbar(.hidden)` 隐藏系统栏）；内容 `AppStepBar(glass:true)`、`CardContainer(glass:.glassStrong)`、`AppFormRow(glass:true)`、`AppPlainButton` 替换 4 处裸 `Button`（行点击/地图键/互换/…）、`AppGlyphView(.map/.swap/.forward)`；搜索面板 `style: .glass` |

### L10n

- `localization/pieces/home.xcstrings`：新增 23 个 key（`home.address.detail.*` 11 + `home.address.search.*` 12，含 zh-Hans 译文；来自 T842 分片）。
- 已按 Lead 放行在本地跑 `bash scripts/gen-strings.sh` → 合并 `localization/Localizable.xcstrings`（651 keys）并生成 `en.lproj` / `zh-Hans.lproj` 两个 `Localizable.strings`。

### G-14 白名单

`mobile_app/scripts/g14-known-violations.txt`：删掉本卡修好的 4 条 — `Home/HomeContent.swift:682`（mapButton 改 `AppPlainButton`）、`Send/SendPlaceView.swift:439/529/573`（4 处裸 Button 全改 `AppPlainButton`）。实测 `python3 scripts/lint-g14-native-controls.py` → ✓ 命中 2 处均在白名单内。别人的行未动。

## 快照（G-16）变动（17 张重录 + 2 张新录；容差未动、无放宽断言）

| 快照 | 像素差（vs 旧基线） | 原因 |
|---|---|---|
| `HomeContent_redesign_default(_dark)` | 88.79% / 98.86% | 画布 `AppColor.background`→`AppGlassCanvas`（整幅渐变）+ 新增 `Send` 大标题 + 玻璃 tile/按钮/分段 |
| `HomeContent_empty` / `_dark` | 86.64% / 98.73% | 同上（空态；草稿态 P/D + 禁用 Next） |
| `HomeContent_partialPickupOnly` | 87.29% | 同上（只填 P） |
| `HomeContent_recipientFilled` | 88.73% | 同上（D 已填联系人行） |
| `HomeContent_charter` | 87.63% | 同上（Charter 选中） |
| `HomeContent_longText` / `_longText_ax1` | 88.71% / 88.71% | 同上（长文本边界；`lineLimit/fixedSize/layoutPriority` 未动） |
| `MapPickerContent_located` / `_dark` | 22.92% / 41.88% | 距离胶囊/当前定位按钮/points 卡/按钮/图标玻璃化 |
| `MapPickerContent_denied` | 23.59% | 同上（定位被拒的 AppBanner 模型 tint 改 AppGlass） |
| `MapPickerContent_empty` | 17.82% | 同上 |
| `MapPickerContent_single_dropoff` / `_dark` | 11.28% / 28.54% | 同上（单字段模式） |
| `SendPlaceContent_default` / `_dark` | 21.18% / 50.21% | `AppStepBar(glass:true)` + `CardContainer(glass:.glassStrong)` + `AppFormRow(glass:true)` 文字/图标玻璃化（`stage` 仍为旧背景；深色差更大因底色反转） |
| `HomeAddressSearchSheet_idle(_dark)`（新） | 新基线 | 新 View 的玻璃外观（`AppGlassCanvas` + 玻璃行/按钮/文字） |

**未改** 其它既有基线（含 `AppToggle`/`AppDatePicker` 等 T801/T858 相关）。`HomeContent` 的 `stage()` 改 `.background(AppGlassCanvas())` 以匹配新画布（旧纯色不是本页的底了）。

## 测试 / 门禁

```
swift build                 # Build complete!
swift test                  # 1000 tests：491 UITests + 305 UIKitTests + 9 Integration + 118 Domain + 77 Data
                            # 0 failures 除 1 条既有 flake（见下）
python3 scripts/lint-g14-native-controls.py   # ✓ 通过（命中 2 处均在白名单）
bash scripts/gate.sh        # exit 0 ✓ 全部门禁通过（合并 origin/onway-ios 04a7ef7 含 T889 之后）
```

**合并主干**：`git merge origin/onway-ios`（带入 T889 `04a7ef7` 与 T864 `c7e873d`）无冲突；L10n 以主干产物为基础再跑 `gen-strings.sh` → `Localizable.xcstrings` 684 keys（home 23 + carry 新增都在）。合并后重新跑：`swift build` ✓、`swift test` 1000 tests 仅既有 flake 红、`gate.sh` exit 0（`SendPlaceView(0张)` 报红随 T889 的玻璃壳判定消失）。

- **既有 flake（非本卡引入）**：`OnwayUIKitTests.T870GlassFeedbackSearchSnapshotTests.testBannerGlass` — 单跑通过，全量/UIKit bundle 跑时 `AppBanner_glass_default` 差 0.0700 > 容差。我在干净主干 `96e99ed`（`/tmp/t860-mainchk`）跑 `swift test --filter OnwayUIKitTests` 与全量 `swift test` **同样红这一条**（同差异）。Lead 已确认为既有 flake（T890 在修）；我未改该基线、未放宽容差。
- L10n 相关两条（`StringsPiecesIntegrityTests.testEveryKeyResolvesToRealText`、`T842HomeAddressFlowTests testAddressDetailAndSearchCopyKeysResolve`）在 `gen-strings.sh` 之后已转绿。
- `bash scripts/gate.sh`：**exit 0「✓ 全部门禁通过」**（合并 T889 `04a7ef7` 后）。合并前曾只剩一条红 G-16「SendPlaceView(0张)」：`SendPlaceView` 的 body 从 `AppScreen` 换成 `AppGlassCanvas`+`ScrollView` 玻璃壳后旧 `is_shell_view()` 只认 `AppScreen`。按 Lead 指示未改 gate、未塞页面名进 EXEMPT，等 T889（让 gate 认玻璃壳）合入后自然转绿。
- **push**：按 Lead 定夺（仅对上述既有 flake）用 `git -c core.hooksPath=/dev/null push -u origin feat/T860` 绕过本地 pre-push；不复用其它豁免，以 CI 全量重跑为准。

## 验证过的交互（模拟器实测）

1. 首页空态：Next 禁用、提示「Add a pickup and a drop-off to continue.」；无障碍树节点全在（`Pickup location, Search for a place, or pick it on the map`、`Pick on map`、`Swap pickup and drop-off`、`Drop-off location…`、`Pooled`、`Charter`、`Next disabled`）。
2. 点 P 行 → `Pickup details` 弹窗打开；Address / Floor and unit no. / Contact name * / Contact number * / Confirm 全部可读；新旧 key 全解析。
3. 点 Address 行 → `Edit pickup address` 搜索抽屉；点 `Choose on map` → 搜索抽屉关闭 → 地图页打开（`90. 一次性接力））。
4. 点地图落 pin → 反查 `Bulatan Sultan Muhammad, 吉隆坡, Kuala Lumpur` → Confirm 回详情 → Address 行已填。
5. 填 Contact name `Amir Rahman`、Contact number `+60 12-987 6543`（输入被实际写入并显示在字段里；电话框聚焦光环可见）→ Confirm 由禁用变可点。
6. 点 Confirm → 弹窗关、回首页：P 行显示 `Bulatan Sultan Muhammad, …` + `Amir Rahman · +60 12-987 6543`；`Next` 仍禁用因 D 未填；提示自动变为「Add a drop-off location to continue.」。→ **T842 回填 + 写回首页验证通过**。
7. 切深色：首页空态/已填两态均正常（玻璃墨绿+亮青）。

**未实测/说明**：
- 未在模拟器上真敲键盘打字搜索候选（模拟器键盘输入在自动化里不可靠）——搜索抽屉只验证了打开 + 空态文案 + `Choose on map` 跳转；`AppSearchModel` 是既有状态机未改。
- `AppGlassSurface` 是静态半透明渐变，没有真正的背景模糊（T857 设计决定：ImageRenderer 稳定）。叠在地图上时对比度低于实底白卡（见 `08`），这是现有原语层的固有取舍，未改 OnwayUIKit。
- TabBar 仍为 T868 的收口范围，本卡只保证 HomeView 内无旧样式残留。

---

## T893 复审整改（同分支 `feat/T860` 新 commit）

T893（Lead 移动端开发）复审指出**方向性问题（P1）**与 P2，本提交按裁决改完：

### P1：搜索抽屉不再自绘 chrome，改由 `AppSheet(glass: true)` 承载

- `HomeAddressSearchSheet.swift`：删掉自绘 `grabber`（`Capsule` 36×5）、`header`（标题 + 圆形 × 关闭钮）、`onCancel` 参数，以及自己的 `AppGlassCanvas` 底 —— 降为**纯内容层**：`searchField`（`AppTextField.bareInput`）/ `chooseOnMapRow` / 四态（idle·searching·noResult·failed·results）。文件头注明 chrome 归 `AppSheet`。
- `HomeView.swift`：搜索抽屉从裸 `.sheet(item: $addressSubRoute)` + `.presentationDragIndicator(.hidden)` 改为
  `.appSheet(isPresented: addressSearchPresented, config: addressSheetConfig(for: side), onClose: { addressSearchSide = nil }) { HomeAddressSearchSheet(...) }`
  其中 `AppSheetConfig(title: addressSearchCopy(for: side).title, detents: [.large], showsCloseButton: true, glass: true)` —— **标题 + 关闭走原生 toolbar、抓手为系统 `.presentationDragIndicator(.visible)`、圆角 36 与玻璃画布由 AppSheet 自带**（与 T864 Step1 备注抽屉同款）。
- 子层状态拆成 `addressSearchSide`（搜索，AppSheet 承载）与 `addressMapSide`（单点地图，原生 `.sheet(item:)`，`MapPickerView` 原样）。
- `Choose on map` 接力：`onChooseOnMap` → `pendingAddressMapSide = side; addressSearchSide = nil` → 内容 `.onDisappear { presentPendingAddressMap() }` → 等 350ms → `addressMapSide = side`（AppSheet 没有 onDismiss 回调；实测接力成功，见截图 08 同款地图页）。

### P2：两张子层补 36 圆角

- 地址详情 `.presentationCornerRadius(AppRadius.sheet)`（=36）；地图子层 `.presentationCornerRadius(AppRadius.sheet)`。
  注：既有 `CornerRadiusConsistencyTests.testNoHardcodedPresentationCornerRadius` 只认 `AppRadius.sheet`（与 `AppGlassRadius.sheet` 同值 36），故用 `AppRadius.sheet` 不改既有规则。
- 搜索抽屉圆角由 `AppSheetConfig(glass: true)` 自动带（`presentationCornerRadius(config.glass ? AppGlassRadius.sheet : AppRadius.sheet)` → 36）。

### 测试 / 快照（T893 后）

- `HomeAddressSearchSheetSnapshotTests`：构造去掉 `onCancel`；`stage()` 把纯内容层放在 `AppGlassCanvas` + 左右 20pt 页边距里拍（模拟 AppSheet 内容区），重录 `HomeAddressSearchSheet_idle(_dark)`；结构断言删 `AppPlainButton(action: onCancel)`，新增负向断言：源码不得出现 `grabber` / `Capsule(` / `xmark` / `onCancel` / `AppGlassCanvas` / `presentationDragIndicator`（防止手绘 chrome 回来）。
- `T842HomeAddressFlowTests.testHomeViewWiresAddressDetailSearchAndMapFlow`：期望串更新为 `addressSearchSide = side`、`.appSheet(`、`isPresented: addressSearchPresented`、`config: addressSheetConfig(for: side)`、`showsCloseButton: true`、`glass: true`、`.onDisappear { presentPendingAddressMap() }`、`addressMapSide = side`、`.sheet(item: $addressMapSide)`；removed 列表去掉 `.appSheet(`（现为搜索抽屉合法使用），加上 `presentationDragIndicator(.hidden)`；新增断言 `.presentationCornerRadius(AppRadius.sheet)` 存在。
- `HomeContentRedesignSnapshotTests.homeView…`：期望 `item: $addressSubRoute` → `.appSheet(`；removed 列表去掉 `.appSheet(`。
- 合计：**17 张重录 + 新录 2 张（T860 初版）+ T893 重录 `HomeAddressSearchSheet_idle(_dark)` 2 张**；容差/断言未放宽。

### T893 后复跑（合并 `04a7ef7` 的主干上）

```
swift build      # ✓
swift test       # 1000 tests：491 UITests + 305 UIKitTests + 9 Integration + 118 Domain + 77 Data
                 # 唯一失败 = 既有 flake T870 testBannerGlass（非本卡引入，见上）
bash scripts/gate.sh   # exit 0 ✓ 全部门禁通过
```

**模拟器实测（AppSheet 版，本分支重建后）**：
- 点 P 行 → `Pickup details`（玻璃详情）→ 点 Address → `Edit pickup address` 抽屉：AX 树出现系统 `Button label="Sheet Grabber" value="Expanded"`、`NavigationBar name="Edit pickup address"`、原生 `Button label="Close"`；无手绘 grabber/圆形 ×。
- 点搜索框 → 键盘出、`TextField label="Search for an address" focused`；输入 `Pavilion` → 8 条 64pt 两行候选（A11y label 含地名+地址）；点首条 `Pavilion Kuala Lumpur` → 抽屉关，详情 Address 行变为 `Pavilion Kuala Lumpur · 168, Jalan Bukit Bintang, 55100 Kuala Lumpur, …`（`applyAddressSearchResult` 只写地址三字段）；Floor/联系人/电话未动。
- 再点 Address → `Choose on map` → 3.5s 内地图页打开（AX 树为 `VKPointFeature` 地图 + `Pickup`/`Confirm`/`Back`/`Search for a place` TextField）；点地图 `Back` → 回 `Pickup details` 抽屉。→ 接力成功。
- 新截图：`09-address-search-appsheet-light.jpg`（AppSheet 初始态：系统 grabber + 原生 toolbar `Close`/标题）、`10-address-search-results-light.jpg`（输入 `Pavilion` 后的 64pt 候选列表 + 键盘）。

