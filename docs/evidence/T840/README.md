# T840 · 修 AppScreen 键盘避让根因（Step1 自定义容量 / Sender B1 聚焦框被键盘遮挡）

- 分支 `feat/T840`（起点 `origin/onway-ios` @ `bb4cbec`，含 T837）
- 环境：iPhone 17 Pro 模拟器 `F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8` / zh-Hans / `.mock` / `-uitest-autologin 1`（登录页复核不带 autologin、重装清登录态）
- 结论：根因已修在 `Sources/OnwayUIKit/Primitives/AppScreen.swift` 一处，页面层零 hack、无 L10n 改动、既有快照基线 0 改动；`swift test` **907 passed / 0 failed**（原 901 + 6 新单测），`gate.sh` exit 0；真机实测 Step1 自定义容量、Sender B1 自定义重量、LoginView 聚焦字段/行内错误均在键盘上方可见，footer 不上浮。

## 根因（修复前）

旧 `AppScreen.body` 修饰链末尾对整页根挂 `.ignoresSafeArea(.keyboard, edges: .bottom)`（在 `safeAreaInset(edge: .bottom) { footerBar }` 之后）：

```
ScrollView { stack } … .background { AppBackdrop().ignoresSafeArea() }
  .safeAreaInset(edge: .bottom, spacing: 0) { if hasFooter { footerBar } }
  .ignoresSafeArea(.keyboard, edges: .bottom)   // ← 旧根修饰：整页无视键盘安全区
```

→ 键盘弹起时 ScrollView 的视口不缩（frame 不变），系统自动「把聚焦框滚进可视区」不触发；只要聚焦字段原本在键盘顶以下就永久被盖。Step1 自定义容量实测输入框 y≈658、行内错误/件数/备注/底栏都在键盘顶 y556 以下被盖（`00-before-step1-keyboard-cover.png`，来源 `~/.dsh/evidence/T834/09-step1-custom-keyboard.png`，与 T834 同版 AppScreen；T837 未动 AppScreen/Step1）。Sender B1 同根。

## 方案选择与理由（方向 A 的落地版）

**保留根尊重键盘（去根 `.ignoresSafeArea(.keyboard)`）**：ScrollView 收到键盘安全区 → 视口缩到键盘顶、系统自动上滚聚焦框（不再手算 inset / 不 `scrollTo`，这是方向 B 不推荐的部分）。

**footer 必须不随键盘上浮（T640/T655）**，且仍要给 ScrollView 留足底部缓冲让行内错误/下一字段也出现在键盘上方。模拟器上逐步实证的三种写法：

| 尝试 | 结果（实测坐标） | 判定 |
|---|---|---|
| A1：根去 ignores，仅 footerBar 自己 `.ignoresSafeArea(.keyboard)`（仍在 `safeAreaInset` 内） | ScrollView 自动滚成功：输入框 y436、错误 y475、件数 y525 都在键盘顶 y556 上；**但 footer 仍被顶到 y470–543**（浮在错误/件数上方，半透明按钮压字） | 失败：T640/T655 被破坏 |
| A2：键盘可见时把 footer 从 `safeAreaInset` 移到屏底 `ZStack` 分支并给 footer `.ignoresSafeArea(.keyboard)` | footer 仍被顶在键盘顶 y470（子层 ignoresSafeArea 无法超出父安全区）；且 ScrollView 失去 footer inset 缓冲，系统只把输入框底滚到 y555，**行内错误 y572 落键盘下不可见** | 失败：错误不可见、footer 仍上浮 |
| **A3（采用）**：根尊重键盘；footer **始终留在** `safeAreaInset(edge:.bottom)`（内容避让 T747 + 键盘态提供缓冲）；键盘可见时给 footer 加 `.offset(y: footerKeyboardOffset)` 把它**视觉移回物理屏底** | Step1：输入框 y436–457、错误 y475–489、件数 y525 均可见；footer 按钮 y754–804 / hint y812–827（= 键盘收起时原位），在键盘 `inputView y556–874` 后面，不在键盘上方 | 通过 |

A3 的偏移只改视觉绘制（`offset` 不改布局/不改 `safeAreaInset` inset），因此：
- ScrollView 仍由系统原生缩视口+自动滚动；且 footer 的 inset 高度保留，自动滚动会多让出这段高度 → 聚焦框下方的行内错误/后续字段也在键盘上方（A1/A2 的关键差别）。
- footer 视觉被送回原物理底（窗口底 − 底部安全区），被键盘盖住、不上浮（T640/T655）；键盘收起 offset = 0，位置/像素与改动前一致。
- 不改 T749 的窗口层 `keyboardDismissOnOutsideTap`（RootView）、不改 `.scrollDismissesKeyboard(.interactively)`、不改顶部安全区/大标题（T522）、不改 footer 透明悬浮样式（T635）。

