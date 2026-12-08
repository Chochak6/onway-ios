# F-01 注册登录 · 后端测试文档

> 功能包编号：F-01
> 对应 [product.md](product.md)、[engineering-backend.md](engineering-backend.md)
> 读者：**承接后端的项目组**（我们不做后端，这份是我们的测试要求）
> 版本：v1.0 · 2026-12-08

---

## 1. 测试范围

| 类型 | 覆盖 |
|---|---|
| Unit Test | 注册/登录的业务逻辑、密码哈希、JWT 签发 |
| 接口测试 | 400/401/409 各错误分支 |
| 契约测试 | 响应结构快照，字段不得增减 |
| 安全测试 | 密码不泄漏、token 时效性 |

## 2. Unit Test 清单（每个功能必须有）

> 用户明确要求：**后端也要做好每个功能的 Unit Test。**

| 编号 | 测试对象 | 输入 | 预期 |
|---|---|---|---|
| BE-UT-01 | 注册服务 | 合法新邮箱 | 创建用户，返回安全投影 |
| BE-UT-02 | 注册服务 | 已存在邮箱 | 抛冲突异常 |
| BE-UT-03 | 注册服务 | 非法邮箱格式 | 抛校验异常 |
| BE-UT-04 | 注册服务 | 弱密码 | 按策略拒绝（若实现策略） |
| BE-UT-05 | 密码哈希 | 任意明文 | BCrypt 哈希，**非明文存储** |
| BE-UT-06 | 密码哈希 | 同明文两次 | 两次哈希值不同（salt 生效） |
| BE-UT-07 | 登录服务 | 正确凭证 | 返回签名 JWT |
| BE-UT-08 | 登录服务 | 错密码 | 抛认证异常 |
| BE-UT-09 | 登录服务 | 不存在邮箱 | 抛认证异常（**与错密码同一异常**，防枚举） |
| BE-UT-10 | JWT 签发 | 任意用户 | 含 userId，有过期时间 |
| BE-UT-11 | JWT 校验 | 过期 token | 拒绝 |
| BE-UT-12 | JWT 校验 | 篡改签名 | 拒绝 |
| BE-UT-13 | 响应映射 | 注册结果 | **不含** password / passwordHash 字段 |
| BE-UT-14 | 响应映射 | 登录结果 | **不含** password 字段 |

## 3. 接口测试用例

| 编号 | 接口 | 输入 | 预期状态码 | 预期响应 |
|---|---|---|---|---|
| BE-API-01 | `POST /auth/register` | 合法完整字段 | 201 | `{userId, displayName, email}` |
| BE-API-02 | `POST /auth/register` | 缺 email | 400 | 错误信封，含 field |
| BE-API-03 | `POST /auth/register` | 邮箱格式非法 | 400 | 错误信封 |
| BE-API-04 | `POST /auth/register` | 已注册邮箱 | 409 | 错误信封，code=EMAIL_ALREADY_REGISTERED |
| BE-API-05 | `POST /auth/register` | 带 userId 字段 | 忽略该字段（不采纳） | 201，userId 由服务端生成 |
| BE-API-06 | `POST /auth/login` | 正确凭证 | 200 | `{userId, displayName, token}` |
| BE-API-07 | `POST /auth/login` | 错密码 | 401 | 错误信封，**文案不透露原因** |
| BE-API-08 | `POST /auth/login` | 不存在邮箱 | 401 | 与 BE-API-07 **完全同一响应** |
| BE-API-09 | `POST /auth/login` | 缺字段 | 400 | 错误信封 |
| BE-API-10 | `POST /auth/login` | 空密码 | 400 | 错误信封 |

### 3.1 安全测试专项

| 编号 | 测试 | 预期 |
|---|---|---|
| BE-SEC-01 | 注册响应体 | 不含 `password` / `passwordHash` / 内部字段 |
| BE-SEC-02 | 登录响应体 | 不含 `password` |
| BE-SEC-03 | 数据库存储 | 密码为 BCrypt 哈希，非明文 |
| BE-SEC-04 | 登录错误文案 | 错密码与不存在邮箱**响应完全相同**（防邮箱枚举） |
| BE-SEC-05 | 日志输出 | 不打印密码、token 全文 |
| BE-SEC-06 | JWT 过期 | 过期后拒绝访问受保护接口 |

## 4. 契约测试（响应结构快照）

> 这是后端版的 snapshot test：响应结构不能悄悄变化。

| 编号 | 接口 | 快照文件 |
|---|---|---|
| BE-CT-01 | `POST /auth/register` 201 | `contract_register_201.json` |
| BE-CT-02 | `POST /auth/register` 400 | `contract_register_400.json` |
| BE-CT-03 | `POST /auth/register` 409 | `contract_register_409.json` |
| BE-CT-04 | `POST /auth/login` 200 | `contract_login_200.json` |
| BE-CT-05 | `POST /auth/login` 401 | `contract_login_401.json` |

**规则**：
1. 响应字段**只能增不能减**，减少字段视为破坏性变更
2. 字段改名必须同步通知移动端
3. 快照变更要单独提交并说明

## 5. 与移动端 Mock 的对齐验证

移动端的 6 个 mock 文件必须与后端真实响应**结构一致**：

| Mock 文件 | 对应测试 |
|---|---|
| `assets/mock/auth/register_201.json` | BE-CT-01 |
| `assets/mock/auth/register_400.json` | BE-CT-02 |
| `assets/mock/auth/register_409.json` | BE-CT-03 |
| `assets/mock/auth/login_200.json` | BE-CT-04 |
| `assets/mock/auth/login_400.json` | BE-API-09 |
| `assets/mock/auth/login_401.json` | BE-CT-05 |

**后端接入时必须做的第一件事**：拿真实响应与 mock 逐字段比对。不一致就是契约漂移，必须解决。

## 6. 测试环境要求

| 项 | 要求 |
|---|---|
| 数据库 | MySQL 实例，隔离测试库 |
| 缓存 | Redis（若用） |
| 框架 | Spring Boot Test + MockMvc |
| JWT | 测试用固定密钥，不与生产共用 |

## 7. 完成定义

- [ ] BE-UT-01~14 全部通过
- [ ] BE-API-01~10 全部通过
- [ ] BE-SEC-01~06 全部通过
- [ ] BE-CT-01~05 全部通过
- [ ] 与移动端 6 个 mock 结构比对一致
- [ ] 测试报告附真实执行输出
- [ ] 覆盖率报告（建议行覆盖 ≥ 70%，关键路径 100%）
