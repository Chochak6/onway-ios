# T804 · 原生化重塑 ⑤ —— 19 处 onTapGesture 伪装按钮 → AppPlainButton（原生 Button）

模拟器：iPhone 17 Pro（`F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8`，iOS 26），本分支构建 `xcodebuild`，
zh-Hans，`-uitest-autologin 1`（`.mock` 内存仓储，不触达真实后端）。

## 做了什么

- 新增 `Sources/OnwayUIKit/Primitives/AppPlainButton.swift`：
  `AppPlainButton<Label: View>` = 原生 `Button(action:) { label }.buttonStyle(.plain)`。
  只给按钮语义，外观完全沿用调用方 label；无 `onTapGesture` / `DragGesture` / 手补 `accessibilityAddTraits`。
- 19 处页面层 `onTapGesture` 伪装按钮全部改走 `AppPlainButton`（11 个文件）：
  - `HomeContent.swift`：530 互换钮、616 地址行、891 保存路线、912 历史
  - `HomeView.swift`：匹配浮卡展开大卡 / 收起小窗（2 处）
  - `HomeAddressEditSheet.swift`：地址行、地图小钮（2 处）
  - `OrdersListView.swift`：订单卡整卡（1）
  - `OrderDetailView.swift`：致电文字动作（1）
  - `CarryHomeView.swift`：路线行、顺路任务卡、发布路线卡（3）
  - `CarryAvailableView.swift`：更换路线文字动作、任务卡整卡（2）
  - `CarryRouteView.swift`：地图图标键（1）
  - `OrderProgressView.swift`：拨打电话文字动作（1）
  - `MapPickerView.swift`：互换按钮（1）
  - `SendReviewView.swift`：备注 More/Less 展开（1）
- `g14-known-violations.txt`：删 19 条 T804 tap 行；同步 1 条漂移的 T802 control 行号（`HomeContent.swift:683 → :682`，只改行号）。
- 新原语快照：`AppPlainButton_default.png` / `AppPlainButton_default_dark.png` + env.json。
- 测试：新增 `Tests/OnwayUITests/T804AppPlainButtonTests.swift`（2 张基线 + 原语断言 + 页面层零 onTapGesture 断言 + 19 站点走 AppPlainButton 断言）；更新 `T770ReviewItemSubvalueTests` 两条按新实现。

## 回归捕获与修复（真机实测）

把展开匹配卡由 `onTapGesture` 换成原生 `AppPlainButton` 后，真机实测**左拖收窗失效**：
- 修前：从 (330,723) 左拖到 (50,723)，结果**进了匹配结果页、卡仍展开**（普通 `.gesture` 抢不过 Button 内部手势，被认成点按）。
- 修：`HomeView` 外层 `.gesture(matchCardDragGesture)` → `.highPriorityGesture(matchCardDragGesture)`
  （位移 ≥ 16pt 由拖动接管；小于阈值仍给 Button 轻点）。
- 修后真机复测：左拖 → 卡收起为左侧 60×60 小窗、不进匹配页；点小窗 → 展开回 365×95 大卡；点大卡 → 进匹配结果页。全部正常。

## 真机证据（逐张说明）

| 文件 | 场景 | 验证点 |
|---|---|---|
| `01-home-empty.png` | 首页空态 | 外观与改前一致（AppPlainButton 不改变 label 外观） |
| `02-contact-sheet-from-row.png` | 首页点 P 行 | `AppPlainButton(action: onTapRow)` 轻点仍打开寄件人信息抽屉 |
| `03-orders-cards-native.png` | 订单 Tab | 4 张订单卡元素为 `Button`，读屏标签为整卡合并文案（Status…、单号、货物…） |
| `04-order-detail-after-card-tap.png` | 点第一张订单卡 | 整卡 `AppPlainButton` 轻点进 GP-2614 详情 |
| `05-carry-home-native-buttons.png` | 首页「承运」段 | 发布路线卡 / 已保存路线 / 历史 / 路线行 / 顺路任务卡 均为原生 `Button`；内部「确认送达」AppButton 仍独立为 Button |
| `06-carry-available-native-buttons.png` | 点顺路任务卡 → 可接任务 | 整卡点击进可接任务页；「更换路线」文字钮为 `Button`；两张任务卡为 `Button` |
| `07-home-filled-after-swap.png` | 填 P/D 后点首页互换钮 | `AppPlainButton(action: onSwap)` 生效：P=Jalan Bellamy / D=Jalan Benteng 对调 |
| `08-review-more-native-button.png` | 提交流程到 Review 页 | 备注 >44 字符时 More/Less 为 `Button`（AppPlainButton）；点 More → `Button label="Less"` 且备注展开 |
| `09-home-match-card-expanded.png` | 提交后回首页（mock 成功） | 底部匹配浮卡展开态为 `Button`，标签「3 人可以接这单 · REQ-0001 · …」 |
| `10-home-match-card-collapsed-after-drag.png` | 左拖匹配卡后 | 收起为 60×60 小窗（元素 `Button at=20,711 size=60x60`），未进匹配页；点击可展开，再点可进匹配结果页 |

## 流程走查（模拟器实测，按序）

1. 全新安装 → 首页空态无回归（外观同前）。
2. 点 P 行 → 寄件人信息抽屉打开。
3. 地图按钮选 P=`Jalan Benteng`、D=`Jalan Bellamy`（单侧缺时 Next 禁用 + 提示行，T790 行为保持）。
4. 点首页互换钮 → P/D 对调；点「下一步」→ 包裹 B1（选 S / 1 kg）。
5. 备注 Sheet输入 >44 字符保存 → B1 备注显示 → 下一步 → B3 时间 → 继续 → Review。
6. Review：点 More → Less（展开）、点提交（mock 成功 `REQ-0001`）→ 回首页出现匹配浮卡。
7. 点展开浮卡 → 匹配结果页；返回 → 左拖浮卡 → 收起小窗；点小窗 → 展开；点大卡 → 匹配结果页。
8. 承运段：点顺路任务卡 → 可接任务页；点可接任务卡 → GP-2614 详情；返回后点「已保存路线」→ 已保存路线页。

## 自动验证

- `swift build` ✓
- `swift test` **888 tests / 0 failures**（Data 77 / Domain 118 / Integration 9 / UIKit 235 / UITests 449），0 快照失配；既有快照基线 **0 张修改**（像素零差异）。
- `python3 scripts/lint-g14-native-controls.py` ✓（12 control 均在白名单，tap=0）。
- `bash scripts/gate.sh` ✓ 全部门禁通过（含 G-14、G-16：AppPlainButton 有 2 张基线）。
- `docs/evidence/T804` 内全部为本次分支构建截图；`.dsh/evidence/T804` 保留原图。