### 位移计算（纯函数，可单测）

`AppScreen.footerKeyboardOffset(keyboardFrameInWindow:windowBounds:windowBottomSafeArea:)`：

- 仅处理**底部停靠、横跨整窗**的系统键盘：`keyboardFrame.width >= windowBounds.width - 1`；浮动/拆分（宽度更小）返回 0，不位移。
- `overlap = max(0, windowBounds.maxY - keyboardFrame.minY)`（键盘从屏底盖住的高度，含候选栏/听写栏）。
- `offset = overlap > windowBottomSafeArea ? overlap - windowBottomSafeArea : 0`。
- 例（模拟器 402×874、home indicator 34）：英语键盘 top=556（overlap 318）→ offset 284，footer 从键盘顶 556 回到原底 840；中文候选栏键盘 top=529（overlap 345）→ offset 311；键盘隐藏/离屏 → 0。
- 窗口：`keyWindow` 的 `bounds`/`safeAreaInsets.bottom`；通知只做量测（`keyboardWillShow` / `keyboardWillChangeFrame` 更新、`keyboardWillHide` 归 0），动画时长取 `keyboardAnimationDurationUserInfoKey` 用 `.easeOut` 跟随；不修改 ScrollView inset、不滚动、无页面层代码。
- iOS only（`#if os(iOS)`）；macOS/`ImageRenderer` 离屏无键盘 → `footerKeyboardOffset == 0`，布局与基线不变。

## 改动文件（全部在 T840 allowed 内）

| 文件 | 改动 |
|---|---|
| `mobile_app/Sources/OnwayUIKit/Primitives/AppScreen.swift` | 删除根 `.ignoresSafeArea(.keyboard, edges: .bottom)`；新增 `@State footerKeyboardOffset: CGFloat = 0`、`body` 在 `safeAreaInset` footerBar 上 `.offset(y:)` 并监听 3 个键盘通知；新增 `static func footerKeyboardOffset`、`keyboardAnimationDuration`、`updateFooterKeyboardOffset`、`resetFooterKeyboardOffset`；更新文件头/`init` footer 文档/`AppFooterBar` 文档中过时的「底栏被顶到键盘上方」口径。**仅此一个生产源文件** |
| `mobile_app/Tests/OnwayUIKitTests/AppScreenKeyboardOffsetTests.swift`（新） | 6 个纯函数单测：标准键盘 284、带候选栏 311、底部离屏 0、浮动/拆分不位移 0、overlap≤底部安全区 0、无底部安全区设备整 overlap 位移 |
| `mobile_app/Tests/OnwayUITests/SendParcelStructureTests.swift` | `testAppScreenFooterReservesContentSpace`：删掉要求源码含根 `.ignoresSafeArea(.keyboard` 的旧断言（那条断言钉的正是 bug 根因）；改为（过滤注释后）断言 AppScreen **不得**再对根挂 `.ignoresSafeArea(.keyboard`，且 footer 必带 `.offset(y: footerKeyboardOffset)`；保留 `safeAreaInset(.bottom)`、禁止 overlay 挂 footer、禁止 AppScreen overlay 挂收集器为原样 |
| `.team/evidence/t165-keyboard-matrix.md` | 两行 `待修` → `已修复` 并写 before/after 证据路径：寄件 B1（T163）、Carrier 下单 Step 1 运力（T832/T163/T840）；已 grep 无其他数据行 `待修`（仅图例说明） |
| `docs/evidence/T840/` | 本 README + 5 张截图 |

**未改**：L10n/`.strings`、`SendParcelView`/`CarryOrderStep1View`/`LoginView` 等页面代码、RootView/T749 收集器、其他 Primitives、快照基线文件、`g14-known-violations.txt`。既有快照基线 **0 改动**（键盘收起 offset=0，ImageRenderer 不含键盘；`swift test` 全快照比对通过）。

## 模拟器实测（zh-Hans `.mock`，坐标单位 pt）

