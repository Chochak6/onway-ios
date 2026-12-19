# T858 · 玻璃重设计 ② 控件·表单类（+ 并入 T841：AppDatePicker 点不开修复）

设备：iPhone 17 Pro 模拟器 `T858-verify`（UDID `B7981A04-C17C-4F25-AEF4-4457FCF11E2B`，iOS 26.0）
构建：本分支 `feat/T858`（基线 `6b2735e`，含 T857 玻璃基座），`xcodebuild` Debug-iphonesimulator，`OnwayApp.debug.dylib` md5 **`78f0147acbbe322c07eb96ef3436da96`**
设计依据：`docs/design/new design/redesign-2026-12-19/README.md` §2/§3 + `components/01-buttons、02-text-fields、03-segmented、04-chips、05-stepper、12-date-picker、13-toggle`。

## 一、改了什么（additive：所有旧 API 默认值不变）

新增 `mobile_app/Sources/OnwayUIKit/Primitives/AppGlassControls.swift`（共用零件，不是新公开 View）：

| 零件 | 作用 |
|---|---|
| `AppGlassControlMetrics` | 48 控制高、3pt 焦点环、1.5pt 错误边、42pt 步进圆钮、51×31 开关等集中常量 |
| `AppGlyph.init?(symbolName:)` + `AppGlassGlyph` | 旧 SF Symbol 名 → `AppGlyph` 语义 key 的反查桥；玻璃控件图标统一走 `AppGlyphView`（极少数无对应语义的旧符号才回退当前 SF Symbol） |
| `AppGlassSwitchToggleStyle` | 玻璃开关：仍然原生 `Toggle` 承载状态/读屏，只是 `ToggleStyle` 用纯 SwiftUI 画轨道+滑块（ImageRenderer 可拍，避免系统 switch 黄条占位） |
| `AppGlassChipBackground` | 玻璃圆 chip / 胶囊 chip 底：选中 = teal 柔底 + 1.5pt teal 描边；未选 = L4 软玻璃 + 1pt 玻璃边 |
| `AppGlassFieldBackground` | 输入槽 L2 glassStrong / 禁用 L5 solid；聚焦 3pt teal 柔光环 + 4pt 外扩光晕；错误 1.5pt danger 边 |

每个原语新增 `glass` 开关（默认 **false / nil** → 旧外观、旧调用完全不变）：

