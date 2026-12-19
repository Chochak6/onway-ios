# T859 认证三页玻璃化 — 验证与证据

分支 `feat/T859`（起点 `origin/onway-ios` @ `96e99ed`）· 2026-12-20

设计对照：`docs/design/new design/redesign-2026-12-19/pages/01-auth-welcome-{light,dark}.png`、`02-auth-register-*`、`03-auth-login-*`。只用 OnwayUIKit 已有的 T857/T858/T869 玻璃原语，不改文案/字段/校验/交互契约，不碰 Localizable、 `OnwayApp` 与 `OnwayUIKit`。

## 1. 模拟器证据（真实截屏）

设备：iPhone 17 Pro 模拟器 `87B08E65-9BFB-444A-9671-FF0DFEEDB2F2`，iOS 27.0，402×874pt @3x（1206×2622 PNG），zh-Hans。构建：`xcodebuild -project OnwayApp/OnwayApp.xcodeproj -scheme OnwayApp -destination 'platform=iOS Simulator,id=87B08E65…' -derivedDataPath /tmp/onway-T859-dd build` → `BUILD SUCCEEDED`。安装后 `simctl launch com.onway.app`（无测试启动参数），用 AXe 按无障碍坐标点击真实控件进入注册/登录；深浅用 `xcrun simctl ui <udid> appearance dark|light` 切换后截屏。

| 文件 | 页面 / 外观 | 看什么 |
|---|---|---|
| [01-welcome-light.png](01-welcome-light.png) | 欢迎 · 浅 | 全屏薄薄荷/淡蓝玻璃画布；左对齐 96pt 圆角玻璃图标托（teal `AppGlyphView(.box)`，不换图）；Onway `t40` 粗 ink；t15 ink2 标语；底部玻璃主胶囊（btnBg/btnInk，50pt 胶囊）+ teal 文字链；隐私说明 ink2 |
| [01-welcome-dark.png](01-welcome-dark.png) | 欢迎 · 深 | 同一批动态 token 自动切深：墨绿画布 + 柔光；glassStrong 图标托；近白 ink；浅薄荷底深字主按钮；teal2 文字链 |
| [02-register-light.png](02-register-light.png) | 注册 · 浅 | 大标题「创建账号」t40/ink；四个独立玻璃输入槽（label t13 ink2 在槽上方、radius16、48 高、白玻璃底 + placeholder ink3），顺序仍为 邮箱→密码→确认密码→显示名（Owner 既定顺序，**未按设计改成显示名在前**）；底部玻璃主胶囊 + 下方「已有账号? 登录」文字链 |
| [02-register-dark.png](02-register-dark.png) | 注册 · 深 | 深色同版式：墨绿玻璃槽带 innerHighlight 描边；ink 近白标题；浅薄荷主按钮 |
| [03-login-light.png](03-login-light.png) | 登录 · 浅 | 大标题「欢迎回来」+ 既有副标；邮箱/密码两个玻璃槽（槽上方 label）；底部玻璃主胶囊 + 「还没有 Onway 账号? 创建账号」文字链；**没有找回密码入口**（契约禁止） |
| [03-login-dark.png](03-login-dark.png) | 登录 · 深 | 深色同版式；全屏玻璃画布连续铺到屏幕物理底（含 footer 下方与 home indicator 区） |
| [04-register-focus-ring-light.png](04-register-focus-ring-light.png) | 注册 · 聚焦态（浅） | 原生 `AppTextField(glass: true)` 聚焦：teal 3pt 外环 + 柔光，槽内光标可见 —— 证明玻璃槽的聚焦反馈/可点性正常（其后的 AXe 注入文本未进入自绘可见层，不当作应用缺陷，也未用于任何基线） |

无底部色带的说明：T859 起初在 `AppScreen` 上叠画布，模拟器实测渐变得在 footer 上方被 ScrollView 视口裁断；故新增 Auth 专用玻璃外壳 `AuthGlassScreen`（见 §2），画布铺在 ScrollView 自身上，截屏已确认从状态栏到屏幕底连续。

## 2. 改动清单（均在 allowed 内）

