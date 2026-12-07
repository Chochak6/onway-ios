# 移动端领域类型骨架（设计稿，语言中立）

> **作者：主 agent 亲笔。** 按项目守则第 3 阶段，类型骨架是设计不是实现，不外包。
> 框架尚未签字（Flutter 或原生 Swift），因此本文用**语言中立伪类型**表达，两条路线都能直接映射。
> 一旦框架定下，这份文档就是每个实现任务的边界——子 Agent 只能填实现，不能改类型。

---

## 0. 这份骨架要解决的问题

见 W2（error-catalog）。AI 写错移动端代码的三类根源：

| 根源 | 骨架怎么堵 |
|---|---|
| 未知范围 | 每个集合类型都带边界（`Page<T>` 强制分页，候选集有上限） |
| 未固定输入 | 响应必须经 DTO 解析，**不存在**从 `Map<String, Any>` 直接读的业务代码 |
| 未初始化状态 | 状态用 sealed 联合类型，**不存在**可空状态字段 |

**铁律：骨架定完之后，任何实现不得新增 public 类型，不得绕过类型做类型转换。**

---

## 1. 订单状态（最高优先级的收口）

### 1.1 状态枚举（6 个，全部大写，与 W4 裁定一致）

```
OrderStatus =
  | PENDING      -- 请求已创建，尚未被接受
  | ACCEPTED     -- 承运方已接受，carrierId 已写入
  | PICKED_UP    -- 货已取走
  | IN_TRANSIT   -- 运输中
  | DELIVERED    -- 已送达（终态）
  | CANCELLED    -- 已取消（终态）
```

**约束：**
- 这个类型之外，**任何地方不得出现订单状态的字符串字面量**
- 反序列化必须显式映射；遇到未知字符串 → 解析失败，**不得**降级成默认值
- `Matched` **不是**本枚举成员（W4 §3.2）

### 1.2 派生标志（不是状态）

```
OrderView = {
  orderId:      OrderId,
  status:       OrderStatus,
  hasCandidates: Bool,        -- 有候选但订单仍是 PENDING
  ...其余字段
}
```

`hasCandidates` 只读、只用于显示。**不得**用它参与流转判断，也不得反推排序。

### 1.3 流转的合法性（纯函数，必须单测）

```
isLegalTransition(from: OrderStatus, to: OrderStatus) -> Bool
```

合法表（与 W4 §3.4 一致）：

| from | 可到 |
|---|---|
| PENDING | ACCEPTED, CANCELLED |
| ACCEPTED | PICKED_UP, CANCELLED |
| PICKED_UP | IN_TRANSIT |
| IN_TRANSIT | DELIVERED |
| DELIVERED | （无） |
| CANCELLED | （无） |

**测试要求：6 × 6 = 36 格全覆盖，每格一个用例。** 只测「合法路径能走通」不算完成。

### 1.4 谁可以触发哪个流转

```
TransitionAuthority =
  | SenderOnly          -- 仅寄件方：只有 CANCELLED
  | AssignedCarrierOnly -- 仅被指派承运方：PICKED_UP / IN_TRANSIT / DELIVERED
  | AnyoneEligible      -- ACCEPTED：任何符合条件、非本人的其他账号
```

**承运方不能取消**（W4 §3.5）。承运方的退出方式是「不接受」。

---

## 2. 认证与会话

```
AuthToken = opaque        -- 构造时校验非空与格式；不提供 raw 字符串给 UI

SessionState =
  | Unauthenticated                    -- 无会话
  | Authenticated(token: AuthToken, userId: UserId)
  | Expired(previous: Authenticated)   -- 过期，需重新登录

-- 401 的任何响应都必须映射到 Expired，由统一入口清会话
```

**约束：**
- UI 层**拿不到** token 原始字符串（只给 `Authenticated` 这个类型）
- 不存在 `userId` 可空的已登录状态
- **客户端不得提交** `senderUserId` / `carrierUserId` / `isAdmin`——这些字段在请求 DTO 里根本不存在

---

## 3. 地理与路线（外部依赖，必须区分失败类型）

```
GeoPoint = {
  latitude:  Double,   -- 构造校验 [-90, 90]
  longitude: Double,   -- 构造校验 [-180, 180]
}

Distance = {
  meters: PositiveInt  -- 构造校验 > 0；不接受 0 或负数
}

Duration = {
  seconds: PositiveInt
}

RouteEvidence = {
  distance: Distance,
  duration: Duration,
  polyline: Option<Polyline>
}
```

**关键：** 路线服务失败时**不产生** `RouteEvidence`。绝不用「距离 0」代表失败。

---

## 4. 匹配（本项目最容易写歪的类型）

### 4.1 匹配结果必须是四态联合

```
MatchResult =
  | Candidates(list: List<MatchCandidate>)   -- 有候选（可能为空列表？不，空列表走下一态）
  | NoEligibleCandidate                      -- 硬过滤后一个都没有：正常业务结果
  | RouteServiceFailed(reason: FailureReason) -- 路线服务故障：可重试
  | InvalidInput(errors: List<FieldError>)   -- 入参非法
```

