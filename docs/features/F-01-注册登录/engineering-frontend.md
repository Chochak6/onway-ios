# F-01 注册登录 · 前端工程文档

> 功能包编号：F-01
> 对应产品/功能文档：[product.md](product.md)、[function.md](function.md)
> 读者：移动端开发（Senior / Junior）
> 版本：v1.0 · 2026-12-08
> 框架：原生 Swift / SwiftUI，iOS 16+

---

## 1. 模块划分

| 文件 | 职责 | 谁负责 |
|---|---|---|
| `Domain/AuthRepository.swift` | 认证仓库协议（**已存在**） | Lead（已定） |
| `Domain/SessionState.swift` | 会话状态类型（**已存在**） | Lead（已定） |
| `Domain/FormState.swift` | 表单引擎（**已存在**） | Lead（已定） |
| `Domain/AuthValidation.swift` | 邮箱/密码校验纯函数 | **Junior 实现** |
| `Data/MockAuthRepository.swift` | Mock 实现（读 `assets/mock/auth/`） | **Junior 实现** |
| `Data/LiveAuthRepository.swift` | 真实实现（本期不启用） | 后期 |
| `Presentation/Auth/WelcomeView.swift` | 欢迎页 | **Junior 实现** |
| `Presentation/Auth/RegisterView.swift` | 注册页 | **Junior 实现** |
| `Presentation/Auth/LoginView.swift` | 登录页 | **Junior 实现** |
| `Presentation/Auth/AuthViewModel.swift` | 认证页状态容器 | **Senior 实现** |
| `Core/KeychainStore.swift` | token 安全存储 | **Senior 实现** |
| `Core/AuthInterceptor.swift` | 401 全局拦截 | **Senior 实现** |

## 2. 类型定义

### 2.1 已存在（不得修改）

```swift
// AuthRepository（Domain/Repositories.swift）
public protocol AuthRepository: Sendable {
    func register(_ draft: RegistrationDraft) async throws -> RegistrationResult
    func login(email: String, password: String) async throws -> LoginResult
}

// SessionState（Domain/AppError.swift）
public enum SessionState: Equatable, Sendable {
    case unauthenticated
    case authenticated(userId: UserId)
    case expired
}

// FormState（Domain/FormState.swift）
public struct FormState<Value: Equatable & Sendable>: Equatable, Sendable { ... }

// AppError（Domain/AppError.swift）
public enum AppError: Error, Equatable, Sendable {
    case validation([FieldError])
    case unauthenticated      // 401
    case forbidden            // 403
    case notFound             // 404
    case conflict(currentState: OrderStatus?)
    case dependencyUnavailable(retryable: Bool)
    case unexpected
}
```

### 2.2 需要新增（需 Lead 批准）

```swift
// Domain/AuthValidation.swift —— 纯函数，无依赖，极易单测
public enum AuthValidation {
    public static func validateEmail(_ email: String) -> FieldError?
    public static func validatePassword(_ password: String) -> FieldError?
    public static func validatePasswordConfirmation(
        _ password: String, _ confirmation: String
    ) -> FieldError?
    public static func validateDisplayName(_ name: String) -> FieldError?
}
```

**禁止**新增其他 public 类型。如需新增，先提给 Lead。

## 3. 状态管理

### 3.1 页面状态

用已有的 `Loadable<T>` 五态，不要自己定义：

```swift
@MainActor
final class AuthViewModel: ObservableObject {
    @Published private(set) var session: SessionState = .unauthenticated
    @Published private(set) var submission: FormSubmission = .idle
    @Published var registerForm: FormState<String>
    @Published var loginForm: FormState<String>
}
```

### 3.2 状态流转

```
idle → (用户点提交) → submitting
  ├─ 成功 → succeeded → 导航到 Send Tab
  ├─ 400 → failed(.validation) → 表单标红，值保留
  ├─ 409 → failed(.conflict) → 邮箱字段标红，值保留
  ├─ 401 → failed(.unauthenticated) → 顶部提示，值保留
  └─ 网络 → failed(.dependencyUnavailable) → 顶部提示，值保留
```

**关键**：`failed` 之后用户改任何字段 → 回到 `idle` 才能重提。这已由 `FormState.setValue` 自动处理。

## 4. 接口调用

| 操作 | 方法 + 路径 | 成功 | 失败处理 |
|---|---|---|---|
| 注册 | `POST /auth/register` | 201 → `RegistrationResult` | 400 逐字段 / 409 邮箱冲突 |
| 登录 | `POST /auth/login` | 200 → `LoginResult` | 400 格式 / 401 凭证错误 |

### 4.1 Mock 数据映射

| 场景 | Mock 文件 |
|---|---|
| 注册成功 | `assets/mock/auth/register_201.json` |
| 注册格式错 | `assets/mock/auth/register_400.json` |
| 注册邮箱重复 | `assets/mock/auth/register_409.json` |
| 登录成功 | `assets/mock/auth/login_200.json` |
| 登录格式错 | `assets/mock/auth/login_400.json` |
| 登录凭证错 | `assets/mock/auth/login_401.json` |

`MockAuthRepository` 按 `email` 是否已存在决定返回 201 还是 409，便于测两条路径。

