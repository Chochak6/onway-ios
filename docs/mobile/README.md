# Onway 客户端 · 一页概览

> 原 `mobile/` 五份（架构方案、领域骨架、功能实现、验收流程）合并精简为此一份。**以源码为准**；骨架、历史决策查 git 历史。

## 1. 结构

Swift Package（`mobile_app/Package.swift`）+ Xcode App 工程（`mobile_app/OnwayApp/`）。

| 层 / Target | 职责 |
|---|---|
| `OnwayDomain` | 纯 Swift 领域类型与规则：订单状态机、四态 UI 状态、匹配结果联合类型、错误类型。**不得 import UI** |
| `OnwayData` | Repository 协议实现：Live（HTTP）+ Mock（本地样例）；认证、路线、请求 |
| `OnwayUIKit` | 设计系统：`Tokens/`（8 个：AppColor / AppTypography / AppSpacing / AppIcon / AppHaptic / AppShadow / AppGlass / AppGlyph）、`Primitives/`（33）、`Components/`（11，含 AppGlassTabBar）。现行页面走玻璃体系 `AppGlass*`（`glass: true` 档），旧实色 token 并存 |
| `OnwayUI` | 页面与流程：`Auth/` `Home/` `Send/` `Carry/` `Orders/` `History/` `SavedRoutes/` `Profile/` `Map/` `Protocols/` |
| `OnwayApp` | App 入口：`MainTabView`（Home / Orders / Me 三个 Tab）、路由宿主与依赖装配 |
| `PreviewRenderer` | 设计稿渲染工具（独立可执行目标） |
| 测试 | `OnwayDomainTests`、`OnwayDataTests`、`OnwayUIKitTests`、`OnwayIntegrationTests`、`OnwayUITests`（含快照） |

依赖方向：`OnwayUI → OnwayUIKit / OnwayDomain`，`OnwayData → OnwayDomain`，`OnwayApp → 全部`。

## 2. 领域规则（详见 `docs/product/PRODUCT.md` §6）

- 状态只有六值：`PENDING / ACCEPTED / PICKED_UP / IN_TRANSIT / DELIVERED / CANCELLED`；`DELIVERED`、`CANCELLED` 是终态。
- `hasCandidates` 是 `PENDING` 上的派生标志（不是第 7 个状态）；候选（Candidate）与订单（Order）是两个类型。
- 承运方接受后不能取消；寄件方在 `PENDING` / `ACCEPTED` 可取消（不可撤销，走原因确认）。
- UI 四态是底线：空 / 加载 / 错误 / 有数据；错误分「路由失败」「无匹配」——不合并成一个「暂无」。

## 3. 页面与流程

- **入口**：A1 欢迎 → A2 注册 / A3 登录 → 主 Tab（Home / Orders / Me）。邮箱 + 密码，校验失败行内报错；注册成功自动登录。
- **寄件（Sender）三步**：Step 1 包裹与车辆 → Step 2 时间 → Step 3 核对与提交。提交后进入匹配候选；订单进入「进行中」。
- **承运（Carrier）四步**：Step 1 运力（Capacity）→ Step 2 时间（Time）→ Step 3 联系信息（Contact details）→ Step 4 核对（Review）并发布路线。均走 `SendGlassScreen` + `AppGlassPageHeader`（`AppStepBar(glass: true)`，第 4 步用内联头）。发布后回首页，顶部显示悬浮匹配卡（「正在匹配订单」）。
- **其他**：订单列表（Active / Completed 分段）、订单详情（状态头 + 四里程碑 + 路线/货物/承运人/价格 + 时间线/取消）、进行中履约（只给一个「下一步」）、可接任务与任务详情（含「已被接走 409」分支）、订单历史、已保存路线、我的（账号与登出）、地图选点（定位是主功能，可手输/搜索兜底，单字段选点）。
- **首页**：`HomeView` 的 `NavigationStack(path:)` 是路由宿主；**草稿放在栈宿主（HomeView）的 `@State` 或路由关联值里**，不放子页面 `@Observable`。

## 4. 验收（三层，按成本从低到高）

```bash
cd mobile_app
bash scripts/gate.sh          # ① 静态门禁：必须 exit 0（规则见 docs/SOP.md §3）
swift test                    # ② 单测 + 快照测试：必须 0 失败
./scripts/capture.sh ...      # ③ 模拟器截图走查（改了 UI 时）
```

- 快照：`Tests/**/__Snapshots__/` 逐张核对；改了版式要同批重录并说明差分来源。
- 加载 → 有数据的布局稳定性有专门测试（`testLoadingKeepsLowerPageLayoutStable`）：骨架必须与真实态用**同一份视图** `.redacted`，不要另画占位层。
- 本期多处数据是 Mock 样例（见 `OnwayData`），不是 bug；后端接上后换 Live 实现。
- 已知限制（本期无接口，界面不画入口）：无找回/修改密码、无编辑资料、无刷新 token、无实名认证、无在线支付（全程线下现金）。

## 5. 想改某一步，先看这张表

| 要改什么 | 去哪 |
|---|---|
| 颜色 / 字阶 / 圆角 / 间距 | `OnwayUIKit/Tokens/`（改 token 不改页面） |
| 某个通用控件 | `OnwayUIKit/Primitives/` 或 `Components/` |
| 某一步表单 | `OnwayUI/Send/*View.swift` 或 `OnwayUI/Carry/CarryOrder*` |
| 首页进行中 / 悬浮卡 | `OnwayUI/Home/HomeContent.swift` / `HomeView.swift` |
| 状态机 / 枚举 | `OnwayDomain/`（先改测试） |
| 路由去向 | `OnwayUI/Home/HomeRoute.swift` + `HomeView.swift` 的 `navigationDestination` |