| 原语 | 新参数 / 入口 | 玻璃外观（AppGlass* token） |
|---|---|---|
| `AppButton` | `glass: Bool = false` | 7 档原 Style 全部可玻璃化：主按钮 `btnBg/btnInk`、次按钮 `glassSurface(.glassStrong)` 胶囊、tinted `soft`、danger `danger` + `btnInk`、text/destructive 无底、禁用 `disabled/disabledInk`；图标走 AppGlassGlyph→AppGlyphView；字阶 t17 |
| `AppPlainButton` | `glassLevel: AppGlassLevel? = nil, glassRadius: CGFloat = AppGlassRadius.card` | 传 `.glass/.glassStrong/.soft` 时把 label 包进 `glassSurface(level, radius)`；默认 nil 与旧行为逐字一致 |
| `AppIconButton` | `glass: Bool = false`；新 `init(glyph: AppGlyph,…,glass: Bool = true)` | 44pt 圆 L2 glassStrong + AppGlyphView；teal，禁用 ink3 |
| `AppTextField` | `glass: Bool = false, errorMessage: String? = nil` | label t13 ink2；L2 玻璃槽 16 圆角 / 最小 48 高 / 14 水平内边距；聚焦 3pt teal 环 + 4pt 光晕；错误 danger 边 + t13 行内提示；禁用 solid + ink3 |
| `AppSegmentedControl` | `glass: Bool = false` | 总高 48（4pt padding）L1 玻璃胶囊槽；选中片 L2 glassStrong 渐变 + 1pt 玻璃边 + 轻阴影；选中 t15 semibold ink / 未选 regular ink2；图标 AppGlyphView |
| `AppToggle` | `glass: Bool = false` | 原生 `Toggle` + `AppGlassSwitchToggleStyle`：on 轨 teal、off 轨 solid、knob innerHighlight；横排与 AX3 竖排都支持；禁用 ink3 + 降透明 |
| `AppDatePicker` | `glass: Bool = false` | 外层 L1 玻璃卡（28 圆角，label 在卡内 t13）+ 内层 L2 48 高输入槽（16 圆角，AppGlyphView .clock/.calendar + t15 等宽日期）；错误 danger 边/行内提示；禁用 solid。**同时修复 T841 命中/鬼影，见下节** |
| `AppChoiceGrid` | `glass: Bool = false` | 玻璃 chip 变体：L4 软玻璃未选（ink2）/ teal 柔底 + 1.5pt teal 描边选中（teal），图标 AppGlassGlyph→AppGlyphView（保留 templateImageName 优先） |
| `AppStepper`（在 AppParcelOptions.swift） | `glass: Bool = false` | 42pt L4 玻璃圆钮 + AppGlyphView(.minus/.plus) teal；数值沿用调用处字阶/等宽数；`.disabled` 走原生 |
| `AppParcelOptions` | `glass: Bool = false` | 尺寸圆 chip（64pt，AppGlassChipBackground 圆形）、重量/物品类型胶囊 chip（L4/soft + teal 边）、数量胶囊 L2 glassStrong + shadow + `AppStepper(glass:)`、字阶走 AppGlassType（t17/t15/t11）；**Note 内嵌输入段本次未改**（不在组件板 04/05 范围，仍旧样式；board 未渲染 Note） |
| `AppPicker` | `glass: Bool = false` | label t13 ink2；原生 Picker 放在 L2 玻璃槽（16 圆角/最小 48 高/14 水平内边距）+ AppGlassFieldBackground 的 danger 边 + t13 错误行；loading/empty 弱字 ink3 |
| `StatusChip` | `glass: Bool = false` | L4 软玻璃胶囊 + 1pt 玻璃描边；AppGlassGlyph→AppGlyphView 状态图标；语义色沿旧三档（delivered=ok、cancelled=ink3、其余=ink2）；字阶 t13 semibold |
| `ServiceTypeBadge` | `glass: Bool = false`（两个 init 都加） | L4 软玻璃小胶囊（高 ≥28，水平 10/垂直 4）+ AppGlassGlyph→AppGlyphView 服务图标 + t13 ink2 |

所有新增颜色取 `AppGlassColor / AppGlassLevel`，圆角取 `AppGlassRadius / AppGlassControlMetrics`，字阶取 `AppGlassType`（`.appGlassType`）；没有硬编码 RGB/hex。原有 `classicBody` / 旧代码路径原样保留。G-14 白名单零改动（未新增任何页面层裸控件）。

## 二、T841 修复：AppDatePicker「点不开」+ 2% 鬼影

### 根因
旧 `picker` 是 `ZStack`：可见 `Text(formattedValue)`（`.allowsHitTesting(false)`）上叠 `DatePicker(...).labelsHidden().opacity(0.02)`。
1. 隐形 compact DatePicker 的原生可点区很小（只覆盖它自己的按钮，不是整块值槽）→ 用户点槽的大部分（含右侧空白）没反应；`opacity(0.02)` 的极低透明还容易在 iOS 版本/层级变化时失去可靠命中。
2. 它仍在画像素 → 值与系统控件叠影（T801 evidence 的 2% ghost）。

