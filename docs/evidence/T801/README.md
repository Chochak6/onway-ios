# T801 · 裸原生控件 → 现成 UIKit 原语（5 处）· 证据

设备：iPhone 17 模拟器 · iOS 26.0（UDID `B636A314-0B70-42BE-88F1-CA37E1750BE4`）
构建：本分支 `fix/T801`（`OnwayApp.debug.dylib` md5 `344653d940b53e415d65e18a56c1300e`，构建时 05:13 合并主干 `0142bda` 后的源码）
语言：英文（模拟器默认）

## 文件

| 文件 | 说明 |
|---|---|
| `ios-b3-appdatepicker.png` | B3 Schedule（exact 模式）：`AppDatePicker(mode: .dateTime)` 渲染出 `Date` 标签 + 描边框 + `12 Dec 2026, 15:00` |
| `ios-b3-appdatepicker-zoom.png` | 同图值区域 2× 放大：可见一个原语的已知瑕疵（见下） |
| `ios-b3-window-two-pickers.png` | B3 window 模式：Earliest / Latest 两个 AppDatePicker 都渲染正常 |
| `ios-carry-time-appdatepicker.png` | Carry 时间步（step 4/5，复用 `TimeModeContent`）：Departure / Arrival 两个 AppDatePicker |
| `ios-c3-apptoggle.png` | C3 限制页：5 个限制 `AppToggle` + 1 个拼单 `AppToggle`，全部是系统 switch 外观 |
| `ios-c3-apptoggle-toggled.png` | 点 `Small cargo` 后：开关变绿（on），`Selected` 计数 0 → 1 |

## 改了什么（5 处）

| 文件:行 | 改前 | 改后 |
|---|---|---|
| `Send/SendTimeView.swift:246` | 裸 `DatePicker("")` 包在 `AppFormRow` 里 | `AppDatePicker(label: SendTimeCopy.dateLabel, selection: $draft.exact, mode: .dateTime)` |
| `Send/SendTimeView.swift:258` | 同上（earliest） | `AppDatePicker(…earliest…, mode: .dateTime)` |
| `Send/SendTimeView.swift:274` | 同上（latest）+ `AppFormRow(errorMessage: blocker)` | `AppDatePicker(…latest…, mode: .dateTime, errorMessage: blocker)` |
| `Carry/CarryRestrictionsView.swift:525` | 裸 `Toggle(isOn:) { Text(...) }` + 手写 `.tint/.disabled/.accessibilityLabel` | `AppToggle(label:isOn:isEnabled:)` |
| `Carry/CarryRestrictionsView.swift:566` | 裸 `Toggle(isOn:) { Text(...) }` | `AppToggle(label:isOn:)` |

**能力对应**：
- `AppDatePicker` 的 `mode: .dateTime` 内部 `displayedComponents = [.date, .hourAndMinute]`，与原来裸 `DatePicker(displayedComponents: [.date, .hourAndMinute])` 等价；`errorMessage` 参数接管了原来 `AppFormRow` 的错误位；`range` 原代码未传、现在也不传（语义不变）。
- `AppToggle` 的 `isEnabled` 接管原来 `.disabled(!enabled)`；`label` 接管原来 `Text(...)` + `.accessibilityLabel(...)`（不再需要手写，因为 `AppToggle` 的 `Text(label)` 本身就是无障碍标签）。
- 删掉了 `AppFormRow` 外层（它自带 label，`AppDatePicker` 也自带 label，留着会「Date」重复两次 —— 我试过，是真的会）。同理删掉了手写的 `.tint(AppColor.primary)`（`AppToggle` 内部已 `.tint`）、`.foregroundStyle`（`AppToggle` 的 `labelText` 已按 `isEnabled` 设色）。

## 快照变化（8 张，全部重录）

| 快照 | 差异率 | 原因 |
|---|---|---|
| `SendTimeContent_default` | 18.24% | B3 exact：DatePicker 黄条占位 → AppDatePicker 的 `Date` 标签+描述边框+值文字 |
| `SendTimeContent_default_dark` | 18.30% | 同上（深色） |
| `TimeModeContent_default` | 18.24% | 同一 `TimeModeContent` 的 send role |
| `TimeModeContent_dark` | 18.50% | 同上（carry role / dark） |
| `CarryTimeContent_default` | 31.80% | C1 时间步复用 `TimeModeContent(role: .carry)`，两张卡 × 各 2 行 → 高度变化更大 |
| `CarryTimeContent_dark` | 31.95% | 同上（深色） |
| `CarryRestrictionsContent_default` | 40.77% | C3：6 个裸 Toggle 的真实 checkbox → 系统 switch（`AppToggle` 内部 `.toggleStyle(.switch)`），**ImageRenderer 下系统 switch 渲染为黄条占位**（与 `AppToggle_on.png` 既有基线同型） |
| `CarryRestrictionsContent_default_dark` | 41.14% | 同上（深色） |

**没有放宽任何断言**：容差仍是仓库默认 `0.005`；只是把 8 张基线重录成新外观。**除这 8 张外零改动**（`git status` 里只有这 8 张 PNG）。

## ⚠️ 发现的原语瑕疵（不改原语，报给 Lead 另开卡）

`AppDatePicker` 把系统 `DatePicker` 以 `.opacity(0.02)` 叠在自绘 `Text(formattedValue)` 上（`AppDatePicker.swift:123`）。
在真机/模拟器上那 2% 是**看得见的淡影**：`ios-b3-appdatepicker-zoom.png` 里 `12 Dec 2026, 15:00` 后面能看到淡出的 `5:00` 重影。

- 我**没有改原语**（本卡边界：不改 `OnwayUIKit/`）。
- 这是 `AppDatePicker` 的**首次生产使用**（此前全库 `Sources/` 只有 Previews 与 Snapshot 测试用它），所以这个瑕疵在页面上是第一次暴露。
- 建议另开卡处理：去掉 opacity 叠层，或把系统控件改成仅命中测试层。

## 验证

```bash
cd mobile_app && swift build          # exit 0
swift test                            # 873 tests, 0 failures (434 + 235 + 9 + 118 + 77)
bash scripts/gate.sh                  # ✓ 全部门禁通过
```

源码核实：

```
grep -n "DatePicker(" Sources/OnwayUI/Send/SendTimeView.swift   → 只剩 AppDatePicker( 3 处
grep -n "Toggle("     Sources/OnwayUI/Carry/CarryRestrictionsView.swift → 只剩 AppToggle( 2 处
```
