# DesignPreview — iOS 26 Liquid Glass 设计预览

设计交付物在这里不是「设计稿」，而是**可运行的 SwiftUI 代码 + 模拟器真实截图**。

原因：Liquid Glass 的光学特性（背景模糊、边缘高光、折射、实时背景采样）**无法用静态图模拟**，也无法用 `ImageRenderer` 出图——它走 CPU 离屏路径，玻璃层会整个消失，只剩背景。只有真实 SwiftUI 跑在模拟器上才准确。

---

## 快速开始

```bash
cd mobile_app/DesignPreview

# 一次性导出全部截图（浅色 + 深色，共 14 张）
./capture.sh both

# 只出浅色
./capture.sh light
```

截图输出到 `docs/design/glass-shots/`。脚本会自动完成构建 → 安装 → 逐屏启动 → 截图 → 切换深色 → 再来一轮。

**前置条件**：Xcode 27+、iOS 26 运行时、`iPhone 17 Pro` 模拟器。

---

## 工程结构

```
mobile_app/DesignPreview/
├── DesignPreview.xcodeproj/          # 手写 pbxproj，无外部依赖
├── capture.sh                        # 批量截图脚本
└── DesignPreview/
    ├── DesignPreviewApp.swift        # 入口 + launch argument 路由
    ├── Gallery/
    │   ├── GalleryScreen.swift       # 组件画廊（全部原生控件总览）
    │   └── GlassBackdrop.swift       # 玻璃可采样背景（关键）
    └── Screens/
        ├── LoginScreen.swift         # 登录（结构照 p111）
        ├── SendRequestScreen.swift   # 寄件表单（结构照 p113）
        ├── MatchingResultsScreen.swift # 匹配结果（结构照 p119）
        ├── OrderListScreen.swift     # 订单列表（结构照 p122/p133）
        ├── EmptyStatesScreen.swift   # 空态三态对照
        └── FormComponentsScreen.swift# 表单控件全集
```

---

## 一条关键约束：玻璃必须有可采样的背景

这是踩过的坑，写在这里防止重复。

**问题**：第一版所有页面都在纯白 / `.regularMaterial` 底上放 `.glassEffect()`，截图出来玻璃**完全看不出玻璃感**——就是一块白圆角矩形。

**原因**：Liquid Glass 通过实时采样背景内容产生模糊与色散。背景是均匀纯色时，没有可采样的色差，玻璃退化成半透明纯色块。

**做法**：`GlassBackdrop.swift` 提供一层系统色构成的柔和渐变（三个大半径 blur 光斑），深浅色自适应，**不使用 hex**。

**另外**：`Form` / `List` 自带的 `.grouped` 背景会盖住这层渐变，必须加 `.scrollContentBackground(.hidden)`，否则玻璃采样不到东西。

---

## 与用户要求的对应

| 用户要求 | 落实情况 |
|---|---|
| iOS 26 玻璃效果 | `.glassEffect(.regular/.clear)` + `GlassEffectContainer`，真实渲染 |
| 苹果原生组件 | 全部系统控件：`NavigationStack` / `TabView` / `List(.insetGrouped)` / `Form` / `Section` / `TextField` / `SecureField` / `Picker` / `Toggle` / `DatePicker` / `Slider` / `ContentUnavailableView` / `.searchable` / `.refreshable` |
| 玻璃按钮 | `.buttonStyle(.glass)` 与 `.glassProminent` |
| 不自绘控件 | 零自绘按钮、零自绘输入框、零自绘开关、零自绘导航栏 |
| 无硬编码色值与字号 | 零 hex、零 `Font.system(size:)`；全部系统语义色与语义字号 |
| iOS 26 部署目标 | `IPHONEOS_DEPLOYMENT_TARGET = 26.0` |

---

## 已知限制：为什么用 `.constant()` 而不是 `@State`

当前构建沙箱内，SwiftUI 的 `@State` 宏（`SwiftUIMacros.StateMacro`）无法运行——`swift-plugin-server` 被沙箱阻断，返回 malformed response。

**这不是代码问题**：同样的 `@State` 在参考工程里也编译失败，而不含 `@State` 的工程能通过。

**处理**：设计预览统一用 `.constant(...)` 绑定。静态预览本来就不需要真实交互状态，输入框里的值、开关的开合、选中的车型都只需要展示「填好之后长什么样」。

**将来**：真实实现（`OnwayUI`）在正常 Xcode 环境里用 `@State` / `@Observable` 即可，不受此限制。

---

## 截图清单

| 文件 | 内容 |
|---|---|
| `01-gallery-overview` | 组件画廊：玻璃卡片、Glass 按钮、原生控件、Form、状态胶囊、空态 |
| `02-login` | 登录页 |
| `03-send-request` | 寄件请求表单（含车辆规格玻璃卡、P/D 地址行） |
| `04-matching-results` | 匹配结果（含候选卡、匹配度胶囊、底部操作） |
| `05-order-list` | 订单列表（含 6 值状态胶囊、`New matches` 派生标记） |
| `06-empty-states` | 空态三态：无数据 / 无匹配 / 路线失败（三者视觉不同） |
| `07-form-components` | 表单控件全集 |

带 `-dark` 后缀的是深色版本，共 14 张。

---

## 设计约束（来自已裁定文档，改代码前先读）

| 约束 | 出处 |
|---|---|
| 状态只有 6 值 `PENDING / ACCEPTED / PICKED_UP / IN_TRANSIT / DELIVERED / CANCELLED` | W4 裁定 |
| `Matched` 不是状态，是派生标志 `hasCandidates` | W4 裁定 |
| 无支付流程（无钱包、无付款按钮；金额只作 `Suggested price` + 现金到付） | W1 §5 |
| 无实时车辆追踪（不做移动游标、不做秒级 ETA） | W1 §5 |
| 一个问题两种工作流，不做角色切换器 | W1 §3 |
| 空态「无匹配」与「路线失败」必须是两种视觉 | DESIGN-BRIEF §7.1 |
| 承运方无取消入口（含置灰、长按、左滑） | W4 §3.5 |

---

## 重跑截图

```bash
# 如果模拟器没启动
xcrun simctl boot "iPhone 17 Pro"

# 全量重出
./capture.sh both

# 只验某一屏（手动）
xcrun simctl launch <UDID> com.onway.designpreview --screen match
sleep 3
xcrun simctl io <UDID> screenshot out.png
```

`--screen` 可取：`login` / `send` / `match` / `orders` / `empty` / `form`。不带参数进 Tab 主界面。
