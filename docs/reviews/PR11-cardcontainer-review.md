# PR #11 评审记录

- **评审人**：Senior 移动端开发 1 @ `bot_mxdg5ce1cl6ex`（同组评审）
- **日期**：2026-12-08
- **结论**：**需要修改**（3 条文案/一行级，非架构问题）

## 逐项判断

### ① CardContainer 的 iOS 26 守卫

**回退分支视觉：能看，但偏平。** 现有 macOS 快照用的就是这段 material 代码，是它的真实观感（`CandidateCard_default.png`）：浅灰圆角块，**没有玻璃的边缘高光**，浅色下几乎和 `surface` 白卡分不出来。

**写法：建议保留 `#if os(iOS)`，不要简化。** 实测 `glassEffect` 在 macOS 26 SDK 里**也存在**（按 macOS 编译报的是 `only available in macOS 26.0 or newer`，不是符号不存在），所以技术上确实能合并成 `#available(iOS 26.0, macOS 26.0, *)`。

**但合并会让 macOS 26 的 CI 宿主渲染真玻璃**，81 张基线在 CI 升级 macOS 那天整批变红，而且看起来像「代码改了」，实际是宿主变了。现在的 `#else` 把 macOS 永久钉在 material，基线不随宿主漂移——**这才是 `#if os(iOS)` 现在的真正价值，注释里没写**。

**同类隐患：没有第二个，但根因还在。** 全仓 `#if os(` 只有 4 处（AppScreen / AppTextField / AppPicker / CardContainer），`#available` 只有 1 处。逐个核过另外 3 处的 API（`navigationBarTitleDisplayMode`、`.topBarLeading`、`keyboardType(.decimalPad)`、`pickerStyle(.navigationLink)`），都是 iOS 17 及以前就有的。但 CI 仍只编 macOS，下一个 iOS-only API 还会漏。

### ② pbxproj

| 项 | 判断 |
|---|---|
| `objectVersion = 56` | 可用。Xcode 14 的兼容版本，Xcode 27.2 正常读写 |
| `relativePath = ..` | 安全。`cd /tmp` 用绝对路径构建仍解析到本地包 |
| 长期维护 | 单 target 269 行可以手写。出现第二个 target 时再上 XcodeGen / Tuist |

### ③ 依赖（完全验证通过）

| 检查 | 结果 |
|---|---|
| pbxproj 链接的 product | 只有 `OnwayUI in Frameworks` |
| `.app` 里找 XCTest / SnapshotSupport | `find` 无结果 |
| `otool -L` | 只有系统框架，无 XCTest |
| `nm -u` 的 XCTest 未定义符号 | **0** |
| `nm` 的 `SnapshotHarness` 符号 | **0** |

### ④ 其它问题

| 级别 | 问题 |
|---|---|
| 阻塞合并 | **部署目标 26.0 与 PR 论证自相矛盾**——PR 说「为保留 iOS 17–25 用户」，但 App 的 `MinimumOSVersion = 26.0`。实测按 17.0 编也能 `BUILD SUCCEEDED`，26.0 不是技术必需 |
| 建议下轮 | `docs/TEAM-ROLES.md` / `.github/PULL_REQUEST_TEMPLATE.md` 两处未在「边界自检」里申报 |
| **TestFlight 前必须** | **`AuthRepositoryMock` 进了生产包**：`Sources/OnwayData/` 是生产 target，App 二进制里有 **207 个** `AuthRepositoryMock` 符号 + 硬编码假账号 `siti.aminah@example.com`。当前 App 唯一认证路径就是它 → **任意邮箱都能注册成功** |
| 建议下轮 | 未提交 shared scheme。`xcodebuild -list` 列出的 scheme 是 Xcode 自动生成的 |
| 建议下轮 | 隐式传递依赖：App 只链接 `OnwayUI` 却 import 其他四层 |
| 无所谓 | `onAuthenticated: {}` 空闭包——符合「只做外壳」范围，但要写明成功路径是断的 |

## approve 条件

1. 部署目标与论证二选一，且 PR 正文写实
2. 边界自检补上两处文档文件
3. 给 `#if os(iOS)` 加注释，说明它把 macOS 快照宿主钉在 material

## 评审人自陈不确定的部分

- 本机没有 iOS 17–25 运行时，material 回退在**真 iOS** 上的观感看不到。用 macOS 快照作近似，但 macOS 的 material 渲染 ≠ iOS 的
- 玻璃在真机上的观感只有模拟器截图
- 没点过任何交互（Sign in 跳转、输入、按钮响应）——那是 T50 的范围
- `Assets.xcassets` 只有一个空 `Contents.json`，没有 AppIcon；`ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME` 指向不存在的资源但构建 0 warning