- `mobile_app/Sources/OnwayUI/Auth/AuthGlassScreen.swift`（新增，internal）：Auth 专用玻璃页壳。背景 `AppGlassCanvas()` 铺满整屏、隐藏系统导航栏（`.toolbar(.hidden, for: .navigationBar)`，iOS 条件编译）；滚动口径沿用 AppScreen（隐藏指示条、`scrollDismissesKeyboard(.interactively)`、`scrollBounceBehavior(.basedOnSize)`）；footer 走 `safeAreaInset(edge: .bottom)`，键盘避让逐条沿用 T840/AppScreen（键盘弹起时 footer 视觉钉回物理屏底、根不 ignoresSafeArea(.keyboard)）。不新建通用组件体系，待未来 OnwayUIKit 收口；`AppScreen.swift` / 其它页面 0 改动。
- `A1WelcomeView.swift`：`AuthBrandHeader` 玻璃重做（96pt glassStrong 圆角托 + `t40`/700 ink + `t15` ink2 左对齐；`AppGlyphView(.box)`）；`A1WelcomeContent` 品牌区贴顶、Spacer 撑开操作区在底；主按钮 `AppButton(style:.primary, glass:true)`；次级入口 `AppButton(style:.text, height:44, glass:true)`；隐私行 `AppGlyphView(.lock)` + `t13` ink2；外壳切 `AuthGlassScreen`。
- `LoginContent.swift`：去掉旧 `AuthBrandHeader + CardContainer + AppFormRow + bareInput`；改为大标题 `LoginCopy.title`（`auth.login.title`）+ `LoginCopy.subtitle`（`auth.login.subtitle`，两个既有 catalog key，按新设计重新上屏，`LoginCopy.allStrings` 仍 7 条不变）→ 两个 `AppTextField(glass:true)`（`.plain` / `.secure`，行内错误仍走同一 `emailError`/`passwordError` 与 `serverErrorText` 优先级）→ 整页失败仍 `CardContainer(padding:.compact, glass:.glass)` + `AppGlyphView(.warning)` + danger ink；`onCreateAccount` 入口移到外壳 footer。
- `LoginView.swift`：`AppScreen` → `AuthGlassScreen`；主按钮加 `glass: true`；新设计位置的 footer 文字链（prompt `t13` ink2 + `AppPlainButton` 包 teal `t15/600` 动作）；保留 `.onChange(of: viewModel.phase)` 成功回调、`submit()` 调用与所有 viewModel 逻辑。
- `RegisterContent.swift`：大标题复用既有 `RegisterCopy.submitTitle`（`auth.register.submitTitle`，未加 key）；表单改四个 `AppTextField(glass:true)`（`.secure` ×2），顺序保持 Email→Password→Confirm→Display name；`showsEmailImmutableNote` 判定与 `text(for:)`、`clearAttemptFlag` Binding 原样保留，提示行玻璃化（`AppGlyphView(.info)`，只在合法邮箱后显示）；phase 卡（accountCreated / failure / 409 的登录入口）改 `CardContainer(glass: .glass)` + `AppGlyphView(.check/.warning)` + `AppButton(.secondary, glass:true)`，全部 copy 字符串与分支条件不变。
- `RegisterView.swift`：`AppScreen` → `AuthGlassScreen`；移除内容流顶部的旧 `AuthBrandHeader`（标题已在 RegisterContent 内）；footer 主按钮加 `glass: true`、下方账号存在提示 + `AppPlainButton` 登录链；`.onChange` 成功回调与 `submit()` 不变。
- 未改：`AuthState.swift`、`AuthValidation.swift`、`AuthViewModel.swift`、`FieldErrorText.swift`、`LoginFormState.swift`、`LoginStep.swift`、`LoginStepView.swift`、`RegisterFormState.swift`、`Localizable.strings`、`OnwayApp/*`、`OnwayUIKit/*`。

### 与设计图的已知差异（均为契约/边界所限，不是漏做）

