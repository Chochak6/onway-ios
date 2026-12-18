# T785 · 删掉 Review 页的「Step 3 of 3」副标题

## 用户原话

> 这个 step 提示就不要了 没必要留着

## 改了什么

`SendReviewView.swift` 的 `AppScreen(subtitle:)` 从 `SendReviewCopy.subtitle`（值 `Step 3 of 3`）改为 `nil`。

**步骤进度已由顶部 Route Thread 的三个圆点 + 标签（Parcel / Schedule / Review）表达**，再用一行文字重复一遍是冗余，且占掉一行高度。

## 保留了什么

`routeThread` 的 `.accessibilityLabel` 仍保留完整语义：
```
Step 3 of 3 · Parcel → Schedule → Review
```
读屏用户不受影响，只是视觉上不再显示这行字。

## 效果

| | 改前 | 改后 |
|---|---|---|
| 顶部 | `Review`（标题）+ `Step 3 of 3`（副标题）+ Route Thread | `Review`（标题）+ Route Thread |
| 首屏 | 副标题占一行 | 省出一行高度，卡片区更宽松 |

截图：`review-no-step-subtitle.png`（iPhone 17 Pro 模拟器 · iOS 26.0 · 402×874，`titleDisplayMode: .inline`）

## 验证

- `swift build` ✓
- `swift test` 77 suites / 0 failures
- `scripts/gate.sh` ✓ 全部门禁通过
- 快照基线零失配（该副标题在 `AppScreen` 层，不在 `SendReviewContent` 快照范围内）