### 修法（`mobile_app/Sources/OnwayUIKit/Primitives/AppDatePicker.swift`）
- **删除 `opacity(0.02)` 隐形命中写法**（源码已无 `opacity(0.0…)`）。
- 旧 compact `DatePicker` 只留作**布局占位**：`.labelsHidden().hidden().allowsHitTesting(false).accessibilityHidden(true)` —— 不可见（无鬼影）、不参与命中、不参与读屏；只为保住旧槽几何。
- **整块值槽的真实命中区**：在 `picker` 的 `ZStack` 上叠一层透明原生 `AppPlainButton(action: presentPicker) { Color.clear.frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle()) }`。`AppPlainButton` 是 `Button + .buttonStyle(.plain)`，由系统 Button 给点按/命中/无障碍；点槽**任意位置**（含右侧空白）→ `showPicker = true`。
- 选择器本体：`.popover(isPresented: $showPicker) { nativePickerPanel }`，面板内 **原生系统 `DatePicker`**：
  - `.date` / `.dateTime` → `.datePickerStyle(.graphical)`（系统日历，dateTime 同时有系统 Time 行）；
  - `.time` → `.datePickerStyle(.wheel)`（系统 PickerWheel，不自绘）；
  - `.presentationCompactAdaptation(.popover)` 让 iPhone 也用系统 popover；**`.frame(width: 356)`** —— 真机实测发现不加宽度时 popover 会被 anchor 的 ~155pt 宽度压缩，系统日历左右被裁（见修复过程）；356 在 iPhone 393/402 上都完整显示。
  - 选完 `selection` Binding 实时更新 → `formattedValue` / `.accessibilityValue` / 页面回显同步；点外部关闭。
- 无障碍：值槽外层 `.accessibilityLabel(label)` + `.accessibilityValue(formattedValue)` + `.isButton` 语义由原生 Button 提供；禁用态 `guard isEnabled` 不弹面板；不提供手打兜底（地址选择器同理）。
- 玻璃槽与 classic 槽共用同一 `presentPicker` / `nativePickerPopover`；玻璃槽整张卡片都是可点热区。

### 旧快照：只有鬼影去除的 8 张变化，已重录
旧 compact 占位改 `.hidden()` 后，旧基线里那层 2% 鬼影被去掉；**槽几何与文字位置逐像素边界不变**（AppDatePicker_default old/new bbox 都是 x19–338, y22–74）。受影响并重录的 8 张（均为 allowed 的 Tests/OnwayUIKitTests/__Snapshots__/）：
`AppDatePicker_default(_dark)`（5.95/5.96%）、`SendTimeContent_default(_dark)`（1.93/1.94%）、`TimeModeContent_default` / `TimeModeContent_dark`（1.93/1.94%）、`CarryOrderStep2Content_default(_dark)`（2.15/2.15%）。
容差未动（0.005）。其它旧基线 **0 改动**（首轮全量测试只有这 8 张红，其余全部通过）。

## 三、新玻璃基线（24 张 PNG + env.json，全部 0% 黄）

T858GlassControlsSnapshotTests 的 12 组 board（每组 light+dark）：
`AppButton_glass_board`（主/次/淡底/危险/文字/危险文字/禁用/加载无（见下）/Glass IconButton 4 个）、`AppPlainButton_glass_default`、`AppTextField_glass_default`（空占位/已填/错误/禁用）、`AppSegmentedControl_glass_default`（2/2/3 选项）、`AppToggle_glass_default`（开/关/禁用开/禁用关）、`AppDatePicker_glass_default`（日期时间/错误）、`AppChoiceGrid_glass_default`（含 StatusChip×6 + ServiceTypeBadge×3 的 chips 一览）、`StatusChip_glass_default`、`ServiceTypeBadge_glass_default`、`AppStepper_glass_default`（数量胶囊 + 金额卡内）、`AppParcelOptions_glass_default`（尺寸圆 chip / 重量胶囊 / 物品类型胶囊 / 数量胶囊）、`AppPicker_glass_default`。

- Python/Pillow 统计：除 `AppButton_glass_board` 曾含 `isLoading` 的 `ProgressView` 在 ImageRenderer 下变黄条占位 → **已从基线 board 移除 loading 样态**（组件 isLoading 行为仍保留，真机加载转圈；离屏不录假基线）。最终 24 张全部 **yellow = 0.000%**，颜色数 2400–8400。
- 设计板上的 SwiftUI 玻璃风格均实际验证：光斑画布、L1/L2 软玻璃、teal 选中、16/28 圆角、t13/t15/t17 字阶。

## 四、模拟器实测（T841 命中修复）

