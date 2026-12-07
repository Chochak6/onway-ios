# F-01 注册登录 · 前端测试文档

> 功能包编号：F-01
> 对应 [product.md](product.md)、[function.md](function.md)、[engineering-frontend.md](engineering-frontend.md)
> 读者：测试工程师 1（功能）、测试工程师 3（自动化）
> 版本：v1.0 · 2026-12-08

---

## 1. 测试范围

| 类型 | 覆盖 |
|---|---|
| Unit Test | 校验纯函数、Mock Repository、表单状态 |
| Snapshot Test | 三个页面的多状态视觉 |
| 功能测试 | 端到端注册登录流程 |
| 异常测试 | 弱网、重复点击、token 过期 |

**不测**（本期无此功能）：找回密码、修改密码、编辑资料、第三方登录。

## 2. Unit Test 清单

| 编号 | 测试对象 | 输入 | 预期 | 断言方式 |
|---|---|---|---|---|
| UT-01 | `validateEmail` | `"abc@"` | 返回 FieldError，field="email" | `XCTAssertEqual(err?.field, "email")` |
| UT-02 | `validateEmail` | `"a@b.co"` | 返回 nil | `XCTAssertNil` |
| UT-03 | `validateEmail` | `""` | 返回 FieldError | `XCTAssertNotNil` |
| UT-04 | `validateEmail` | `"a@b"` | 返回 FieldError（无 TLD） | `XCTAssertNotNil` |
| UT-05 | `validatePassword` | `""` | 返回 FieldError | `XCTAssertNotNil` |
| UT-06 | `validatePassword` | `"12345678"` | 返回 nil | `XCTAssertNil` |
| UT-07 | `validatePasswordConfirmation` | `("a","b")` | 返回 FieldError | `XCTAssertNotNil` |
| UT-08 | `validatePasswordConfirmation` | `("a","a")` | 返回 nil | `XCTAssertNil` |
| UT-09 | `validateDisplayName` | `""` | 返回 FieldError | `XCTAssertNotNil` |
| UT-10 | `MockAuthRepository.register` | 已存在邮箱 | 抛 `.conflict` | `XCTAssertThrowsError` + 验 case |
| UT-11 | `MockAuthRepository.register` | 新邮箱 | 返回 `RegistrationResult` | `XCTAssertEqual(result.email, input)` |
| UT-12 | `MockAuthRepository.login` | 错密码 | 抛 `.unauthenticated` | `XCTAssertThrowsError` + 验 case |
| UT-13 | `MockAuthRepository.login` | 正确凭证 | 返回 `LoginResult`，token 非空 | `XCTAssertFalse(token.isEmpty)` |
| UT-14 | `FormState.applyValidationErrors` | 400 带 email 错误 | **email 值保留**、error 已设 | `XCTAssertEqual(field.value, 原值)` |
| UT-15 | `FormState.applyValidationErrors` | 400 带 email 错误 | **其他字段值不受影响** | `XCTAssertEqual` 逐字段 |
| UT-16 | `FormState.setValue` | 改有错误的字段 | 该字段 error 清空 | `XCTAssertNil(field.error)` |
| UT-17 | `FormState.setValue` | 改字段后 | submission 从 failed 回 idle | `XCTAssertEqual(submission, .idle)` |
| UT-18 | `ErrorMapper.map` | 401 | 返回 `.unauthenticated` | `XCTAssertEqual` |
| UT-19 | `ErrorMapper.map` | 409 | 返回 `.conflict` | `XCTAssertEqual` |
| UT-20 | `AppError.unauthenticated` | — | `shouldForceLogout == true` | `XCTAssertTrue` |
| UT-21 | `KeychainStore.save/token` | 存 token 再读 | 读到同值 | `XCTAssertEqual` |
| UT-22 | `KeychainStore.delete` | 删除后再读 | 读到 nil | `XCTAssertNil` |
| UT-23 | `AuthInterceptor` | 收到 401 | session 变 `.expired` | `XCTAssertEqual` |

**断言质量要求**：每条必须断言到**具体值**或**具体 case**，不得只写「不崩溃」「不 throw」。

## 3. Snapshot Test 清单

