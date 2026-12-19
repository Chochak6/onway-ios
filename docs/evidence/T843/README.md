# T843 · Carrier「正在匹配订单」浮卡点击无反应 → 点整卡进匹配列表

设备：iPhone 17 Pro 模拟器（专用 `T843-verify`，UDID `ECE151BE-BC7F-431D-BC98-D8E844CAE480`，iOS 26.0）
构建：本分支 `feat/T843`（基线 `bb4cbec`），`xcodebuild` Debug-iphonesimulator，`OnwayApp.debug.dylib` md5 `6592aab579c36feb5469cc6fa754b8bf`
语言：模拟器默认 English（地图地址含中文路名）

## 改了什么

| 文件 | 改动 |
|---|---|
| `mobile_app/Sources/OnwayUI/Carry/CarryMatchingCard.swift` | 新增 `onTap: () -> Void = {}` 构造参数并持有；`body` 改为 `AppPlainButton(action: onTap) { cardContent }`，把原 `HStack`/padding/背景/描边/阴影原样挪进 `cardContent`；读屏 `accessibilityLabel` 提到外层按钮并保留原「标题, 两行摘要」句式；`.contentShape(Rectangle())` 让整卡区域可命中 |
| `mobile_app/Sources/OnwayUI/Home/HomeView.swift` | footer 的浮卡从 `CarryMatchingCard(draft: carryOrderDraft)` 改为 `CarryMatchingCard(draft: carryOrderDraft, onTap: { path.append(.carryAvailable) })` |
| `mobile_app/Tests/OnwayUITests/CarryOrderFlowTests.swift` | 更新既有结构断言；新增 3 条测试：卡片由 `AppPlainButton(action: onTap)` 包住/无裸 `Button(`/无 `onTapGesture`/保留 a11y label；`onTap` 闭包持有且可触发一次（默认也是空闭包）；HomeView 把 `onTap` 接到 `.carryAvailable`，既有「更换路线」`segmentState = .carry + path.removeAll()` 不变 |

- 用的都是仓库现成原语（`OnwayUIKit/Primitives/AppPlainButton.swift` = 原生 `Button(action:) { label }.buttonStyle(.plain)`），未改 `OnwayUIKit/` 原语，未新增白名单条目。
- 原有 `CarryMatchingCard_default(_dark)` 两张快照在定向 `swift test` 中通过（参数默认值不变，外观 0 漂移）。

## 模拟器实测（按真实用户路径）

1. 启动 App → 登录 → 首页顶部切到「Carry」段（承运主页，起点/终点为空，Next 禁用）。
2. 点「Choose origin」→ 允许定位 → 在地图点选落 pin（Colonial Walk, 吉隆坡）→ Confirm → 回首页起点已填。
3. 点「Choose destination」→ 在地图另一处点选落 pin（Victoria Institution, 吉隆坡）→ Confirm → Next 启用。
4. 点「Next」→ Step 1 of 3 Capacity：选 Medium + Four-wheel + 20 kg → Next。
5. Step 2 of 3 Time：默认 Departure appointment（12 Dec 2026, 15:00）→ Continue。
6. Review：看到两端地址 / Four-wheel · Medium / 20 kg / No restrictions / Departure 15:00 / RM 20 → 点「Publish route」。
7. **发布成功回承运首页**，Tab bar 上方出现浮卡「Matching orders」（路线 Colonial Walk → Victoria Institution，摘要「Departs 12 Dec at 15:00 · Four-wheel · 20 kg」）。元素树里浮卡已从 StaticText 变为 **Button**（`label="Matching orders, Colonial Walk, … → Victoria Institution, …, Departs 12 Dec at 15:00 · Four-wheel · 20 kg"`）。
8. **点整卡**（(201, 736)）→ push 进「Available jobs」页：标题「Available jobs / Available along this route today」、路线头 Pavilion KL → Mid Valley、「Change route」、两条顺路任务（Small parcel · Express RM 18.00；Documents · Same day RM 12.00）、底部 Tab bar 仍在。
9. **点左上角返回** → 回到承运首页，顶部仍是 Carry 段、两端地址保留、浮卡「Matching orders」仍在 Tab bar 上方。

## 截图

| 文件 | 内容 |
|---|---|
| `01-matching-card-after-publish.png` | ① Publish route 后回首页：Carry 段 + 起点/终点已填 + 浮卡「Matching orders」在 Tab bar 上方（完整路线/摘要文案 + 右侧 chevron） |
| `02-available-jobs-after-tap.png` | ② 点浮卡后进入「Available jobs」匹配列表页：路线头 + Change route + 两条顺路任务 |
| `03-back-to-home-with-card.png` | ③ 点左上返回后回到承运首页：状态保留、浮卡仍在 |

截图采集：`xcrun simctl io ECE151BE-BC7F-431D-BC98-D8E844CAE480 screenshot …`。

## 自动化验证

```bash
cd mobile_app
swift build --scratch-path /tmp/t843      # Build complete!
swift test  --scratch-path /tmp/t843      # 904 tests passed, 0 failures, exit 0
bash scripts/gate.sh                      # 全部门禁通过, exit 0
```

定向跑 `--filter "CarryOrderFlow"`：30 tests, 0 failures；含 `CarryOrderFlowSnapshotTests.testMatchingCardDefault/Dark`（0 漂移）与新增 `testCarryMatchingCardIsNativePlainButton`、`testCarryMatchingCardForwardsOnTap`、`testHomeViewMatchingCardTapOpensCarryAvailable`。