最终构建 `OnwayApp.debug.dylib` md5 `78f0147acbbe322c07eb96ef3436da96`，iPhone 17 Pro（`T858-verify`）/ iOS 26.0，`-uitest-autologin 1`（.mock 内存仓，不触达真实后端）。
**关键动作：点值槽右侧空白区（x=320,y=330），不是点文字** —— 证明「整行可点」，旧实现此位置无反应。

| 文件（docs/evidence/T858/） | 内容 |
|---|---|
| `01-carrier-time-step2-after-pick.png` | 最终构建 Carrier Step2「Time」干净页：改完 21 Dec 后槽显示 21 Dec 2026, 15:00（最终 popover 关闭后回显） |
| `02-native-date-picker-open.png` | Sender Step2「Schedule」初始 12 Dec 15:00：**点槽右侧空白** → 系统 graphical 日历完整弹出（December 2026，完整 7 列，Time 行 15:00，popover 无裁切） |
| `03-date-selected-22-dec.png` | 在系统日历选 22 Dec → 日格高亮 22，同时上层值槽立即回显 22 Dec 2026, 15:00 |
| `04-schedule-after-pick-22-dec.png` | 点外部关闭 popover → Schedule 页值槽显示 22 Dec 2026, 15:00（`Button label="Date" value="22 Dec 2026, 15:00"`，整行 302×36） |
| `05-native-time-wheel.png` | 点 popover 内 Time 行 → 原生 `PickerWheel`（15 o’clock / 00 minutes） |
| `06-carrier-time-picker-open.png` | Carrier Step2「Time」：点槽右侧空白 → 完整系统 graphical 日历（Date 12 Dec 2026, 15:00） |
| `07-carrier-date-selected-21-dec.png` | Carrier 在系统日历选 21 Dec → 值槽回显 21 Dec 2026, 15:00，日历 21 高亮 |

另在本次修法的前一轮构建（同一命中/弹窗代码，差异仅 popover 宽高修正）上验证了 Sender Window 模式：切到「Pickup window」后 Earliest（302×36，value 12 Dec 2026, 09:00）与 Latest（302×36，value 12 Dec 2026, 12:00）点槽右侧空白均弹出系统 popover（标题 Earliest / Latest，系统日历 09:00 / 12:00；AX 树确认，未单独截图）。
Sender exact 的 Date、window 的 Earliest/Latest 三处 + Carrier exact 的 Date 一处全部实测可弹、改值回显；Carrier window 共用同一 AppDatePicker 组件（源码同路径），本次未单独逐字段点。

## 五、自动化验证（真实输出）

```bash
cd mobile_app
swift build --scratch-path /tmp/t858          # Build complete!  exit 0
swift test  --scratch-path /tmp/t858          # exit 0，946 passed，0 failures
bash scripts/gate.sh                          # exit 0，全部门禁通过
```

`swift test --filter T858GlassControlsSnapshotTests` → 12 tests 0 failures；`--filter T858GlassIntegrityTests` → 5 tests 0 failures。
新增结构断言守住：所有 `glass:` 默认 false / glassLevel nil、所有玻璃分支使用 AppGlass* token + `.appGlassType` + AppGlyphView 桥、无裸 RGB、玻璃 Toggle 是自定义 ToggleStyle 非系统 switch、AppDatePicker 无 `opacity(0.0…)` / 有整块 AppPlainButton 命中 overlay + popover + 原生 graphical/wheel、12 组 glass 基线 light/dark 文件成对存在。

## 六、边界 / 备注

- 未改 T869（容器/导航）、T870（反馈/搜索）的任何文件；未改 Tokens（T857 的 AppGlass.swift / AppGlyph.swift 未动）；未改任何 OnwayUI 页面。
- 未动 `g14-known-violations.txt`；`gate.sh` 末段只提示 71 个 glass 新页面的既有 L10n key 尚未进基线（不失败），T858 未新增/删除任何 L10n key。
- `AppPicker` 是原生系统 `.menu` Picker；ImageRenderer 下 macOS 宿主按自身外观渲染灰控件（非黄条占位，0% 黄），真机为系统菜单样式。
- 不合并 PR、不自行 approve。