| 编号 | 组件 | 状态 | 基线文件 | 尺寸 |
|---|---|---|---|---|
| ST-01 | WelcomeView | 正常 | `welcome_default.png` | iPhone 15 |
| ST-02 | LoginView | 正常 | `login_default.png` | iPhone 15 |
| ST-03 | LoginView | loading（按钮转圈） | `login_loading.png` | iPhone 15 |
| ST-04 | LoginView | 错误 401 顶部提示 | `login_error_401.png` | iPhone 15 |
| ST-05 | RegisterView | 正常 | `register_default.png` | iPhone 15 |
| ST-06 | RegisterView | 字段错误标红 | `register_field_error.png` | iPhone 15 |
| ST-07 | RegisterView | loading | `register_loading.png` | iPhone 15 |
| ST-08 | LoginView | 深色模式 | `login_dark.png` | iPhone 15 |
| ST-09 | LoginView | AX3 大字号 | `login_ax3.png` | iPhone 15 |
| ST-10 | LoginView | 检索「忘记密码」 | 断言**不存在** | — |
| ST-11 | ProfileView | 检索「修改密码」「编辑资料」 | 断言**不存在** | — |

### 3.1 四态覆盖检查

| 状态 | LoginView | RegisterView |
|---|---|---|
| loading | ✅ ST-03 | ✅ ST-07 |
| empty | N/A（无列表） | N/A（无列表） |
| error | ✅ ST-04 | ✅ ST-06 |
| success | ✅ ST-02 | ✅ ST-05 |

**empty 态 N/A 的理由要写进测试报告**，不能默默跳过。

### 3.2 Snapshot 基线规则

1. 基线变更必须**单独一次提交**，不与逻辑改动混提
2. 每次基线变更要能看到 **before/after 对比**
3. 不允许「测试挂了就 `--update-snapshots` 一把梭」
4. 深色与大字号基线**必须**存在，不能只有默认态

## 4. 功能测试用例（人工/端到端）

| 编号 | 场景 | 步骤 | 预期 |
|---|---|---|---|
| FT-01 | 正常注册 | 填合法信息 → 提交 | 进入 Send Tab |
| FT-02 | 重复邮箱注册 | 用已注册邮箱 → 提交 | 「该邮箱已注册」+ 内容保留 |
| FT-03 | 密码不一致 | 两次输入不同 → 提交 | 行内提示，不发请求 |
| FT-04 | 邮箱格式错 | `abc@` → 提交 | 行内提示，不发请求 |
| FT-05 | 正常登录 | 正确凭证 → 提交 | 进入 Send Tab |
| FT-06 | 错误密码 | 错密码 → 提交 | 「账号或密码错误」 |
| FT-07 | 无身份选择 | 走完注册与登录 | **全程无「选择身份」步骤** |
| FT-08 | 无忘记密码入口 | 看登录页 | **底部无「忘记密码」** |
| FT-09 | 无改密码入口 | 看个人中心 | **无「修改密码」「编辑资料」** |

## 5. 异常与边界测试

| 编号 | 场景 | 步骤 | 预期 |
|---|---|---|---|
| ET-01 | 弱网注册 | 限速至 50kbps | 转圈不超时崩溃，或超时后提示可重试 |
| ET-02 | 断网注册 | 关闭网络 → 提交 | 「网络连接失败，请重试」，内容保留 |
| ET-03 | 重复点击 | 快速连点提交 5 次 | 只发 1 个请求（按钮禁用） |
| ET-04 | token 过期 | 手动置过期值 → 访问受保护页 | 自动跳登录页，不白屏 |
| ET-05 | 进程重启 | 登录后杀进程再启动 | 保持登录态 |
| ET-06 | 存储清理 | 清除 Keychain 后启动 | 回欢迎页 |
| ET-07 | 服务端 500 | Mock 返回 500 | 「系统繁忙，请稍后重试」 |
| ET-08 | 超长输入 | 显示名 200 字符 | 截断或提示，不崩 |

## 6. 执行结果

> 本节在实现完成后填写，必须附真实命令输出。

```
命令：cd mobile_app && ./scripts/test-domain.sh
结果：（待填）

命令：cd mobile_app && ./scripts/gate.sh
结果：（待填）

Unit Test：0 / 23 通过
Snapshot Test：0 / 11 通过
```

## 7. 遗留问题

| 编号 | 问题 | 级别 | 处理 |
|---|---|---|---|
| — | 无路径可测「改密码」 | — | 功能本身不存在，记录在已知缺陷 |
| — | 找回密码同理 | — | 同上 |

## 8. 完成定义

- [ ] UT-01~23 全部通过
- [ ] ST-01~11 全部通过
- [ ] FT-01~09 全部人工验证通过
- [ ] ET-01~08 全部人工验证通过
- [ ] `gate.sh` 全过
- [ ] 测试报告已附真实输出
- [ ] 遗留问题已记录并定级