## 5. 错误处理

**所有状态码判断必须走 `ErrorMapper`，不得在 View 里裸判。**

```swift
// 正确
catch let urlError as HTTPError {
    submission = .failed(ErrorMapper.map(statusCode: urlError.code))
}

// 禁止
if response.statusCode == 409 { ... }   // 门禁 G-05 会拦
```

### 5.1 错误到 UI 的映射

| AppError | UI 表现 |
|---|---|
| `.validation(errors)` | 对应字段行内标红 |
| `.conflict(currentState: nil)` | 邮箱字段标红 + 「该邮箱已注册」 |
| `.unauthenticated` | 顶部 banner「账号或密码错误」 |
| `.dependencyUnavailable` | 顶部 banner「网络连接失败，请重试」 |
| `.unexpected` | 顶部 banner「系统繁忙，请稍后重试」 |
| `.forbidden` | 不应出现（登录场景无权限概念） |

## 6. Mock 策略

```
开发期：MockAuthRepository（读 JSON）
  ↓ 后端就绪
切换：LiveAuthRepository（URLSession）
```

**切换点只有一个**：依赖注入处。UI 一行不用改。

```swift
// App 启动时按配置选择实现
let authRepo: AuthRepository = isUsingMock
    ? MockAuthRepository()
    : LiveAuthRepository(baseURL: ...)
```

## 7. 安全要求

| 要求 | 实现 |
|---|---|
| token 存 Keychain | `KeychainStore`，**绝不** UserDefaults |
| 明文密码不落盘 | 密码只在内存，提交后立即丢弃 |
| 不记录敏感日志 | 日志里 token 与密码一律 `***` |
| 401 全局处理 | `AuthInterceptor`，不各页各写 |

## 8. 测试计划

### 8.1 Unit Test（必须）

| 编号 | 测试对象 | 输入 | 预期 |
|---|---|---|---|
| UT-01 | `AuthValidation.validateEmail` | `"abc@"` | 返回 FieldError |
| UT-02 | `AuthValidation.validateEmail` | `"a@b.co"` | 返回 nil |
| UT-03 | `validatePasswordConfirmation` | 两次不同 | 返回 FieldError |
| UT-04 | `AuthValidation` 各函数 | 合法输入 | 全部返回 nil |
| UT-05 | `MockAuthRepository.register` | 已存在邮箱 | 抛 `.conflict` |
| UT-06 | `MockAuthRepository.register` | 新邮箱 | 返回 RegistrationResult |
| UT-07 | `MockAuthRepository.login` | 错密码 | 抛 `.unauthenticated` |
| UT-08 | `FormState.applyValidationErrors` | 400 错误 | **值保留**、字段标红 |
| UT-09 | `FormState.setValue` | 改字段 | 清该字段错误、回 idle |

### 8.2 Snapshot Test（必须，硬门禁）

| 编号 | 组件 | 状态 | 基线文件 |
|---|---|---|---|
| ST-01 | WelcomeView | 正常 | `welcome_default.png` |
| ST-02 | LoginView | 正常 | `login_default.png` |
| ST-03 | LoginView | loading | `login_loading.png` |
| ST-04 | LoginView | 错误（401） | `login_error_401.png` |
| ST-05 | RegisterView | 正常 | `register_default.png` |
| ST-06 | RegisterView | 字段错误 | `register_field_error.png` |
| ST-07 | RegisterView | loading | `register_loading.png` |
| ST-08 | LoginView | 深色模式 | `login_dark.png` |
| ST-09 | LoginView | AX3 大字号 | `login_ax3.png` |

**四态覆盖是底线**：每个有 UI 的组件必须覆盖 loading / empty / error / success。
本功能无空列表场景，故 empty 态为 N/A 并在测试文档标注。

**额外两条必须的快照验证**：
- ST-10：登录页**不出现**「忘记密码」（可用快照 + accessibility tree 检索）
- ST-11：个人中心**不出现**「修改密码」「编辑资料」

### 8.3 验收命令

```bash
cd mobile_app && ./scripts/test-domain.sh   # 全绿
cd mobile_app && ./scripts/gate.sh          # 门禁全过
```

## 9. 实现顺序（建议）

```
1. AuthValidation.swift + UT-01~04        ← 纯函数，最容易也最该先做
2. MockAuthRepository + UT-05~07          ← 依赖 mock JSON
3. KeychainStore（Senior）                 ← 安全相关，不能出错
4. AuthInterceptor（Senior）               ← 401 全局处理
5. AuthViewModel（Senior）                 ← 状态容器
6. WelcomeView / LoginView / RegisterView（Junior）
7. Snapshot 测试 ST-01~ST-11
```

**每一步都要先写测试再写实现**，不允许「先跑通再补测试」。

## 10. 不得做的事（门禁会拦）

| 禁止 | 门禁 |
|---|---|
| `as!` / `try!` / `unsafeBitCast` | G-01 |
| 裸判 `statusCode == 401` | G-05 |
| token 存 UserDefaults | 人工审 |
| 明文密码打日志 | 人工审 |
| 新增 public 类型未经批准 | 人工审 |
| 无对应测试的源文件 | G-08 |
| `XCTAssertTrue(true)` 空断言 | G-09 |
