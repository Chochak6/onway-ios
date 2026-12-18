# T784 · 首页五处修正 · 真机证据

设备：iPhone 17 Pro · iOS 26.0 · 402×874（模拟器 `F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8`）
语言：**简体中文**（用于核验「拼单 / 独享」文案）

## 1. `home-overview-zh.png` — 首页整体（中文）

一张图同时可见三处改动：
- 右侧**地图钮**：40pt 白色圆角方框（比改前 44pt 小一圈）
- **寄送方式**：`拼单` / **`独享`**（改前是「包车」）
- 中间**互换钮**：36pt 白圆完整显示，浮在两块灰 tile 之间的点线上
- 地址块：两块**独立**浅灰 tile（`AppColor.addressTileFill` #E9EBF1），中间是页面背景

## 2. `map-button-zoom.png` — 地图钮局部放大

- 外框 **40×40pt**、圆角 **13pt**、图标 **22×22pt** 居中、发丝边 `AppStroke.hairline`（未加粗）
- **像素实测：白框 114px**，@3x 即 **38.0pt**。

### 为什么量到 38pt 而不是 40pt（不是做错）
白色像素只统计到 `R,G,B > 250` 的**纯白**像素；40pt 方框的四角是 13pt 圆角，
圆角外沿是抗锯齿过渡色（非纯白），加上 1px 发丝描边占掉边缘一圈，
所以纯白区比几何尺寸小约 2pt（每边约 1pt）。
**几何尺寸由代码常量决定**：`AddressTileSpec.mapSize = 40`、`mapRadius = 13`、`mapIconSize = 22`，
对应设计稿 `.mapbtn{width:40px;height:40px;border-radius:13px}` + `.mapbtn svg{width:22px}`。

### 热区 44pt 的说明
视觉 40pt 小于无障碍最小触控目标 44pt，所以：
```swift
.contentShape(Rectangle().inset(by: -(AppTouchTarget.minimum - AddressTileSpec.mapSize) / 2))
```
**用 `contentShape` 把命中区向外扩 2pt（40 → 44）**，而不是再套一层 `.frame(44)`。
第一版套了 44 的 frame，结果 40pt 方框被居中裁掉一圈（白框只剩 20pt），已修。

## 3. `swap-button-zoom.png` — 互换钮局部放大

- 36pt 白圆**完整**，上下边缘都不被切、不被相邻 tile 遮挡
- 实现：`swapThread` 用 `.frame(height: 30)` 只定**布局占位**，36pt 圆用
  `.overlay(swapButton)` 脱离 30pt 约束自由溢出，再 `.zIndex(1)` 保证绘制在上下两块 tile 之上
  （对应设计稿 `.swap{position:absolute;top:50%;transform:translate(-50%,-50%);z-index:3}`）
- 点击区域仍是 36pt 圆（`.contentShape(Circle())`）

## 文案核验

| 键 | en | zh-Hans（改后） |
|---|---|---|
| `send.mode.pooled` | Pooled | 拼单（原本就正确，未动） |
| `send.mode.charter` | Charter（未动） | **独享**（改前「包车」） |

两处源都改了：`localization/Localizable.xcstrings` 与
`Sources/OnwayUIKit/Resources/zh-Hans.lproj/Localizable.strings`
（`L10n` 走 `Bundle.module` + `NSLocalizedString`，运行时实际读后者）。

> 注：`carry.capacity.*` 里的「面包车」是车型名（miniVan / van），与本卡无关，未改。