1. **返回圆钮**：设计 02/03 页顶左有返回钮；产品路径 `OnwayApp/AuthFlowRoot` 的 `.register`/`.login` 构造没有 `onBack` 回调（`A1WelcomeView`/`LoginView`/`RegisterView` 入参均无），且 OnwayApp 不在 allowed，不能加死钮；故未画。同理欢迎页设计里的 96pt 托 + 大字/说明已做，但大标题用现有品牌字 `Onway`（既有 `app.name`），不做设计稿的中文 slogan 改写（文案不改）。
2. **登录「忘记密码?」**：本 App 契约没有凭据找回入口（`AuthValidationTests.testLoginPageHasNoCredentialRecoveryEntry` 连源码注释都扫禁词），未加。
3. **登录副标**：用既有 `auth.login.subtitle`（“用注册时的邮箱登录。”），不是设计稿里另写的副标（不新增 L10n key）。
4. **注册大标题/副标**：标题复用既有「创建账号」键（catalog 无独立 title 键）；设计稿的「先认识一下你」副标无既有 key，未加 → 只上大标题。
5. **注册字段顺序**：保持 Owner 2026-12-09 修订的 邮箱→密码→确认密码→显示名（设计图显示名在首）；法与校验、`showsEmailImmutableNote` 条件保持不变。
6. 设计里输入框下的常驻规则说明/邮箱不可改常驻说明：本 App 合规口径是密码规则只在错误态显示、邮箱不可改提示只在合法邮箱后显示 —— 沿用现行为，未常驻化（`AuthValidationTests.testPasswordRuleHintIsNotPersistent` 等守此契约）。
7. 深色/浅色共用一套 token，无第二套样式；返回键、导航栏隐藏走系统语义（玻璃页由内容大标题承担页头）。

## 3. 快照基线（G-16）

舞台改为与 AppScreen 同口径的玻璃页：整屏 `AppGlassCanvas` + 左右 20pt 页边距；宽 358→393，页面高度按设计比例 852；`AuthBrandHeader` 240。正常模式全量已通过（除下面既有 flake）。

| 基线 | 尺寸 | 逐张说明 |
|---|---|---|
| `A1WelcomeContent_default.png` | 393×852 浅 | 玻璃画布全屏；左对齐图标托/Onway t40/tagline t15 ink2；底部深色玻璃主胶囊 + teal 文字链 + 锁图标隐私行；**重录** |
| `A1WelcomeContent_default_dark.png` | 393×852 深 | 同一版式深色：墨绿画布柔光、glassStrong 托、近白字、浅薄荷主按钮、teal2 链接；**重录** |
| `AuthBrandHeader_default.png` | 393×240 浅 | 新左对齐品牌头：96pt glassStrong/28 圆角托 + teal `AppGlyphView(.box)` + `Onway` t40/700 ink + tagline t15 ink2；**重录** |
| `AuthBrandHeader_default_dark.png` | 393×240 深 | 深色同组件：暗底玻璃托、teal2 图标/浅字；**重录** |
| `LoginContent_default.png` | 393×852 浅 | `Welcome back` t40 ink + 既有副标 + 两个带上方 t13 label 的玻璃槽（预填邮箱态同旧构造器）；**重录** |
| `LoginContent_default_dark.png` | 393×852 深 | 深色登录：墨绿玻璃槽、近白标题、ink2 label；**重录** |
| `RegisterContent_default.png` | 393×852 浅 | `Create account` t40 + 四个 label 在上方的玻璃槽（Email/Password/Confirm/Display name 顺序不变）；**重录** |
| `RegisterContent_default_dark.png` | 393×852 深 | 深色注册同版式；**重录** |

未新增 public View、无新增基线名；`LoginStepContent_email/password`（旧两步登录，非产品路径、未改一行）基线**未动**（更新模式误重编码的 PNG 已还原并用正常模式复验通过）。`RegisterViewSnapshotTests` 可构造性、`A1WelcomeStructureTests` / `AuthValidationTests` 的源码级结构断言保留并按下表同步。

### 断言同步（逐条理由，不放宽）

- `A1WelcomeStructureTests`
  - `style: .secondary` → `style: .text` + 新增 `glass: true` 断言：新设计 01 次级入口是主按钮下 teal 文字链（仍是 `AppButton`，今为 `.text`+glass），且文件仍 `lines.filter{AppButton(}.count == 2`、`.primary` 仍在。
  - `AppIcon.Cargo.box` / `AppIcon.Field.lock` → `AppGlyphView(.box` / `AppGlyphView(.lock`：T857 语义图标层，仍是同一 SF Symbols（`.box`→shippingbox、`.lock`→lock.shield），未换图；仍禁止裸 `systemName: "`。
  - snapshot `stage`/尺寸：改玻璃舞台（`AppGlassCanvas` 背底+20pt 边距）与 393×852；原断言（内容/外壳拆分、外壳无 footer/scrolls 等参数、actions wired 两个回调、L10n 无硬编码）全部原样保留。
