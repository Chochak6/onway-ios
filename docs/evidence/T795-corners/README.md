# T795 · 圆角统一为 Apple 原生连续圆角 · 证据

## 文件

| 文件 | 说明 |
|---|---|
| `before-inset-20.png` | 改动前 `AppInsetGroupedSection` 基线（圆角 `AppRadius.md` = 10pt，`.continuous`） |
| `after-inset-24.png` | 改动后同一组件（圆角 `AppRadius.card` = 24pt，`.continuous`） |
| `ios-home-cards.png` | 真机 iPhone 17 Pro · iOS 26 · 402×874：首页两块地址 tile 与「Send as」分段的连续大弧 |

## 改了什么

| 项 | 改动 |
|---|---|
| `AppRadius.card` | 20 → **24** |
| `AppRadius.sheet` | **新增 36**（Apple Maps iOS 26 浮层抽屉实测约 37pt，取 36 对齐 4pt 网格） |
| `AppInsetGrouped` 外壳 | `AppRadius.md`(10) → **`AppRadius.card`(24)** + `.continuous` |
| `AppSheet` 抽屉圆角 | 硬编码 28 → **`.presentationCornerRadius(AppRadius.sheet)`** |
| `AppSheet` grabber | 手绘 `Capsule` 36×5 → **系统 `.presentationDragIndicator(.visible)`** |
| `AppSheet` header | 手搓 28pt 圆形 `xmark` → **原生 `NavigationStack` + `.toolbar`（`.cancellationAction`）** |
| 6 处漏 `style: .continuous` | 补齐（`CarryRestrictionsView` ×2、`OrderProgressView` ×1、`PreviewRenderer` ×3） |
| `SendReviewView` | 删掉本地 `cardRadius = 16`，改 `AppRadius.card` |
| 5 处裸 `.sheet` | 挂 `.presentationCornerRadius(AppRadius.sheet)`（CarryRoute ×2、SendPlace ×2、OrdersList ×1） |

**按用户要求不造自定义包装 API**：没有 `appSheetCorners()` 这类扩展，一律直接写原生修饰符 + 数值 token。

## 门禁
`CornerRadiusConsistencyTests`（3 条）：
1. `Sources/` 每处 `RoundedRectangle(cornerRadius:` 必须带 `style: .continuous`
2. 不得出现硬编码 `.presentationCornerRadius(<数字>)`（必须 `AppRadius.sheet`）
3. token 位阶：`sheet(36) > card(24) > button/input(14) > md(10) > sm(8)`

## 快照
重录 19 张（均因圆角数值变化，逐张有因）：
`AppInsetGroupedSection/Row ×4`、`CardContainer_standard(_dark)`、`Composition_orderCard(_dark)`、
`CandidateCard_default_dark`、`OrderCard_sender_delivered_dark`、`VehicleSpecCard_* ×6`、
`CarryHomeContent_default(_dark)`、`LoadingIndicator_skeleton`。
其余基线零变化。