| 场景 | 实测结果 | 截图 |
|---|---|---|
| Step1 修复前 | 聚焦自定义容量、键盘顶 y556 弹起：输入框 y≈658、行内错误、件数/备注/底栏全被盖；无自动上滚 | `00-before-step1-keyboard-cover.png` |
| Step1 修复后（自定义容量） | 键盘 `inputView` y556–874；聚焦输入框 **y436–457**（含边框完整可见）；输入 `abc` 后红字错误「容量必须大于 0」**y475–489** 可见；**件数**标签 y525、减/加按钮 y513–557 在键盘上方；`备注` y581 在键盘下方可先滚/收起键盘后操作。footer「下一步」**y754–804** + hint y812–827（与收起时原位完全一致），被键盘盖住、**没有**出现在键盘上方 | `01-after-step1-custom-keyboard-visible.png` |
| Step1 可操作性 + footer 检查 | 点键盘上方「件数 +」（屏幕点 180,535）：计数 `1 → 2`（T749 规则同时把键盘收起），**键盘收起后 footer 立即回原位** y754–804 可见可点；无跳变/残留偏移 | `02-footer-restored-after-dismiss.png` |
| Sender B1 修复后（自定义重量） | 寄件首页地图钮选起终点 → 下一步进入「包裹」B1；点重量「自定义」出现内联输入框，聚焦并输入 `abc`：键盘顶 y556；输入框 **y460–482** 聚焦可编辑、红框错误「请输入有效内容。」**y502–516** 与提示行 y525 可见；数量/备注在键盘下方（y572/y623），可下滑收起键盘后操作；footer「下一步」仍在原位 **y778–828**，被键盘盖住、未上浮 | `03-sender-b1-custom-weight-keyboard.png` |
| LoginView 抽查（其它 AppScreen 页面） | 重装不带 autologin → 欢迎页→「我已经有账号了」→ 登录页；聚焦邮箱输入 `ab` 后软件键盘可见（`inputView` y529–874）：邮箱 y288 聚焦、行内错误 y337、密码框 y393 都在键盘上方；footer「登录」仍 **y778–828** 原位，在键盘后未上浮 | `04-login-keyboard-visible.png` |

**边界/说明**：
- 纯 UI 测试不可控模拟器键盘动画时序：登录页首次点聚焦时键盘尚未呈现（辅助树键盘节点在屏外），重新聚焦并键入 `ab` 后软件键盘正常弹出并完成上述验证；截图 `04` 为键盘可见终态。这与 AppScreen 改动无关，如实记录。
- 未修改 `AppNoteSheet` 备注抽屉（T832 已有正常证据 `t832/note-sheet-keyboard.png`）；未在实体 iPhone 跑（模拟器 iPhone 17 Pro / iOS 26）。iPad 浮动/拆分键盘由纯函数返回 0（不位移 footer），未在 iPad 实测。
- 未测试硬件键盘；offset 仅在系统键盘通知给出底部停靠 frame 时生效。
- 未改 SwiftUI 自动滚动策略/不做额外 scrollTo；系统只保证聚焦框本身可见；行内错误能同时可见依赖保留的 footer `safeAreaInset` 底部缓冲（实测 3 类字段均满足）。

## 验证命令与结果

- `swift build` → Build complete（exit 0）
- `swift test` → **907 passed / 0 failed**（基线 901 + 新增 `AppScreenKeyboardOffsetTests` 6 条全过；`SendParcelStructureTests.testAppScreenFooterReservesContentSpace` 过；全量快照比对通过）
- `bash scripts/gate.sh` → **exit 0 全部门禁通过**（G-22 矩阵覆盖通过：含输入框页面均已登记；G-14 命中均在白名单不变）
- `git diff --check` → 通过；改动全部在 T840 allowed 内（含 Lead 批准追加的 `.team/evidence/t165-keyboard-matrix.md`）

## 截图索引

- `00-before-step1-keyboard-cover.png`：修复前 Step1 自定义容量键盘遮挡（T834 真机实测）
- `01-after-step1-custom-keyboard-visible.png`：修复后 Step1 输入 `abc`，输入框/行内错误/件数可见，footer 不在键盘上方
- `02-footer-restored-after-dismiss.png`：点「件数 +」后计数 2、键盘收起、footer 回原位
- `03-sender-b1-custom-weight-keyboard.png`：Sender B1 自定义重量输入 `abc`，输入框/行内错误可见，footer 不上浮
- `04-login-keyboard-visible.png`：LoginView 邮箱输入 `ab`，错误/密码可见，登录按钮在键盘后原位