- `PageSnapshotTests`：仅舞台（AppGlassCanvas + 20 边距）与尺寸（宽 393；brand 240；login/register 852）随新基线调整，测试方法名/基线名/深浅双拍不变。
- `AuthValidationTests.testPagesUseOnlyUIKitComponents`：required 列表里 `AppScreen(` → `AuthGlassScreen(`（T859 玻璃页壳，仅 Auth 模块内；仍要求 `AppTextField`、`AppButton(`、`CardContainer(` 且禁裸控件/裸色/裸字体正则原样）；裸 `Button(` 正则改为 `(?<!App)(?<!Plain)Button\(` —— T804 的 OnwayUIKit 原生内容按钮 `AppPlainButton` 被旧负向前瞻误伤，同一白名单精神，真正裸 `Button(` 仍被挡。
  - 其余 32 条 AuthValidation 测试（Login 无找回入口、文案快照、注册 409/不可变邮箱、顺序、密码 hint 不常驻等）**未改一字**，全通过。

## 4. 命令验证

```
cd mobile_app
swift build                         # Build complete
swift test --filter "A1…|PageSnapshotTests|AuthValidationTests|LoginStep…|RegisterViewSnapshotTests"  # 62 tests, 0 failures（先 UPDATE_SNAPSHOTS=1 重录，后正常模式复验）
swift test --skip "testBannerGlass" # 978 tests passed, 0 failed, exit 0
swift test                          # 978 passed / 1 failed：唯一失败为下述既有 T870 flake
bash scripts/gate.sh                # 当前 exit 1：仅 G-16 列 A1WelcomeView/LoginView/RegisterView 缺基线（新 GlassScreen 壳尚未被 gate 识别；T889 正在修 gate 认 *GlassScreen）
```

### 已知的既有失败 / 待办（均非 T859 引入，不越界）

- **T870 banner 快照 flake（卡 T890 跟进）**：`OnwayUIKitTests.T870GlassFeedbackSearchSnapshotTests.testBannerGlass` 在**整模块全量**跑时 `AppBanner_glass_default` 差异 0.0700 > 0.005，差异集中中文副行「今天 14:30 出发 · Perodua Bezza」；单跑或仅 `T869|T870` 过滤跑 33 passed / 0 failed。已在**干净 `origin/onway-ios` `96e99ed`** 临时 worktree 复现出同款 0.0700 差异（全量 978 passed / 1 failed），Lead 已确认是既有问题并开 T890；T859 未改 T870 测试/基线（也未改 AppBanner）。
- **gate G-16 对 `*GlassScreen` 壳的识别（T889 跟进）**：T859 把 Auth 三页外壳换成 Auth 目录内的 `AuthGlassScreen` 后，三个 public 壳 View（`A1WelcomeView`/`LoginView`/`RegisterView`）不再直接调 `AppScreen(` → 当前 gate 的 shell 豁免规则把它们当普通 View、报 0 基线。Lead 已确认 T889 正在让 `gate.sh` 认 `*GlassScreen` 壳；T889 合并后本分支会 rebase/merge 最新主干并复跑 `bash scripts/gate.sh`（应 exit 0）再 `wf submit` 开 PR。T859 没有为绕过门禁私自新增三张无意义基线。

## 5. 交互/文案不变核对

- 文案：全部沿用既有 `LoginCopy` / `RegisterCopy` / `A1WelcomeCopy` / `AuthBrandHeader` 的 copy 取值（新增使用的 `LoginCopy.title/subtitle` 是既有 catalog key，未纳入 `allStrings`，`testLoginCopySnapshot` 的 7 条计数与 `testRegisterCopySnapshot` 的 16 条计数原样通过）。无新增 L10n key、无硬编码中文进 Sources。
- 字段/校验/错误：LoginContent 仍从 `form.emailError`/`passwordError` 与 `serverFieldErrors` 取值（同一 `serverErrorText(for:)` 优先级），Binding setter 仍 `form.clearAttemptFlag()`；Register 仍 `text(for:)` + `inlineError(field:local:)` + `showsEmailImmutableNote` 仅在合法邮箱后显示；`AuthViewModel` 的登录/注册/自动登录/409 逻辑零改。
- 交互：主按钮仍 `submit()`、登录成功 `.onChange(of: viewModel.phase)` 才 `onAuthenticated()`、注册 409 卡仍有 `onSignIn()`、footer 的登录/注册文字链仍走原 `onSignIn`/`onCreateAccount` 闭包；`AuthGlassScreen` 沿用 AppScreen 的 ScrollView 键盘/dismiss 口径与 T840 footer 键盘位移；表单行内错误/整页错误入口都保留（`failureSection` 仍在、`phaseSection` 仍在）。欢迎页两个动作仍分别调 `onCreateAccount()`/`onSignIn()`。