**四条铁律：**
1. `NoEligibleCandidate` 与 `RouteServiceFailed` **是不同类型**，UI 必须渲染不同界面
2. `RouteServiceFailed` 必须带「可重试」语义；`NoEligibleCandidate` 不带
3. 不得把 `NoEligibleCandidate` 映射成任何错误码
4. 不得把 `RouteServiceFailed` 映射成空列表

### 4.2 候选与订单是两个类型（这是概念防线）

```
MatchCandidate = {                        AcceptedOrder = {
  requestId:     RequestId,                 orderId:     OrderId,
  carrierId:     UserId,                    carrierId:   UserId,     -- 已写入，非空
  score:         MatchScore,                senderId:    UserId,
  detour:        Distance,                  status:      OrderStatus,
  timeWindowFit: TimeWindowFit,             ...
  ...                                     }
}                                          }

-- MatchCandidate 表示「推荐」，没有归属
-- AcceptedOrder 表示「已归属」，carrierId 不可为空
```

**约束：** 不允许同一个类型既表示推荐又表示已分配。UI 上「点击候选」**不改变**订单归属。

### 4.3 打分分量必须先归一化

```
Score = Double   -- 构造时夹到 [0.0, 1.0]，越界即失败

MatchScore = {
  routeSimilarity:    Score,
  capacityMatch:      Score,
  timeCompatibility:  Score,
  detourPenalty:      Score,     -- 惩罚项，也归一化
  weights:            Weights     -- 从服务端下发，不硬编码
}
```

**约束：** 权重 `0.40/0.30/0.30` **不得硬编码在客户端**（PRD AC-NFR-08-1）。客户端只负责展示服务端算出的分数。

### 4.4 硬过滤与打分是两个阶段

```
HardFiltered = sealed type: 只有通过硬过滤的候选才能进打分函数

score(candidates: List<HardFiltered>): List<MatchCandidate>
```

**这就是「容量不够的车不可能被推荐」的编译期保证。**

---

## 5. UI 状态（四态是底线）

```
Loadable<T> =
  | Idle
  | Loading
  | Empty                     -- 请求成功但无数据（≠ 错误）
  | Failed(AppError)
  | Ready(T)
```

**约束：**
- `Empty` 与 `Failed` 必须分开——空列表不是错误
- 任何页面**不得**只有 happy path
- 骨架屏（首次加载）与刷新态必须可区分

### 5.1 错误类型（HTTP 状态码的收口）

```
AppError =
  | Validation(fieldErrors: List<FieldError>)   -- 400
  | Unauthenticated                             -- 401 → 清会话回登录
  | Forbidden                                   -- 403 → 留在原页提示无权
  | NotFound                                    -- 404
  | Conflict(currentState: OrderStatus)         -- 409 → 刷新到最新状态，不重试原请求
  | DependencyUnavailable(retryable: Bool)      -- 外部服务故障
  | Unexpected                                  -- 500，不暴露内部细节
```

**约束：**
- UI 里**不得**出现 `if (statusCode == 409)` 这种裸判断；判断集中在 `ErrorMapper`
- `Conflict` 的处理是**刷新**，不是重发原请求（避免重复接受订单）

---

## 6. 表单（可恢复错误的保证）

```
FormField<T> = {
  value:      T,
  error:      Option<FieldError>,   -- 行内错误
  touched:    Bool
}

FormState = {
  fields:      Map<FieldKey, FormField>   -- 提交失败后**整体保留**
  submitting:  Bool
  submitError: Option<AppError>
}
```

**约束：** 400 返回后，所有已填字段保留，只标出错误项。**不得**清空表单。

---

## 7. 分页与有界（NFR-04）

```
Page<T> = {
  items:     List<T>,
  page:      Int,      -- >= 1
  pageSize:  Int,      -- 有上限，不得请求全量
  total:     Option<Int>
}

CandidateLimit = PositiveInt   -- 候选集上限，默认 20，从服务端可配
```

**约束：** 不存在「一次性拉全部订单」的接口调用。

---

## 8. 给实现者的边界（派发时逐条写入任务卡）

任何实现任务必须满足：

- [ ] 只填 `fatalError("TODO")` / `throw NotImplementedError` 标记的位置
- [ ] 不新增 public 类型
- [ ] 不改任何已存在的类型与签名
- [ ] 不做类型绕过：禁止 `as!` / `as?` 强转业务数据 / `try!` / `unsafeCast` / `dynamic`
- [ ] 新增/修改的 domain 与 data 逻辑必须有 unit test
- [ ] 新增/修改的有 UI 的组件必须有 snapshot test，覆盖 loading/empty/error/success
- [ ] 断言到具体值，不得只断言「不崩溃」

**验收命令必须是可机器判断的**（编译通过 + 测试全绿），不能是「看起来对」。

---

## 9. 这份骨架的落地顺序

框架未定，因此：

| 阶段 | 能否开始 |
|---|---|
| 文档（PRD/架构/IA/状态矩阵） | 已完成或进行中 |
| 本文骨架的**类型定义代码** | **等框架签字** |
| 骨架内的纯逻辑（如 `isLegalTransition`） | 可提前写成伪代码 + 用例设计 |
| 实际功能实现 | 必须等骨架落进代码 |

**下一步真正的阻塞点就是框架签字。** 按 W5 的分析，本期只交 iOS + 团队 Swift 更熟，原生 Swift 在四项判据上占优——但仍需你确认才动。
