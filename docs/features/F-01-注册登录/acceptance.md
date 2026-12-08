# F-01 注册登录 · 验收记录

> 功能包编号：F-01
> 版本：v1.0 · 2026-12-08
> 状态：**需求文档完成（含衍生分析），实现未启动**

---

## 1. 七类文档清单

| # | 文档 | 状态 | 行数 | 负责人 |
|---|---|---|---|---|
| 0 | [derived-cases.md](derived-cases.md) 衍生场景分析 | ✅ 完成 | ~230 | Lead |
| 1 | [product.md](product.md) 产品文档 | ✅ 完成 | ~150 | 产品经理 |
| 2 | [function.md](function.md) 功能文档 | ✅ 完成 | ~180 | 产品 + 交互 |
| 3 | [engineering-frontend.md](engineering-frontend.md) 前端工程文档 | ✅ 完成 | ~290 | Lead 移动端 |
| 4 | [engineering-backend.md](engineering-backend.md) 后端工程文档 | ✅ 完成 | 508 | Lead 后端 |
| 8 | [decisions.md](decisions.md) Lead 决策记录 | ✅ 完成 | ~170 | Lead |
| 5 | [test-frontend.md](test-frontend.md) 前端测试文档 | ✅ 完成 | ~190 | 测试工程师 1/3 |
| 6 | [test-backend.md](test-backend.md) 后端测试文档 | ✅ 完成 | ~150 | 测试工程师 2 |
| 7 | acceptance.md 验收记录 | ✅ 本文件 | — | Lead 测试 |

## 2. 各阶段门禁

| 阶段 | 门禁 | 状态 | 说明 |
|---|---|---|---|
| 1 需求定义 | G1 | ✅ 通过 | **22 条**验收标准（原 11 + 衍生 11），全部可测 |
| 2 设计 | G2 | ✅ 通过 | IA-FLOW A1~A3 + SCREENS 对应页 |
| 3 工程设计与骨架 | G3 | ✅ 通过 | AuthRepository / FormState / SessionState 已在 Domain 层落地 |
| 4 实现自测 | G4 | ⬜ 未开始 | 无代码 |
| 5 测试文档 | G5 | ✅ 文档完成 | 用例已设计，未执行 |
| 6 合并归档 | G6 | ⬜ 未开始 | — |

## 3. 已落地的骨架资产

| 资产 | 位置 | 状态 |
|---|---|---|
| `AuthRepository` 协议 | `Domain/Repositories.swift` | ✅ 已定义 |
| `SessionState` | `Domain/AppError.swift` | ✅ 已定义 |
| `FormState` | `Domain/FormState.swift` | ✅ 已实现 + 7 个测试 |
| `AppError` / `ErrorMapper` | `Domain/AppError.swift` | ✅ 已实现 + 18 个测试 |
| `RegistrationDraft` / `LoginResult` | `Domain/Repositories.swift` | ✅ 已定义 |
| Mock JSON（6 个） | `assets/mock/auth/` | ✅ 已产出并校验 |

## 4. 待实现清单

| # | 文件 | 谁 | 依赖 |
|---|---|---|---|
| 1 | `Domain/AuthValidation.swift` | Junior | 无（纯函数，可立即开始） |
| 2 | `Data/MockAuthRepository.swift` | Junior | mock JSON 已就绪 |
| 3 | `Core/KeychainStore.swift` | Senior | 无 |
| 4 | `Core/AuthInterceptor.swift` | Senior | KeychainStore |
| 5 | `Presentation/Auth/AuthViewModel.swift` | Senior | 上述全部 |
| 6 | `Presentation/Auth/WelcomeView.swift` | Junior | AuthViewModel |
| 7 | `Presentation/Auth/LoginView.swift` | Junior | AuthViewModel |
| 8 | `Presentation/Auth/RegisterView.swift` | Junior | AuthViewModel |
| 9 | Snapshot 测试 ST-01~11 | 测试工程师 3 | UI 完成 |

## 5. 已知缺陷与限制

| 编号 | 问题 | 级别 | 处理 |
|---|---|---|---|
| D-F01-01 | 无找回密码接口 | **中** | 界面不画入口；需后端下期补 `POST /auth/password/reset-request` |
| D-F01-02 | 无修改密码接口 | **中** | 同上，补 `POST /auth/password/change` |
| D-F01-03 | 无编辑资料接口 | 低 | 界面不画入口 |
| D-F01-04 | 无刷新 token | 低 | 过期重登，无支付场景可接受 |
| D-F01-05 | 密码强度不校验 | 低 | 仅校验长度，记录待加强 |

## 6. 阻塞项

| 阻塞 | 影响 | 解决路径 |
|---|---|---|
| **UI 层无 Xcode 工程** | 无法实现 View 与 snapshot test | 需建 `.xcodeproj` 或 SPM executable target |
| **Backend SPEC 待定稿** | 后端组尚未接手 | T13 进行中 |

## 7. 验收签署

| 角色 | 检查范围 | 状态 |
|---|---|---|
| 产品经理 | 产品文档、功能文档 | ⬜ 待签 |
| Lead 设计 | 设计对应关系 | ⬜ 待签 |
| Lead 移动端 | 前端工程文档、骨架 | ✅ 已核 |
| Lead 后端 | 后端工程文档 | ⬜ 待签 |
| Lead 测试 | 测试文档、门禁 | ⬜ 待签 |
| 主 agent | 七类文档齐全 | ✅ 已核 |

## 8. 下一步

```
1. 建 Xcode 工程（阻塞项，必须先解决）
2. Junior 实现 AuthValidation + MockAuthRepository（可并行）
3. Senior 实现 KeychainStore + AuthInterceptor
4. 实现三个 View
5. 补 Snapshot 测试
6. 走 G4/G5/G6 门禁
```
