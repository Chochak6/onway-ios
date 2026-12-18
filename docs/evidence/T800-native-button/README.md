# T800 · AppButton 换原生 Button 底座 · 证据

## 文件
| 文件 | 说明 |
|---|---|
| `ios-home-button.png` | 真机 iPhone 17 Pro · iOS 26 · 402×874：首页按钮（Next 灰态、Send as 分段）外观未变 |
| `AppButton_primary_after.png` | `AppButton_primary` 基线（像素与改前**完全一致**，无需重录） |

## 改了什么
`AppButton` 的触控与无障碍底座换成**原生 `Button` + `ButtonStyle`**：
- 删 `.simultaneousGesture(DragGesture(minimumDistance: 0))` 手写点击判定
- 删 `@State isPressed`；按下反馈（scale 0.97 / opacity 0.85）改由原生 `ButtonStyle.Configuration.isPressed`
- 禁用走原生 `.disabled(!effectivelyEnabled)`
- 无障碍 trait（isButton）由系统 Button 自动给，不再手写 `.accessibilityAddTraits(.isButton)` / `.allowsHitTesting(...)`
- 只保留文案层无障碍：`accessibilityLabel`（加载态/正常态）、`accessibilityHint`（加载提示）
- 外观（Capsule、各 style 配色、isLoading 转圈、尺寸档位）**不变**

## 验证
- `AppButton_*` 9 张快照**逐张通过、像素零差异**（无需重录）—— 原生 Button 在 ImageRenderer 下正常出图
- `swift test` **870/0**；`gate.sh` ✓
- 源码（剥注释）`DragGesture` / `simultaneousGesture` / `@State isPressed` 全 0
- 新增 `AppButtonNativeBaseTests`（3 条门禁）锁住「原生 Button + ButtonStyle + 无 DragGesture」
