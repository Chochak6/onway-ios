> **v1 历史归档（2026-12-08）。当前唯一权威规格见 `docs/backend/README.md`。本文件不再维护，仅用于对照已上线接口的原始定义。**

# 后端 API 规范（Backend API Specification）

| 项 | 值 |
|---|---|
| 文档版本 | 1.0 |
| 状态 | 交付实现（Implementation-ready） |
| 读者 | 后端实现团队、后端测试团队 |
| 适用系统 | Onway 共享配送平台（Crowdshipping Platform） |
| 契约版本 | `api-v1` |

---

## 0. 文档说明

### 0.1 本文的效力

本文是该系统后端接口的**唯一权威定义**。实现方与本文冲突时，以本文为准；本文未覆盖之处，实现方**必须提书面确认**，不得自行推定。

本文是**自包含**的：所有业务规则、枚举取值、校验边界、错误码、并发要求都在文内给出完整结论。实现方不需要、也不应该去寻找本文之外的补充材料。

### 0.2 交付边界

本文只定义**后端**：HTTP 契约、数据模型、业务规则、并发与事务要求、测试要求。

**不在本文范围**：移动端 UI、视觉设计、页面跳转、本地缓存策略。

### 0.3 术语表

| 术语 | 含义 |
|---|---|
| **Sender**（寄件方） | 发起寄件请求的一方。不是账号属性，是订单上的一种关系 |
| **Carrier**（承运方） | 接受寄件请求、顺路带货的一方。同样不是账号属性 |
| **Delivery Request**（寄件请求） | 一条包裹运输需求：包裹信息、取件地、目的地、期望时间窗 |
| **Route**（承运路线） | 承运方发布的出行路线：起终点、出发时间、可用容量、货物限制 |
| **Order**（订单） | 请求与承运方的绑定关系载体。**请求创建时同时创建一条 `PENDING` 订单** |
| **Matching Record**（匹配记录） | 一次匹配计算产出的推荐候选。**不建立任何归属关系** |
| **Admin**（管理员） | 只读角色，可查看用户与订单列表，不能写 |

### 0.4 一条必须理解的设计前提

**Sender 与 Carrier 不是两个角色，是同一个 `User` 账号的两种工作流。**

数据库 `users` 表里**没有** `role` 字段区分寄件方与承运方。同一个账号今天寄件、明天承运，都正常。sending / carrying 是**订单上的一次关系**，由 `orders.sender_user_id` 与 `orders.carrier_user_id` 表达。

这一点直接影响鉴权：**不能**用「这个用户是 sender 还是 carrier」做权限判断，只能用「这个用户与这条订单是什么关系」判断。

---

## 1. 系统概述

### 1.1 业务目标

把「要寄东西的人」与「正好顺路、车上还有空位的人」匹配起来，利用已有出行路线与闲置运力完成配送。

核心不是平台派车，而是**撮合已有的行程**。因此系统必须做智能路线匹配，综合考虑路线相似度、出行时间、包裹类型、运输方式、可用载货容量。

### 1.2 功能范围（必做 7 项）

1. 用户注册与登录
2. 寄件请求发布（包裹信息、取件地、目的地、期望时间）
3. 承运路线发布（路线、时间、运输方式、可用容量、货物限制）
4. 智能路线匹配
5. 货物信息管理
6. 配送状态跟踪
7. 价格推荐

### 1.3 明确不做（Out of Scope，实现方不要自行添加）

| 不做 | 说明 |
|---|---|
| 真实在线支付 | 无钱包、无银行卡、不接支付网关。**线下现金结算** |
| 实时车辆追踪 | 不做 GPS 实时位置流、不做地图上的车辆移动 |
| 复杂 AI / 路线优化 | 只做基础匹配得分，不做交通预测、不做多目标路径优化 |
| 实时运费对接 | 只给静态建议价，不接市场油价/运价数据 |

### 1.4 系统角色

| 角色 | 能力 |
|---|---|
| 匿名 | 只能访问 `POST /auth/register`、`POST /auth/login` |
| 普通用户（已认证） | 既是潜在寄件方也是潜在承运方，可发布请求、发布路线、接受任务、推进状态、取消自己的订单 |
| Admin | 只读查看用户与订单列表，**不能**写任何数据、不能改状态、不能取消订单 |

---

## 2. 技术栈要求

| 层 | 要求 | 说明 |
|---|---|---|
| 运行时 | JDK 17 或以上 | — |
| Web 框架 | Spring Boot 3.x（Spring Web MVC） | REST + JSON |
| 数据库 | **MySQL 8.0+**（InnoDB，`utf8mb4`，`utf8mb4_0900_ai_ci`） | **唯一权威数据源** |
| 缓存 | Redis 7.x | **只能存临时数据**：限流计数、JWT 黑名单、会话辅助。**绝不能作为订单状态的权威来源** |
| 认证 | JWT（HS256）+ BCrypt（cost ≥ 10） | 详见 §4 |
| 外部依赖 | Google Maps Routes API | 距离与时长计算。详见 §9 |
| 构建 | Maven 或 Gradle | 需提供可复现构建 |

### 2.1 强制分层

必须实现以下五层，且依赖只能单向向内：

```
Views（视图/管理端页面）
   ↓
Controllers（HTTP / JSON 编解码、参数绑定、状态码）
   ↓
Services（业务规则、事务边界、鉴权判断）
   ↓
Repositories（持久化）
   ↓
External Adapters（Google Routes 调用）
```

**分层硬约束**（违反者在评审阶段直接打回）：

1. **Controller 不得包含业务规则**。Controller 只做：绑定 → 调 Service → 映射状态码。任何 `if (status == ...)` 的业务判断都属于 Service。
2. **Service 不得直接构造 HTTP 响应**。Service 返回领域结果或抛领域异常，由 Controller 统一映射状态码。
3. **Repository 不得包含业务判断**。只做查询与持久化。
4. **External Adapter 不得被 Controller 直接调用**。必须经 Service。
5. **事务边界在 Service 层**，用 `@Transactional` 标注在 Service 方法上。

---

## 3. 数据模型

### 3.1 建表语句

以下 DDL 为权威结构。字段名用 `snake_case`（数据库），API 层用 `camelCase`（JSON），映射见 §5.1。

```sql
-- ============================================================
-- 用户
-- ============================================================
CREATE TABLE users (
    user_id        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    display_name   VARCHAR(80)     NOT NULL,
    email          VARCHAR(254)    NOT NULL,
    password_hash  VARCHAR(72)     NOT NULL,          -- BCrypt，固定 60 字符，留余量
    is_admin       TINYINT(1)      NOT NULL DEFAULT 0,
    created_at     DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at     DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
                                   ON UPDATE CURRENT_TIMESTAMP(3),
    PRIMARY KEY (user_id),
    UNIQUE KEY uk_users_email (email),
    CONSTRAINT ck_users_is_admin CHECK (is_admin IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- 说明：
--   1. email 存小写归一化后的值，唯一索引即邮箱唯一性的最终保证。
--   2. 没有 role 字段。sender / carrier 不是账号属性，见 §0.4。
--   3. password_hash 只存 BCrypt 哈希，绝不存明文。任何响应体都不得包含该列。

-- ============================================================
-- 寄件请求
-- ============================================================
CREATE TABLE delivery_requests (
    request_id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    sender_user_id         BIGINT UNSIGNED NOT NULL,   -- 服务端从 JWT 派生，绝不来自客户端
    parcel_name            VARCHAR(80)     NOT NULL,
    parcel_type            ENUM('DOCUMENT','ELECTRONICS','FOOD','APPAREL','GENERAL')
                                           NOT NULL,
    weight_kg              INT UNSIGNED    NOT NULL,
    length_cm              INT UNSIGNED    NOT NULL,
    width_cm               INT UNSIGNED    NOT NULL,
    height_cm              INT UNSIGNED    NOT NULL,
    special_handling       JSON            NULL,       -- 字符串数组，见 §3.4
    pickup_lat             DECIMAL(9,6)    NOT NULL,
    pickup_lng             DECIMAL(9,6)    NOT NULL,
    pickup_label           VARCHAR(120)    NULL,
    dest_lat               DECIMAL(9,6)    NOT NULL,
    dest_lng               DECIMAL(9,6)    NOT NULL,
    dest_label             VARCHAR(120)    NULL,
    window_start           DATETIME(3)     NOT NULL,
    window_end             DATETIME(3)     NOT NULL,
    created_at             DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    PRIMARY KEY (request_id),
    KEY idx_dr_sender (sender_user_id),
    KEY idx_dr_window (window_start, window_end),
    CONSTRAINT fk_dr_sender FOREIGN KEY (sender_user_id) REFERENCES users (user_id),
    CONSTRAINT ck_dr_pickup_lat  CHECK (pickup_lat BETWEEN -90 AND 90),
    CONSTRAINT ck_dr_pickup_lng  CHECK (pickup_lng BETWEEN -180 AND 180),
    CONSTRAINT ck_dr_dest_lat    CHECK (dest_lat   BETWEEN -90 AND 90),
    CONSTRAINT ck_dr_dest_lng    CHECK (dest_lng   BETWEEN -180 AND 180),
    CONSTRAINT ck_dr_weight      CHECK (weight_kg > 0),
    CONSTRAINT ck_dr_window      CHECK (window_end > window_start)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ============================================================
-- 承运路线
-- ============================================================
CREATE TABLE routes (
    route_id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    carrier_user_id   BIGINT UNSIGNED NOT NULL,      -- 服务端从 JWT 派生
    origin_lat        DECIMAL(9,6)    NOT NULL,
    origin_lng        DECIMAL(9,6)    NOT NULL,
    origin_label      VARCHAR(120)    NULL,
    dest_lat          DECIMAL(9,6)    NOT NULL,
    dest_lng          DECIMAL(9,6)    NOT NULL,
    dest_label        VARCHAR(120)    NULL,
    departure_time    DATETIME(3)     NOT NULL,
    arrival_start     DATETIME(3)     NOT NULL,
    arrival_end       DATETIME(3)     NOT NULL,
    transport_mode    ENUM('car','motorcycle','van','bicycle','walking') NOT NULL,
    capacity_liters   INT UNSIGNED    NOT NULL,
    restrictions      JSON            NULL,          -- 字符串数组，见 §3.4
    created_at        DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    PRIMARY KEY (route_id),
    KEY idx_routes_carrier (carrier_user_id),
    KEY idx_routes_departure (departure_time),
    CONSTRAINT fk_routes_carrier FOREIGN KEY (carrier_user_id) REFERENCES users (user_id),
    CONSTRAINT ck_routes_capacity CHECK (capacity_liters > 0),
    CONSTRAINT ck_routes_times    CHECK (arrival_start >= departure_time
                                     AND arrival_end   > arrival_start),
    CONSTRAINT ck_routes_lat      CHECK (origin_lat BETWEEN -90 AND 90
                                     AND dest_lat   BETWEEN -90 AND 90),
    CONSTRAINT ck_routes_lng      CHECK (origin_lng BETWEEN -180 AND 180
                                     AND dest_lng   BETWEEN -180 AND 180)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ============================================================
-- 订单（核心表）
-- ============================================================
CREATE TABLE orders (
    order_id              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    request_id            BIGINT UNSIGNED NOT NULL,
    sender_user_id        BIGINT UNSIGNED NOT NULL,  -- 从 JWT 派生
    carrier_user_id       BIGINT UNSIGNED NULL,      -- 接受成功那一刻写入一次，此后不可改
    status                ENUM('PENDING','ACCEPTED','PICKED_UP',
                               'IN_TRANSIT','DELIVERED','CANCELLED')
                                          NOT NULL DEFAULT 'PENDING',
    suggested_price_cents INT UNSIGNED    NULL,      -- 建议价，可空（路线失败时为 NULL）
    currency_code         CHAR(3)         NOT NULL DEFAULT 'MYR',
    version               INT UNSIGNED    NOT NULL DEFAULT 0,  -- 乐观锁
    created_at            DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at            DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
                                          ON UPDATE CURRENT_TIMESTAMP(3),
    PRIMARY KEY (order_id),
    UNIQUE KEY uk_orders_request (request_id),   -- 一条请求只能有一条订单
    KEY idx_orders_sender  (sender_user_id, created_at),
    KEY idx_orders_carrier (carrier_user_id, created_at),
    KEY idx_orders_status  (status),
    CONSTRAINT fk_orders_request FOREIGN KEY (request_id)
        REFERENCES delivery_requests (request_id),
    CONSTRAINT fk_orders_sender  FOREIGN KEY (sender_user_id) REFERENCES users (user_id),
    CONSTRAINT fk_orders_carrier FOREIGN KEY (carrier_user_id) REFERENCES users (user_id),
    CONSTRAINT ck_orders_status CHECK (status IN
        ('PENDING','ACCEPTED','PICKED_UP','IN_TRANSIT','DELIVERED','CANCELLED')),
    CONSTRAINT ck_orders_price  CHECK (suggested_price_cents IS NULL
                                    OR suggested_price_cents >= 0),
    CONSTRAINT ck_orders_carrier_state CHECK (
        (status IN ('PENDING','CANCELLED')  AND carrier_user_id IS NULL) OR
        (status IN ('ACCEPTED','PICKED_UP','IN_TRANSIT','DELIVERED')
                                            AND carrier_user_id IS NOT NULL)
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- 关键约束说明：
--   1. status 用 ENUM 而非 VARCHAR：数据库层面就排除了第七个状态。
--      任何试图写入 'MATCHED' 或 'COMPLETED' 的语句会被 MySQL 直接拒绝。
--   2. ck_orders_carrier_state 强制「有归属 ⇔ 有承运方」，分组如下：
--        PENDING / CANCELLED                          → carrier_user_id 必须为 NULL
--        ACCEPTED / PICKED_UP / IN_TRANSIT / DELIVERED → carrier_user_id 必须非 NULL
--   3. ★ CANCELLED 必须归入「无承运方」一组，原因：
--      订单可能是从 PENDING 取消的（此时根本没承运方），
--      也可能是从 ACCEPTED 取消的（此时已有承运方）。
--      若把 CANCELLED 归入「必须非 NULL」，则 PENDING 下的取消会被约束拒绝，取消功能失效。
--      因此本规范规定：**取消订单时必须把 carrier_user_id 置回 NULL**。
--      历史归属不丢失——它记录在 order_status_history.actor_user_id 与 note 里。
--   4. 由此得到一条可直接用于断言的不变式：
--        carrier_user_id IS NOT NULL  ⟺  status ∈ {ACCEPTED, PICKED_UP, IN_TRANSIT, DELIVERED}
--   5. uk_orders_request 保证一请求一订单，防止重复创建。

-- ============================================================
-- 订单状态历史（append-only）
-- ============================================================
CREATE TABLE order_status_history (
    history_id     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    order_id       BIGINT UNSIGNED NOT NULL,
    from_status    ENUM('PENDING','ACCEPTED','PICKED_UP',
                        'IN_TRANSIT','DELIVERED','CANCELLED') NULL,  -- 创建时首次为 NULL
    to_status      ENUM('PENDING','ACCEPTED','PICKED_UP',
                        'IN_TRANSIT','DELIVERED','CANCELLED') NOT NULL,
    actor_user_id  BIGINT UNSIGNED NOT NULL,
    note           VARCHAR(200)    NULL,
    created_at     DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    PRIMARY KEY (history_id),
    KEY idx_osh_order (order_id, created_at),
    CONSTRAINT fk_osh_order FOREIGN KEY (order_id) REFERENCES orders (order_id),
    CONSTRAINT fk_osh_actor FOREIGN KEY (actor_user_id) REFERENCES users (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- 铁律：本表只 INSERT，永不 UPDATE / DELETE。
-- 取消订单是往本表写一条 to_status='CANCELLED'，不是删 orders 行。

-- ============================================================
-- 匹配记录（推荐候选，无归属）
-- ============================================================
CREATE TABLE matching_records (
    match_id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    request_id        BIGINT UNSIGNED NOT NULL,
    carrier_user_id   BIGINT UNSIGNED NOT NULL,
    route_id          BIGINT UNSIGNED NOT NULL,
    score             DECIMAL(5,4)    NOT NULL,   -- 0.0000 ~ 1.0000
    detour_meters     INT UNSIGNED    NOT NULL,   -- 必须 > 0
    time_window_fit   DECIMAL(5,4)    NOT NULL,   -- 0.0000 ~ 1.0000
    evaluated_at      DATETIME(3)     NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    PRIMARY KEY (match_id),
    KEY idx_mr_request (request_id, score DESC),
    CONSTRAINT fk_mr_request FOREIGN KEY (request_id)
        REFERENCES delivery_requests (request_id),
    CONSTRAINT fk_mr_carrier FOREIGN KEY (carrier_user_id) REFERENCES users (user_id),
    CONSTRAINT fk_mr_route   FOREIGN KEY (route_id) REFERENCES routes (route_id),
    CONSTRAINT ck_mr_score   CHECK (score BETWEEN 0 AND 1),
    CONSTRAINT ck_mr_fit     CHECK (time_window_fit BETWEEN 0 AND 1),
    CONSTRAINT ck_mr_detour  CHECK (detour_meters > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- 铁律：本表只记录「推荐」，写本表**不改变订单状态、不写 carrier_user_id**。
```

### 3.2 表关系

```
users ──1:N──> delivery_requests
users ──1:N──> routes
users ──1:N──> orders (as sender)
users ──1:N──> orders (as carrier, nullable)
delivery_requests ──1:1──> orders
orders ──1:N──> order_status_history
delivery_requests ──1:N──> matching_records
routes ──1:N──> matching_records
```

### 3.3 `hasCandidates` 是派生字段，不是列

API 响应里的 `hasCandidates` **不落库**，必须实时派生：

```sql
EXISTS (SELECT 1 FROM matching_records WHERE request_id = o.request_id) AS has_candidates
```

**为什么不做冗余列**：冗余列会与 `matching_records` 漂移，且容易被误当成状态使用。派生保证一致性。

**语义边界**：`hasCandidates = true` 只表示「系统算出了候选」，订单状态**仍然是 `PENDING`**，`carrier_user_id` **仍然为 `NULL`**。它只用于界面显示提示，**不参与任何状态流转判断**。

### 3.4 枚举取值表

| 枚举 | 取值 | 说明 |
|---|---|---|
| `parcel_type` | `DOCUMENT` / `ELECTRONICS` / `FOOD` / `APPAREL` / `GENERAL` | 包裹品类 |
| `special_handling` | `NO_FRAGILE` / `NO_HEAT` / `NO_LIQUID` / `KEEP_UPRIGHT` | 数组，可空。表示**该包裹不能承受的条件** |
| `restrictions`（路线） | 同上四项 | 数组，可空。表示**该路线不能承运的条件** |
| `transport_mode` | `car` / `motorcycle` / `van` / `bicycle` / `walking` | 运输方式 |
| `status` | `PENDING` / `ACCEPTED` / `PICKED_UP` / `IN_TRANSIT` / `DELIVERED` / `CANCELLED` | 订单状态，**只有这六个** |

---

## 4. 鉴权与授权

### 4.1 JWT 规范

| 项 | 要求 |
|---|---|
| 算法 | HS256（对称）。**禁止**接受 `alg: none`，必须显式校验算法 |
| 签名密钥 | 从环境变量读取（如 `JWT_SECRET`），**不得硬编码**，长度 ≥ 32 字节 |
| 有效期 | 24 小时（`exp = iat + 86400`） |
| 签发时机 | 仅在 `POST /auth/login` 成功时签发 |

Claim 结构：

```json
{
  "sub": "1",
  "iat": 1796083200,
  "exp": 1796169600,
  "jti": "9f2c1e7a-4b3d-4c8e-9a10-5b6c7d8e9f01"
}
```

| Claim | 必填 | 说明 |
|---|---|---|
| `sub` | 是 | 用户 ID，十进制字符串。**唯一的身份来源** |
| `iat` | 是 | 签发时间戳 |
| `exp` | 是 | 过期时间戳 |
| `jti` | 是 | 令牌唯一 ID，用于可选的黑名单 |

**JWT 里不得放**：密码、密码哈希、邮箱、显示名、是否管理员。需要这些信息时按 `sub` 查库。

### 4.2 校验流程（每个受保护接口必须完整执行）

1. 读取 `Authorization: Bearer <token>`。缺失或格式不符 → **401 `UNAUTHENTICATED`**
2. 校验签名与算法。失败 → **401 `UNAUTHENTICATED`**
3. 校验 `exp`。过期 → **401 `UNAUTHENTICATED`**
4. 按 `sub` 查用户。用户不存在 → **401 `UNAUTHENTICATED`**
5. 进入业务鉴权：判断「该用户与目标资源的关系」。**查看类不满足 → 404**（`REQUEST_NOT_FOUND` / `ORDER_NOT_FOUND`，与「不存在」共用）；**写操作关系不对 → 403**（各接口具体码）。分界见 §4.3

### 4.3 401 / 403 / 404 的分界（实现方最容易混淆）

| 情况 | 状态码 | 错误码 | 客户端行为 |
|---|---|---|---|
| 没有 token / token 无效 / token 过期 | **401** | `UNAUTHENTICATED` | 清本地会话，回登录页 |
| 有有效 token，但**查看**一条与己无关的记录 | **404** | `REQUEST_NOT_FOUND` / `ORDER_NOT_FOUND` | 显示「找不到」 |
| 有有效 token，但**对这条记录做写操作而关系不对** | **403** | `CANNOT_ACCEPT_OWN_REQUEST` / `NOT_ASSIGNED_CARRIER` / `NOT_ORDER_SENDER` | **留在原页**，提示无权，**不清会话** |
| 有有效 token，且是管理员接口但该用户非管理员 | **403** | `ADMIN_ONLY` | 提示无权 |

> **403 绝不可返回成 401。** 401 会让客户端把用户踢下线，而 403 只是「你没这条订单的权限」，用户仍是正常登录状态。

> **「查看」与「写操作」要分开定状态码，这不是笔误。**
>
> **查看**用 404：403 等于确认「这个记录存在，只是你不能看」，攻击者拿到 403 就知道
> 猜中了一个真实 ID，可以继续枚举、统计、推断业务量。404 把「不存在」与「无权」压成
> 同一个响应，拿不到额外信息。代价是排障分不清「ID 写错」和「没权限」—— 用服务端日志的
> trace id 区分，不要把区别暴露在响应里。
>
> **写操作用 403**：这些码（`CANNOT_ACCEPT_OWN_REQUEST` / `NOT_ASSIGNED_CARRIER` /
> `NOT_ORDER_SENDER`）描述的是「**你与这单的关系不对**」，不是「这条记录存不存在」。
> 而且它们各自有独立的用户可理解语义（不能接自己的单 / 你不是被指派的承运方 / 你不是寄件方），
> 压成 404 会让用户以为订单消失了。

### 4.4 绝不可信客户端的字段（安全底线）

以下字段**必须**由服务端从 JWT 或数据库派生，**绝不接受客户端提供**：

| 字段 | 正确来源 | 若客户端提交了怎么办 |
|---|---|---|
| `sender_user_id` | JWT 的 `sub` | **忽略**，不得采用 |
| `carrier_user_id` | `POST .../accept` 成功时写入的 JWT `sub` | **忽略**，不得采用 |
| `is_admin` | `users.is_admin` 列 | **忽略**，不得采用 |
| `order_id` / `request_id` | 数据库自增 | **忽略**客户端传入值 |
| `score` / `detour_meters` / `time_window_fit` | 服务端匹配算法算出 | **忽略** |
| `status`（创建时） | 固定写 `PENDING` | **忽略**；创建即 `PENDING`，不经任何入口可指定 |
| `suggested_price_cents` | 服务端价格推荐算出 | **忽略**客户端自报价对建议价的影响 |

**实现要求（三层防线）**：

1. **DTO 层**：请求 DTO 里**根本不存在**这些字段。反序列化时多余字段被丢弃（配置 `FAIL_ON_UNKNOWN_PROPERTIES = false`），不会绑定到任何属性。
2. **Service 层**：写库时显式从 `Authentication` 取 `userId`，不读任何请求体字段。
3. **测试层**：必须有一条测试，构造带 `senderUserId` 的请求，断言落库的 `sender_user_id` 仍等于 JWT 里的用户，且**不等于**请求体里那个值。

> 这一条的严重性：客户端能改身份 = 能替别人下单、能抢别人的单。这是**越权漏洞**，不是风格问题。

### 4.5 权限矩阵

| 接口 | 匿名 | 登录用户 | 资源关系要求 | Admin |
|---|---|---|---|---|
| `POST /auth/register` | ✅ | — | — | — |
| `POST /auth/login` | ✅ | — | — | — |
| `POST /delivery-requests` | ❌ 401 | ✅ | — | ❌ 403 |
| `POST /routes` | ❌ 401 | ✅ | — | ❌ 403 |
| `GET /delivery-requests/available` | ❌ 401 | ✅ | 服务端排除自己的请求 | ❌ 403 |
| `GET /delivery-requests/{id}` | ❌ 401 | ✅ | 必须是该请求的 sender 或该订单的 carrier | ✅ 只读 |
| `POST /delivery-requests/{id}/accept` | ❌ 401 | ✅ | 必须**不是** sender | ❌ 403 |
| `PATCH /orders/{id}/status` | ❌ 401 | ✅ | 必须是该订单**被指派的 carrier** | ❌ 403 |
| `POST /orders/{id}/cancel` | ❌ 401 | ✅ | 必须是该订单的 **sender** | ❌ 403 |
| `GET /orders/mine` | ❌ 401 | ✅ | 只能看到自己参与的订单 | ❌ 403 |

---

## 5. 通用约定

### 5.1 字段命名

| 层 | 命名 | 示例 |
|---|---|---|
| JSON（HTTP 层） | **camelCase** | `orderId`、`carrierId`、`hasCandidates` |
| 数据库列 | `snake_case` | `order_id`、`carrier_user_id` |

映射在 DTO 层完成（如 Jackson `@JsonProperty`）。**不要**用全局 `SNAKE_CASE` 命名策略，避免同一字段两种写法导致契约漂移。

### 5.2 ID 格式

**本规范不规定 ID 的具体字符串格式。** 实现方可用自增整数的字符串形式（如 `"1001"`），只要：

- 在 JSON 里以**字符串**类型返回（避免 JS 大整数精度问题）
- 全局唯一且不可猜测

### 5.3 时间格式

- 一律 ISO 8601，UTC，带 `Z` 后缀：`"2026-12-01T02:15:00Z"`
- 精确到秒即可；如用毫秒，格式为 `"2026-12-01T02:15:00.000Z"`
- **禁止**返回本地时区偏移或 Unix 时间戳数字
- 服务端内部统一存 UTC

### 5.4 金额格式

金额用**整数分**，杜绝浮点误差：

```json
{ "cents": 1850, "currencyCode": "MYR" }
```

| 字段 | 类型 | 说明 |
|---|---|---|
| `cents` | integer | 最小货币单位。`1850` 表示 `RM 18.50`。必须 ≥ 0 |
| `currencyCode` | string | 固定 `"MYR"` |

**禁止**用浮点数表示金额。`18.50` 这种写法在本规范里不合法。

### 5.5 距离与时长

| 类型 | 结构 | 约束 |
|---|---|---|
| 距离 | `{ "meters": 8450 }` | **必须 > 0**。**禁止用 0 表示失败** |
| 时长 | `{ "seconds": 1620 }` | 必须 > 0 |
| 坐标 | `{ "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" }` | 纬度 [-90,90]，经度 [-180,180]；`label` 可选 |

> 「用 0 兜底」是本项目明令禁止的写法。路线服务失败时**不产生距离对象**，绝不用 `0` 占位——否则匹配分数会全部算错。

### 5.6 分页

所有列表接口返回统一分页信封：

```json
{
  "items": [
    { "orderId": "1", "requestId": "1", "status": "PENDING" }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 1
}
```

> `items` 元素的完整结构见 §5.6.1。空结果时 `items` 为 `[]`、`total` 为 `0`。

#### 5.6.1 列表项结构

列表接口（`GET /delivery-requests/available`、`GET /orders/mine`）的 `items` 元素 = **订单摘要字段** + **`request` 子对象**：

| 字段 | 类型 | 说明 |
|---|---|---|
| `orderId` | string | 订单 ID |
| `requestId` | string | 请求 ID |
| `status` | string | 六个状态值之一 |
| `hasCandidates` | boolean | 派生标志 |
| `carrierId` | string \| null | `PENDING` 时为 `null` |
| `senderId` | string | 服务端派生 |
| `createdAt` | string | ISO 8601 UTC |
| `suggestedPrice` | object \| null | `{cents, currencyCode}` |
| `request` | object | 请求实体，结构见 §7.3 的 `request` |
| `totalAmount` | object \| null | **订单金额** `{cents, currencyCode}`，口径同 §5.4。产品 §6.2 明确要求；承运方侧同名，**不得叫 `earnings`**。**`PENDING` 时必为 `null`**，逐状态取值见下方「`totalAmount` 的取值口径」 |
| `deliveredAt` | string \| null | 送达时刻，ISO 8601。未送达为 `null`（字段必有，值可空） |

> **`totalAmount` 与 `deliveredAt` 为什么必须有（T198 补）**
>
> 产品 `docs/product/MODULES/M-11-订单历史.md` §6.2 把两者列为列表响应**必备**：
> `totalAmount` 是卡片上的金额，`deliveredAt` 是「Delivered on …」副文案的数据源。
>
> 承运方的月收益也依赖它们：`suggestedPrice` 是**建议价**且可空，
> 拿它加总会把「还没定的价」算成收入；`createdAt` 是下单时刻，
> 按它归月会把 11 月下单、12 月送达的单算进 11 月 —— 而钱是送达时才该算挣到。
>
> 这两个字段在库里都有（见 §3.1 的 `orders` 表），此前只是没在本接口暴露。

> **与附录 C 的关系（别误读成矛盾）**：附录 C 的「订单摘要」= 上表**前 8 个字段**，
> 那是被多处复用的子集，结构在哪里都一致。**列表项 = 订单摘要 + `request` + `totalAmount` + `deliveredAt`**，
> 共 11 个键。`totalAmount` / `deliveredAt` 不属于「订单摘要」这个子集，所以附录 C 里没有它们是对的。
> 判断列表项是否合规，只看本节这 11 个键，不要拿附录 C 的 8 个去比。
>
> **`totalAmount` 的取值口径（T302 定）**
>
> `totalAmount` 表示**这笔订单已经确定的金额**，不是估价。取值规则：
>
> 1. `totalAmount` **非空** ⟺ 订单已有承运方归属（`carrier_user_id IS NOT NULL`）**且**该订单已定价（`suggested_price_cents IS NOT NULL`）
> 2. 非空时，取值恒等于 `suggested_price_cents`
>
> | `status` | `totalAmount` | 为什么 |
> |---|---|---|
> | `PENDING` | **`null`** | 尚无承运方，金额还没和任何人确定；此时 `suggestedPrice` 只是系统的建议 |
> | `ACCEPTED` | 等于 `suggestedPrice` | 承运方接受即视为接受该报价，金额自此确定 |
> | `PICKED_UP` | 等于 `suggestedPrice` | 同上 |
> | `IN_TRANSIT` | 等于 `suggestedPrice` | 同上 |
> | `DELIVERED` | 等于 `suggestedPrice` | 同上 |
> | `CANCELLED` | **`null`** | 订单终止、`carrier_user_id` 已按 §8.3 置空，没有成交金额；原报价仍可从 `suggestedPrice` 读到 |
>
> **为什么 `PENDING` 不用 `suggestedPrice` 顶替**：那会把「系统估的价」变成「双方已定的价」。§5.5 已经立过同一条规矩（禁止用 `0` 表示失败），这里是同一个错误在金额上的版本 —— 承运方月收益若拿它加总，就会把还没定的价算成收入。
>
> **为什么用「字段必有、值可空」而不是「键缺省」**：与 `deliveredAt` 保持一致；更重要的是「键缺失」和「值为 `null`」对客户端是两件事 —— 前者是服务端没实现这个字段，后者是这一单确实还没有金额。混用会让客户端无法区分「契约没兑现」与「业务上暂无值」。
>
> **与 `suggestedPrice` 的关系**：本期两者同源（都取 `orders.suggested_price_cents`），因为契约里没有议价环节，承运方接受的就是建议价。区别在语义与可空性：`suggestedPrice` 是「系统估的」，任何时候都可能存在；`totalAmount` 是「这单已定的金额」，只在有承运方且已定价时才有。将来若引入议价或实收金额，`totalAmount` 独立取值，`suggestedPrice` 语义不变。
>
> **边界情形**：若创建时路线服务失败导致 `suggested_price_cents` 为 `NULL`（见 §7.3），该单即使进入 `ACCEPTED` / `DELIVERED`，`totalAmount` 仍为 `null`。客户端**不得把它当 `0`**，也不得用 `suggestedPrice` 顶替 —— 应显式提示该单金额未知。

`PENDING` 态示例（`GET /orders/mine` 的一条 item，省略 `request` 子对象）：

```json
{
  "orderId": "1",
  "requestId": "1",
  "status": "PENDING",
  "hasCandidates": true,
  "carrierId": null,
  "senderId": "1",
  "createdAt": "2026-12-01T02:15:00Z",
  "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" },
  "totalAmount": null,
  "deliveredAt": null
}
```

`ACCEPTED` 态示例：

```json
{
  "orderId": "2",
  "requestId": "2",
  "status": "ACCEPTED",
  "hasCandidates": true,
  "carrierId": "2",
  "senderId": "1",
  "createdAt": "2026-12-01T03:40:00Z",
  "suggestedPrice": { "cents": 2400, "currencyCode": "MYR" },
  "totalAmount": { "cents": 2400, "currencyCode": "MYR" },
  "deliveredAt": null
}
```

> 两个示例的时间与金额都取自 §7.3 / §7.10 的既有样例，没有新造时间值或金额。

| 字段 | 类型 | 约束 |
|---|---|---|
| `items` | array | 可为空数组。**空数组不是错误** |
| `page` | integer | ≥ 1，从 1 开始 |
| `pageSize` | integer | 1 ≤ pageSize ≤ **20**（硬上限，服务端强制） |
| `total` | integer | 满足条件的总条数，≥ 0 |

**请求分页参数**：`page`（默认 1）、`pageSize`（默认 20）。**`pageSize > 20` 时服务端强制截断为 20**，不返回错误。

### 5.7 统一错误信封

**所有 4xx / 5xx 响应体都是这一种结构**，无例外：

```json
{
  "status": 409,
  "code": "ORDER_ALREADY_ACCEPTED",
  "message": "Another carrier has already accepted this request.",
  "currentState": "ACCEPTED"
}
```

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `status` | integer | 是 | 与 HTTP 状态码完全一致 |
| `code` | string | 是 | 稳定错误码，**机器判断只认这个**。不得随文案改动 |
| `message` | string | 是 | 面向用户的安全文案。**不得含堆栈、类名、SQL、文件路径、内部主机名** |
| `fieldErrors` | array | 否（仅 400） | 逐字段错误，见下 |
| `currentState` | string | 否（仅 409） | 订单当前真实状态，六个值之一 |

`fieldErrors` 元素结构：

```json
{ "field": "expectedPickupWindow.start", "message": "Pickup window cannot start in the past." }
```

- `field` 用**点号路径**指向具体字段：`pickup.latitude`、`destination.longitude`、`expectedPickupWindow.start`
- 数组字段用方括号：`specialHandling[0]`
- 只有一个字段错误时也返回数组，**不要退化成单个对象**

### 5.8 状态码语义（全系统统一）

| 码 | 含义 | 客户端典型处理 |
|---|---|---|
| **200** | 请求成功 | 渲染数据 |
| **201** | 资源已创建 | 跳详情 |
| **400** | 字段/格式非法 | 逐字段提示，**保留用户已填内容** |
| **401** | 未认证 / token 无效或过期 | 清会话，回登录 |
| **403** | 有身份但**对这条记录做写操作而关系不对**（不能接自己的单 / 不是被指派承运方 / 不是寄件方） | 提示无权，**不清会话** |
| **404** | 资源不存在，**或与己无关（无权查看）** —— 两种刻意不区分 | 提示已不存在，回列表 |
| **409** | 状态冲突（被抢占、非法流转、终态回退） | **刷新为最新状态**，不重发原请求 |
| **500** | 未预期异常 | 通用提示 + 重试。**不暴露内部细节** |
| **503** | 外部依赖不可用（路线服务） | 可重试 |

#### 5.8.1 500 响应的强制要求

任何接口都可能返回 500。响应体如下，**全系统唯一一种形式**：

```json
{
  "status": 500,
  "code": "INTERNAL_ERROR",
  "message": "Something went wrong. Please retry."
}
```

**必须做到**：

1. `message` 是固定文案，**不得**拼接异常信息。禁止 `"message": "NullPointerException at OrderService.java:87"` 这类写法。
2. 响应体**不得**包含：Java 堆栈、类名全限定名、SQL 语句、表名、文件路径、主机名、内部服务地址、数据库连接串。
3. 触发条件：未捕获的运行时异常、数据库连接失败、外部依赖返回畸形数据且无法降级、死锁重试 2 次仍失败。
4. 完整异常必须记入**服务端日志**（含 traceId），但不返回给客户端。

**必测用例**：构造一个必然抛异常的场景（如注入会抛 `RuntimeException` 的 mock 依赖），断言：

- HTTP 状态码 = 500
- 响应体 `code` = `INTERNAL_ERROR`
- 响应体**逐字节等于**上面的样例（用快照锁定）
- 响应体不含 `Exception`、`java.`、`SELECT`、`/` 路径等字样

### 5.9 字段通用校验规则

| 类型 | 规则 |
|---|---|
| 字符串 | 去首尾空白后校验长度；长度上限按各字段定义 |
| 邮箱 | 长度 ≤ 254，必须匹配 `^[^@\s]+@[^@\s]+\.[^@\s]+$`，存储前转小写 |
| 密码 | 长度 8–64，至少含一个字母与一个数字。**只在服务端哈希后存库，绝不回传** |
| 整数 | 必须为整数，拒绝小数（`1.5` → 400） |
| 布尔 | 必须是 JSON `true` / `false`，拒绝 `"true"` 字符串 |
| 数组 | 元素类型必须一致；超出枚举值 → 400 |
| 时间 | 必须是 ISO 8601 UTC；不是则 → 400 |

---

## 6. 订单状态机

### 6.1 状态枚举（只有六个值）

| 值 | 含义 | 终态 |
|---|---|---|
| `PENDING` | 请求已创建，尚无承运方归属 | 否 |
| `ACCEPTED` | 承运方已接受，`carrier_user_id` 已写入 | 否 |
| `PICKED_UP` | 货物已被取走 | 否 |
| `IN_TRANSIT` | 运输中 | 否 |
| `DELIVERED` | 已送达 | **是** |
| `CANCELLED` | 已取消 | **是** |

> **不存在 `MATCHED`。** 「已匹配」不是订单生命周期的一环，而是派生显示标志 `hasCandidates`。
> **不存在 `COMPLETED`。** 已送达的正确写法是 `DELIVERED`。
>
> 这两个词一旦出现在数据库、代码或响应体里，即为契约违规。`orders.status` 用 MySQL `ENUM` 定义，写入非法值会被数据库直接拒绝。

### 6.2 合法流转表

**只有以下 6 对合法**，其余 30 对全部非法：

| From | To | 谁可以触发 | 接口 |
|---|---|---|---|
| `PENDING` | `ACCEPTED` | 任何**非 sender** 的登录用户 | `POST /delivery-requests/{id}/accept` |
| `PENDING` | `CANCELLED` | 该订单的 **sender** | `POST /orders/{id}/cancel` |
| `ACCEPTED` | `PICKED_UP` | 该订单**被指派的 carrier** | `PATCH /orders/{id}/status` |
| `ACCEPTED` | `CANCELLED` | 该订单的 **sender** | `POST /orders/{id}/cancel` |
| `PICKED_UP` | `IN_TRANSIT` | 该订单**被指派的 carrier** | `PATCH /orders/{id}/status` |
| `IN_TRANSIT` | `DELIVERED` | 该订单**被指派的 carrier** | `PATCH /orders/{id}/status` |

### 6.3 明确的非法流转（必须返回 409）

| 情况 | 示例 | 返回 |
|---|---|---|
| 从终态再流转 | `DELIVERED → ACCEPTED`、`CANCELLED → PENDING` | 409 `ILLEGAL_STATUS_TRANSITION` |
| 跳步 | `PENDING → PICKED_UP`、`ACCEPTED → DELIVERED` | 409 `ILLEGAL_STATUS_TRANSITION` |
| 回退 | `IN_TRANSIT → ACCEPTED` | 409 `ILLEGAL_STATUS_TRANSITION` |
| 同状态空操作 | `ACCEPTED → ACCEPTED` | 409 `ILLEGAL_STATUS_TRANSITION` |
| 取件后取消 | `PICKED_UP → CANCELLED`、`IN_TRANSIT → CANCELLED` | 409 `CANCELLATION_NOT_ALLOWED` |

> **同状态视为非法**，不是幂等成功。理由是：承运方重复点「已取件」应得到明确反馈，而不是静默成功。

### 6.4 承运方没有退出路径

**承运方接受任务后不能取消。** 唯一的取消入口 `POST /orders/{id}/cancel` 只对 sender 开放。

承运方想退出，走的是「**不接受**」而不是「接了再退」。理由：本期支付是线下现金、无仲裁机制，接受后再退是纠纷源头。

### 6.5 状态历史

每次状态变更（含取消）必须在**同一事务内**向 `order_status_history` **追加**一条记录：

```
history(actor_user_id, from_status, to_status, note, created_at)
```

- 只 INSERT，**永不 UPDATE / DELETE**
- 取消是写 `to_status = 'CANCELLED'` + 一条历史，**不是删除订单行**
- 取消后的订单仍必须能在 `GET /orders/mine` 中查到

---

## 7. 接口契约

### 7.0 接口清单

| # | 方法 + 路径 | 用途 | 成功 | 受控失败 |
|---|---|---|---|---|
| 1 | `POST /auth/register` | 注册 | 201 | 400, 409 |
| 2 | `POST /auth/login` | 登录 | 200 | 400, 401 |
| 3 | `POST /delivery-requests` | 发布寄件请求 | 201 | 400, 401 |
| 4 | `POST /routes` | 发布承运路线 | 201 | 400, 401 |
| 5 | `GET /delivery-requests/available` | 浏览可接任务 | 200 | 401, 503 |
| 6 | `GET /delivery-requests/{id}` | 请求详情 + 匹配结果 | 200 | 401, 404（越权也是 404，不区分） |
| 7 | `POST /delivery-requests/{id}/accept` | 接受任务（抢占） | 200 | 401, 403, 404, 409 |
| 8 | `PATCH /orders/{id}/status` | 更新订单状态 | 200 | 400, 401, 403, 404, 409 |
| 9 | `POST /orders/{id}/cancel` | 取消订单 | 200 | 401, 403, 404, 409 |
| 10 | `GET /orders/mine` | 我的订单 / 历史 | 200 | 401 |
| 11 | `GET /admin/users` | 管理员查看用户 | 200 | 401, 403 |
| 12 | `GET /admin/orders` | 管理员查看订单 | 200 | 401, 403 |

> **本清单之外的路径不存在。** 特别注意：不存在 `POST /logout`（客户端清本地 token 即可）、不存在 `POST /match`（匹配由服务端在创建请求后自动触发）、不存在 `PUT /order/{id}/status`（状态更新是 `PATCH`）。

---

### 7.1 `POST /auth/register` — 注册

**鉴权**：匿名。**成功**：`201`。

#### 请求体

| 字段 | 类型 | 必填 | 校验规则 |
|---|---|---|---|
| `displayName` | string | 是 | 去空白后长度 1–80；不得为纯空白 |
| `email` | string | 是 | 长度 ≤ 254；匹配 `^[^@\s]+@[^@\s]+\.[^@\s]+$`；存库前转小写 |
| `password` | string | 是 | 长度 8–64；至少 1 个字母与 1 个数字 |

```json
{
  "displayName": "Siti Aminah",
  "email": "siti.aminah@example.com",
  "password": "Str0ngPassphrase"
}
```

**服务端必须做**：用 BCrypt（cost ≥ 10）哈希密码后存 `password_hash`。**绝不存明文，绝不回传哈希。**
**`is_admin` 不可由请求指定**，新注册用户一律 `is_admin = 0`。

#### 成功响应 `201`

```json
{
  "userId": "1",
  "displayName": "Siti Aminah",
  "email": "siti.aminah@example.com",
  "isAdmin": false
}
```

| 字段 | 类型 | 说明 |
|---|---|---|
| `userId` | string | 新用户 ID |
| `displayName` | string | 显示名 |
| `email` | string | 归一化后的邮箱 |
| `isAdmin` | boolean | **只读回显**，恒为 `false` |

**响应体绝不含**：`password`、`password_hash`、`token`、任何内部字段。这一条会被测试按字段集逐一断言。

#### 失败响应

`400 VALIDATION_FAILED`：

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "One or more fields are invalid.",
  "fieldErrors": [
    { "field": "email", "message": "Email format is invalid." },
    { "field": "password", "message": "Password must be at least 8 characters." }
  ]
}
```

`409 EMAIL_ALREADY_REGISTERED`：

```json
{
  "status": 409,
  "code": "EMAIL_ALREADY_REGISTERED",
  "message": "This email is already registered. Try signing in instead.",
  "fieldErrors": [
    { "field": "email", "message": "Email already in use." }
  ]
}
```

**并发要求**：邮箱唯一性最终由数据库唯一索引 `uk_users_email` 保证。两个请求同时注册同一邮箱时，一个成功、另一个必须捕获唯一键冲突并返回 `409`，**不得返回 500**。

---

### 7.2 `POST /auth/login` — 登录

**鉴权**：匿名。**成功**：`200`。

#### 请求体

| 字段 | 类型 | 必填 | 校验规则 |
|---|---|---|---|
| `email` | string | 是 | 非空；转小写后查库 |
| `password` | string | 是 | 非空 |

```json
{ "email": "siti.aminah@example.com", "password": "Str0ngPassphrase" }
```

#### 成功响应 `200`

```json
{
  "userId": "1",
  "displayName": "Siti Aminah",
  "token": "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.signature"
}
```

| 字段 | 类型 | 说明 |
|---|---|---|
| `userId` | string | 用户 ID |
| `displayName` | string | 显示名 |
| `token` | string | JWT，见 §4.1 |

#### 失败响应

`400 VALIDATION_FAILED`（字段缺失或为空）：

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "One or more fields are invalid.",
  "fieldErrors": [
    { "field": "email", "message": "Email must not be empty." },
    { "field": "password", "message": "Password must not be empty." }
  ]
}
```

`401 INVALID_CREDENTIALS`：

```json
{
  "status": 401,
  "code": "INVALID_CREDENTIALS",
  "message": "Email or password is incorrect."
}
```

> **防用户枚举（强制要求）**：邮箱不存在与密码错误必须返回**完全相同**的 `401` 响应体与状态码，文案不得区分是哪一项错。`message` 必须是「邮箱或密码错误」这类合并说法。
>
> **实现要求**：邮箱不存在时也要执行一次 BCrypt 校验（对固定的假哈希），使两条路径的响应时间可比，避免通过时间差枚举用户。

---

### 7.3 `POST /delivery-requests` — 发布寄件请求

**鉴权**：必须登录。**成功**：`201`。

#### 请求体

| 字段 | 类型 | 必填 | 校验规则 |
|---|---|---|---|
| `parcelName` | string | 是 | 去空白后长度 1–80 |
| `parcelType` | string | 是 | 枚举：`DOCUMENT`/`ELECTRONICS`/`FOOD`/`APPAREL`/`GENERAL` |
| `weightKg` | integer | 是 | 1 ≤ x ≤ 500 |
| `dimensionsCm` | object | 是 | 见下 |
| `dimensionsCm.length` | integer | 是 | 1 ≤ x ≤ 300 |
| `dimensionsCm.width` | integer | 是 | 1 ≤ x ≤ 300 |
| `dimensionsCm.height` | integer | 是 | 1 ≤ x ≤ 300 |
| `specialHandling` | string[] | 否 | 元素 ∈ `NO_FRAGILE`/`NO_HEAT`/`NO_LIQUID`/`KEEP_UPRIGHT`；≤ 4 项；默认 `[]` |
| `pickup` | object | 是 | 见下 |
| `destination` | object | 是 | 见下 |
| `pickup.latitude` | number | 是 | -90 ≤ x ≤ 90 |
| `pickup.longitude` | number | 是 | -180 ≤ x ≤ 180 |
| `pickup.label` | string | 否 | 长度 ≤ 120 |
| `destination.latitude` | number | 是 | -90 ≤ x ≤ 90 |
| `destination.longitude` | number | 是 | -180 ≤ x ≤ 180 |
| `destination.label` | string | 否 | 长度 ≤ 120 |
| `expectedPickupWindow` | object | 是 | 见下 |
| `expectedPickupWindow.start` | string | 是 | ISO 8601；**必须晚于当前时间** |
| `expectedPickupWindow.end` | string | 是 | ISO 8601；**必须晚于 `start`** |
| `userOfferedPrice` | object | 否 | `{cents, currencyCode}`；**仅供记录，不参与建议价计算** |

**请求体绝不含**：`senderUserId`。身份由服务端从 JWT 的 `sub` 派生。

```json
{
  "parcelName": "Contract envelope",
  "parcelType": "DOCUMENT",
  "weightKg": 1,
  "dimensionsCm": { "length": 30, "width": 22, "height": 3 },
  "specialHandling": ["NO_FRAGILE"],
  "pickup": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
  "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
  "expectedPickupWindow": {
    "start": "2026-12-02T08:00:00Z",
    "end": "2026-12-02T12:00:00Z"
  }
}
```

#### 成功响应 `201`

```json
{
  "request": {
    "requestId": "1",
    "parcelName": "Contract envelope",
    "parcelType": "DOCUMENT",
    "weightKg": 1,
    "dimensionsCm": { "length": 30, "width": 22, "height": 3 },
    "specialHandling": ["NO_FRAGILE"],
    "pickup": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
    "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
    "expectedPickupWindow": {
      "start": "2026-12-02T08:00:00Z",
      "end": "2026-12-02T12:00:00Z"
    },
    "createdAt": "2026-12-01T02:15:00Z"
  },
  "order": {
    "orderId": "1",
    "requestId": "1",
    "status": "PENDING",
    "hasCandidates": false,
    "carrierId": null,
    "senderId": "1",
    "createdAt": "2026-12-01T02:15:00Z",
    "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" }
  },
  "routeStatus": {
    "result": "OK",
    "distance": { "meters": 8450 },
    "duration": { "seconds": 1620 }
  }
}
```

**业务规则（关键）**：

1. **请求与订单在同一事务内创建**：先 INSERT `delivery_requests`，再 INSERT `orders`（`status='PENDING'`、`carrier_user_id=NULL`），再 INSERT 一条 `order_status_history`（`from_status=NULL`, `to_status='PENDING'`）。三者要么全成功，要么全回滚。
2. **订单初始状态固定 `PENDING`**，`hasCandidates` 初始为 `false`。
3. **建议价嵌入此响应**，不提供独立估价接口。`suggestedPrice` 可为 `null`。
4. **匹配在此请求成功后异步或同步触发**，产出写 `matching_records`。**匹配不改变订单状态、不写 `carrier_user_id`。**

#### 路线服务失败时仍返回 `201`

路线服务是**建议价与距离计算的依赖**，不是创建请求的前置条件。**订单必须创建成功，不能丢单**。

```json
{
  "request": {
    "requestId": "7",
    "parcelName": "Boxed books",
    "parcelType": "GENERAL",
    "weightKg": 8,
    "dimensionsCm": { "length": 45, "width": 35, "height": 30 },
    "specialHandling": ["NO_LIQUID"],
    "pickup": { "latitude": 3.0738, "longitude": 101.5183, "label": "Sunway Pyramid" },
    "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
    "expectedPickupWindow": {
      "start": "2026-12-03T09:00:00Z",
      "end": "2026-12-03T13:00:00Z"
    },
    "createdAt": "2026-12-01T07:30:00Z"
  },
  "order": {
    "orderId": "7",
    "requestId": "7",
    "status": "PENDING",
    "hasCandidates": false,
    "carrierId": null,
    "senderId": "1",
    "createdAt": "2026-12-01T07:30:00Z",
    "suggestedPrice": null
  },
  "routeStatus": {
    "result": "FAILED",
    "reason": "TIMEOUT",
    "retryable": true
  }
}
```

`routeStatus.result` **只有两个取值**：`OK` / `FAILED`。刻意不叫 `status`，避免与订单状态混淆。

`reason` 枚举：`TIMEOUT` / `MALFORMED_RESPONSE` / `PROVIDER_UNAVAILABLE` / `QUOTA_EXCEEDED`。

#### 失败响应

`400 VALIDATION_FAILED`：

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "One or more fields are invalid.",
  "fieldErrors": [
    { "field": "parcelName", "message": "Parcel name must not be empty." },
    { "field": "weightKg", "message": "Weight must be greater than 0." },
    { "field": "expectedPickupWindow.start", "message": "Pickup window cannot start in the past." },
    { "field": "pickup.latitude", "message": "Latitude must be between -90 and 90." }
  ]
}
```

`401 UNAUTHENTICATED`：

```json
{ "status": 401, "code": "UNAUTHENTICATED", "message": "Missing or invalid authentication token." }
```

---

### 7.4 `POST /routes` — 发布承运路线

**鉴权**：必须登录。**成功**：`201`。

#### 请求体

| 字段 | 类型 | 必填 | 校验规则 |
|---|---|---|---|
| `origin` | object | 是 | 结构同坐标 |
| `destination` | object | 是 | 结构同坐标 |
| `departureTime` | string | 是 | ISO 8601；必须 ≥ 当前时间 |
| `arrivalWindow` | object | 是 | 见下 |
| `arrivalWindow.start` | string | 是 | 必须 ≥ `departureTime` |
| `arrivalWindow.end` | string | 是 | 必须 > `arrivalWindow.start` |
| `transportMode` | string | 是 | 枚举：`car`/`motorcycle`/`van`/`bicycle`/`walking` |
| `capacityLiters` | integer | 是 | 1 ≤ x ≤ 5000 |
| `restrictions` | string[] | 否 | 元素 ∈ 四个处理项；默认 `[]` |

**请求体绝不含**任何用户 ID 字段，归属由 JWT 派生。

```json
{
  "origin": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
  "destination": { "latitude": 2.7456, "longitude": 101.7072, "label": "KLIA Terminal 1" },
  "departureTime": "2026-12-02T08:30:00Z",
  "arrivalWindow": { "start": "2026-12-02T09:15:00Z", "end": "2026-12-02T10:30:00Z" },
  "transportMode": "car",
  "capacityLiters": 120,
  "restrictions": ["NO_FRAGILE", "NO_LIQUID"]
}
```

#### 成功响应 `201`

```json
{
  "routeId": "1",
  "origin": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
  "destination": { "latitude": 2.7456, "longitude": 101.7072, "label": "KLIA Terminal 1" },
  "departureTime": "2026-12-02T08:30:00Z",
  "arrivalWindow": { "start": "2026-12-02T09:15:00Z", "end": "2026-12-02T10:30:00Z" },
  "transportMode": "car",
  "capacityLiters": 120,
  "restrictions": ["NO_FRAGILE", "NO_LIQUID"]
}
```

同一账号可发布多条路线，互不覆盖，均可作为匹配候选来源。

#### 失败响应

`400 VALIDATION_FAILED`：

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "One or more fields are invalid.",
  "fieldErrors": [
    { "field": "capacityLiters", "message": "Capacity must be greater than 0." },
    { "field": "departureTime", "message": "Departure time must be earlier than arrival time." },
    { "field": "destination.longitude", "message": "Longitude must be between -180 and 180." }
  ]
}
```

`401 UNAUTHENTICATED`：同 §7.3。

---

### 7.5 `GET /delivery-requests/available` — 浏览可接任务

**鉴权**：必须登录。**成功**：`200`。

#### 查询参数

| 参数 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `page` | integer | 否 | 1 | ≥ 1 |
| `pageSize` | integer | 否 | 20 | 1–20，超过截断为 20 |

#### 成功响应 `200`

```json
{
  "items": [
    {
      "orderId": "1",
      "requestId": "1",
      "status": "PENDING",
      "hasCandidates": true,
      "carrierId": null,
      "senderId": "2",
      "createdAt": "2026-12-01T02:15:00Z",
      "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" },
      "totalAmount": null,
      "deliveredAt": null,
      "request": {
        "requestId": "1",
        "parcelName": "Contract envelope",
        "parcelType": "DOCUMENT",
        "weightKg": 1,
        "dimensionsCm": { "length": 30, "width": 22, "height": 3 },
        "specialHandling": ["NO_FRAGILE"],
        "pickup": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
        "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
        "expectedPickupWindow": {
          "start": "2026-12-02T08:00:00Z",
          "end": "2026-12-02T12:00:00Z"
        },
        "createdAt": "2026-12-01T02:15:00Z"
      }
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 1
}
```

#### 空结果 `200`（正常业务结果）

```json
{ "items": [], "page": 1, "pageSize": 20, "total": 0 }
```

> **空数组不是错误。** 表示当前没有可接的任务。**必须返回 `200`，不得返回 404 或 204。**

#### 过滤规则（服务端必须执行）

返回集必须满足**全部**条件：

1. `orders.status = 'PENDING'`
2. `orders.carrier_user_id IS NULL`
3. **`orders.sender_user_id <> 当前用户ID`** —— 自己的请求 100% 排除，不是靠客户端过滤
4. 按 `created_at DESC` 排序

> 第 3 条是硬要求：如果服务端没排除，客户端就得自己过滤，一旦客户端漏了就会出现「自己接自己的单」。这是评审必查项。

#### 失败响应

`401 UNAUTHENTICATED`：同 §7.3。

`503 ROUTE_SERVICE_UNAVAILABLE`（路线服务不可用，无法计算距离）：

```json
{
  "status": 503,
  "code": "ROUTE_SERVICE_UNAVAILABLE",
  "message": "Route calculation is temporarily unavailable. Please retry."
}
```

> 这个 503 与「空结果」**语义完全不同**：空结果是「确实没有任务」，503 是「系统现在算不出来」。客户端对前者显示空态、对后者显示重试按钮。

---

### 7.6 `GET /delivery-requests/{id}` — 请求详情 + 匹配结果

**鉴权**：必须登录。**权限**：必须是该请求的 `sender` 或该订单的 `carrier`；Admin 可只读。**成功**：`200`。

#### 路径参数

| 参数 | 类型 | 说明 |
|---|---|---|
| `id` | string | `requestId` |

#### 成功响应 `200` — 形态一：有候选

```json
{
  "request": {
    "requestId": "1",
    "parcelName": "Contract envelope",
    "parcelType": "DOCUMENT",
    "weightKg": 1,
    "dimensionsCm": { "length": 30, "width": 22, "height": 3 },
    "specialHandling": ["NO_FRAGILE"],
    "pickup": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
    "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
    "expectedPickupWindow": {
      "start": "2026-12-02T08:00:00Z",
      "end": "2026-12-02T12:00:00Z"
    },
    "createdAt": "2026-12-01T02:15:00Z"
  },
  "order": {
    "orderId": "1",
    "requestId": "1",
    "status": "PENDING",
    "hasCandidates": true,
    "carrierId": null,
    "senderId": "1",
    "createdAt": "2026-12-01T02:15:00Z",
    "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" }
  },
  "matchResult": {
    "type": "CANDIDATES",
    "evaluatedAt": "2026-12-01T02:16:10Z",
    "candidates": [
      {
        "requestId": "1",
        "carrierId": "2",
        "score": 0.87,
        "detour": { "meters": 1200 },
        "timeWindowFit": 0.92
      },
      {
        "requestId": "1",
        "carrierId": "3",
        "score": 0.74,
        "detour": { "meters": 3100 },
        "timeWindowFit": 0.81
      }
    ],
    "candidateLimit": 20
  },
  "routeStatus": {
    "result": "OK",
    "distance": { "meters": 8450 },
    "duration": { "seconds": 1620 }
  }
}
```

| 字段 | 类型 | 约束 |
|---|---|---|
| `candidates[].score` | number | 0.0–1.0，保留 4 位小数 |
| `candidates[].detour` | object | `meters` 必须 > 0 |
| `candidates[].displayName` | string | 承运方姓名（**T210 补**，见下） |
| `candidates[].vehicleModel` | string | 车型，如 `Cold Van` |
| `candidates[].plateNumber` | string | 车牌，如 `WQK 8184` |
| `candidates[].matchPercent` | integer | 0–100，**展示用百分比**。`score` 是 0.0–1.0 的原始分，两者都要给 |
| `candidates[].priceRM` | object | `{cents, currencyCode}`，该候选的报价 |
| `candidates[].etaMinutes` | integer | 到取件点的预计分钟数 |
| `candidates[].timeWindowFit` | number | 0.0–1.0 |
| `candidateLimit` | integer | 候选集上限，默认 20 |

> **为什么候选必须带上承运方的展示字段（T210 补）**
>
> 产品 `docs/product/MODULES/M-08-智能匹配与建议价.md` M-08-07 明确要求
> 候选卡片显示「姓名、车牌、18 min away、96% match、RM 189」。
>
> 而接口清单里**没有** `GET /carriers/{id}` —— 客户端拿不到承运方资料，
> **无法自行 join**。这些字段只能由本接口一并返回。
>
> `score`（0.0–1.0）与 `matchPercent`（0–100）两个都要：
> 前者用于排序与阈值判定，后者直接上屏。让客户端乘 100 会引入
> 「谁负责四舍五入」的歧义，而这个数字用户会盯着看。

候选必须按 `score` **严格降序**；同分时按 `carrierId` 升序保证稳定次序。

#### 成功响应 `200` — 形态二：无合格候选（**正常业务结果**）

```json
{
  "request": {
    "requestId": "7",
    "parcelName": "Boxed books",
    "parcelType": "GENERAL",
    "weightKg": 8,
    "dimensionsCm": { "length": 45, "width": 35, "height": 30 },
    "specialHandling": ["NO_LIQUID"],
    "pickup": { "latitude": 3.0738, "longitude": 101.5183, "label": "Sunway Pyramid" },
    "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
    "expectedPickupWindow": {
      "start": "2026-12-03T09:00:00Z",
      "end": "2026-12-03T13:00:00Z"
    },
    "createdAt": "2026-12-01T07:30:00Z"
  },
  "order": {
    "orderId": "7",
    "requestId": "7",
    "status": "PENDING",
    "hasCandidates": false,
    "carrierId": null,
    "senderId": "1",
    "createdAt": "2026-12-01T07:30:00Z",
    "suggestedPrice": null
  },
  "matchResult": {
    "type": "NO_ELIGIBLE_CANDIDATE",
    "evaluatedAt": "2026-12-01T07:31:05Z",
    "evaluatedCandidateCount": 6,
    "rejectedByHardFilter": {
      "INSUFFICIENT_CAPACITY": 4,
      "GOODS_RESTRICTION": 1,
      "TIME_WINDOW_UNSATISFIABLE": 1
    }
  },
  "routeStatus": {
    "result": "OK",
    "distance": { "meters": 15200 },
    "duration": { "seconds": 2400 }
  }
}
```

**语义**：系统**正常算过了**，硬过滤把 6 个候选全部淘汰。

- HTTP **200**，不是 4xx/5xx
- **不含 `retryable` 字段**，因为这不是失败
- 客户端应渲染空态 + 「放宽条件」/「稍后再试」/「取消请求」
- **绝不可映射成任何错误码**

注意此时 `routeStatus.result` 仍是 `OK` —— **路线算出来了，只是没人顺路**。这是两个独立的判断。

#### 成功响应 `200` — 形态三：路线服务失败（**可重试故障**）

```json
{
  "request": {
    "requestId": "7",
    "parcelName": "Boxed books",
    "parcelType": "GENERAL",
    "weightKg": 8,
    "dimensionsCm": { "length": 45, "width": 35, "height": 30 },
    "specialHandling": ["NO_LIQUID"],
    "pickup": { "latitude": 3.0738, "longitude": 101.5183, "label": "Sunway Pyramid" },
    "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
    "expectedPickupWindow": {
      "start": "2026-12-03T09:00:00Z",
      "end": "2026-12-03T13:00:00Z"
    },
    "createdAt": "2026-12-01T07:30:00Z"
  },
  "order": {
    "orderId": "7",
    "requestId": "7",
    "status": "PENDING",
    "hasCandidates": false,
    "carrierId": null,
    "senderId": "1",
    "createdAt": "2026-12-01T07:30:00Z",
    "suggestedPrice": null
  },
  "matchResult": {
    "type": "ROUTE_SERVICE_FAILED",
    "reason": "TIMEOUT",
    "retryable": true,
    "failedAt": "2026-12-01T07:31:05Z",
    "attemptCount": 2
  },
  "routeStatus": {
    "result": "FAILED",
    "reason": "TIMEOUT",
    "retryable": true
  }
}
```

**语义**：系统**没算出来**（外部依赖故障）。

- HTTP **200**（服务端成功返回了一个「匹配结果对象」）
- `retryable: true`
- **不得退化成空数组**
- **不得把距离写成 0**（响应里根本不出现 `distance` 字段）
- 客户端应渲染错误态 + 「重试」

#### 三种形态的判别式

| 维度 | 形态一 | 形态二 | 形态三 |
|---|---|---|---|
| `matchResult.type` | `CANDIDATES` | `NO_ELIGIBLE_CANDIDATE` | `ROUTE_SERVICE_FAILED` |
| 是否错误 | 否 | **否** | 是 |
| `retryable` | 不出现 | **不出现** | `true` |
| 有无 `distance` | 有 | 有 | **无** |
| 客户端主操作 | 查看候选 | 放宽条件 | 重试 |

> **实现方必须用 `type` 判别，不得用「数组是否为空」判断。** 把形态二和形态三合并成「返回空数组」是本规范明确禁止的写法——用户会看到「没有顺路的人」，而实际是系统挂了。

#### 失败响应

`404 REQUEST_NOT_FOUND` —— **「请求不存在」与「无权查看」共用这一个响应，刻意不区分**：

```json
{ "status": 404, "code": "REQUEST_NOT_FOUND", "message": "This delivery request no longer exists." }
```

> 与该请求无关的用户看到的也是这个 404，不是 403。理由见 §4.3：
> 403 会确认「这个 ID 真实存在」，可被用来枚举。**`message` 也必须两件事共用同一句**，
> 否则换个文案就把区别泄露回去了。

---

### 7.7 `POST /delivery-requests/{id}/accept` — 接受任务（抢占）

**鉴权**：必须登录。**成功**：`200`。**这是本系统唯一的抢占操作，并发要求见 §8.1。**

#### 路径参数

| 参数 | 类型 | 说明 |
|---|---|---|
| `id` | string | `requestId` |

#### 请求体

**空**。承运方身份由 JWT 派生，**不得**在请求体里传 `carrierUserId`。

#### 成功响应 `200`

```json
{
  "orderId": "1",
  "carrierId": "2",
  "senderId": "1",
  "status": "ACCEPTED"
}
```

| 字段 | 类型 | 说明 |
|---|---|---|
| `orderId` | string | 订单 ID |
| `carrierId` | string | **必非空**，为当前 JWT 的用户 ID |
| `senderId` | string | 该订单的寄件方 |
| `status` | string | 固定 `ACCEPTED` |

#### 业务规则（三条必须同时满足）

1. 订单当前 `status = 'PENDING'` 且 `carrier_user_id IS NULL`
2. 当前用户 **不是** `sender_user_id`
3. 写入 `carrier_user_id` **只发生一次**，此后任何路径都不可修改

#### 失败响应

`403 CANNOT_ACCEPT_OWN_REQUEST`（自己的单）：

```json
{
  "status": 403,
  "code": "CANNOT_ACCEPT_OWN_REQUEST",
  "message": "This request was created by you. You cannot carry your own parcel."
}
```

`404 REQUEST_NOT_FOUND`：

```json
{ "status": 404, "code": "REQUEST_NOT_FOUND", "message": "This delivery request no longer exists." }
```

`409 ORDER_ALREADY_ACCEPTED`（被别人抢先，**最常见**）：

```json
{
  "status": 409,
  "code": "ORDER_ALREADY_ACCEPTED",
  "message": "Another carrier has already accepted this request.",
  "currentState": "ACCEPTED"
}
```

#### 409 的语义（客户端必须理解）

409 表示**订单状态已变化**，不是「网络错误」。客户端正确的处理是：

1. 重新 `GET /delivery-requests/{id}` 或 `GET /orders/mine` 拉最新状态
2. 按新状态重算界面入口
3. **不要**重发同一个 accept 请求

**服务端不得对 accept 做自动重试**，也不得在网关层做重试。详见 §8。

---

### 7.8 `PATCH /orders/{id}/status` — 更新订单状态

**鉴权**：必须登录。**权限**：必须是该订单**被指派的承运方**。**成功**：`200`。

#### 路径参数

| 参数 | 类型 | 说明 |
|---|---|---|
| `id` | string | `orderId`（注意是订单 ID，不是请求 ID） |

#### 请求体

| 字段 | 类型 | 必填 | 校验规则 |
|---|---|---|---|
| `status` | string | 是 | 必须是六个状态值之一，且必须是**合法目标状态**（见 §6.2） |
| `remark` | string | 否 | 长度 ≤ 200。写入历史事件的 `note` |

```json
{ "status": "PICKED_UP", "remark": "Picked up at KL Sentral locker" }
```

#### 成功响应 `200`

```json
{
  "order": {
    "orderId": "2",
    "requestId": "2",
    "status": "PICKED_UP",
    "hasCandidates": true,
    "carrierId": "2",
    "senderId": "1",
    "createdAt": "2026-12-01T03:40:00Z",
    "suggestedPrice": { "cents": 2400, "currencyCode": "MYR" }
  },
  "historyEvent": {
    "orderId": "2",
    "fromStatus": "ACCEPTED",
    "toStatus": "PICKED_UP",
    "actorId": "2",
    "at": "2026-12-02T09:05:00Z",
    "note": "Picked up at KL Sentral locker"
  }
}
```

`order.status` 已是**新状态**。`historyEvent` 是本次流转追加的那一条。

#### 失败响应

`400 VALIDATION_FAILED`（`status` 不在六个合法值内）：

```json
{
  "status": 400,
  "code": "VALIDATION_FAILED",
  "message": "One or more fields are invalid.",
  "fieldErrors": [
    {
      "field": "status",
      "message": "Status must be one of PENDING, ACCEPTED, PICKED_UP, IN_TRANSIT, DELIVERED, CANCELLED."
    }
  ]
}
```

> 注意：`status` 是合法六值之一但**不是合法目标**（如 `ACCEPTED → DELIVERED` 跳步）时，返回 **409 而不是 400**。400 是「这个值根本不存在」，409 是「这个值存在但当前不能转过去」。

`403 NOT_ASSIGNED_CARRIER`（非被指派的承运方）：

```json
{
  "status": 403,
  "code": "NOT_ASSIGNED_CARRIER",
  "message": "Only the carrier assigned to this order can update its status."
}
```

`404 ORDER_NOT_FOUND`：

```json
{ "status": 404, "code": "ORDER_NOT_FOUND", "message": "This order no longer exists." }
```

`409 ILLEGAL_STATUS_TRANSITION`（非法流转）：

```json
{
  "status": 409,
  "code": "ILLEGAL_STATUS_TRANSITION",
  "message": "Cannot move from ACCEPTED directly to DELIVERED.",
  "currentState": "ACCEPTED"
}
```

`currentState` 必须是订单的**真实当前状态**，供客户端定位差异。

---

### 7.9 `POST /orders/{id}/cancel` — 取消订单

**鉴权**：必须登录。**权限**：必须是该订单的 **sender**（承运方无论如何都不能取消）。**成功**：`200`。

#### 路径参数

| 参数 | 类型 | 说明 |
|---|---|---|
| `id` | string | `orderId` |

#### 请求体

| 字段 | 类型 | 必填 | 校验规则 |
|---|---|---|---|
| `reason` | string | 否 | 长度 ≤ 200。留空不阻断取消 |

```json
{ "reason": "Sender cancelled before carrier pickup" }
```

#### 成功响应 `200`

```json
{
  "order": {
    "orderId": "1",
    "requestId": "1",
    "status": "CANCELLED",
    "hasCandidates": false,
    "carrierId": null,
    "senderId": "1",
    "createdAt": "2026-12-01T02:15:00Z",
    "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" }
  },
  "historyEvent": {
    "orderId": "1",
    "fromStatus": "PENDING",
    "toStatus": "CANCELLED",
    "actorId": "1",
    "at": "2026-12-01T10:12:00Z",
    "note": "Sender cancelled before carrier pickup"
  }
}
```

**取消是写状态 + 追加历史，不是删记录。** 取消后订单仍能在 `GET /orders/mine` 查到，`status` 为 `CANCELLED`。

**取消时必须同时把 `carrier_user_id` 置回 `NULL`。** 原因见 §3.1 的约束说明：`CANCELLED` 状态在数据库约束里属于「无承运方」一组。若不置空，从 `ACCEPTED` 取消的订单会违反 `ck_orders_carrier_state` 约束而写入失败。

归属信息不会因此丢失——它完整保留在 `order_status_history`：

```json
{
  "orderId": "1",
  "fromStatus": "ACCEPTED",
  "toStatus": "CANCELLED",
  "actorId": "1",
  "at": "2026-12-01T10:12:00Z",
  "note": "Sender cancelled before carrier pickup"
}
```

因此取消的 UPDATE 语句必须是：

```sql
UPDATE orders
   SET status          = 'CANCELLED',
       carrier_user_id = NULL,
       version         = version + 1,
       updated_at      = CURRENT_TIMESTAMP(3)
 WHERE order_id        = :orderId
   AND sender_user_id  = :currentUserId
   AND status IN ('PENDING','ACCEPTED');
```

#### 可用状态

| 当前状态 | 能否取消 |
|---|---|
| `PENDING` | ✅ |
| `ACCEPTED` | ✅ |
| `PICKED_UP` | ❌ 409 |
| `IN_TRANSIT` | ❌ 409 |
| `DELIVERED` | ❌ 409 |
| `CANCELLED` | ❌ 409（同状态空操作） |

#### 失败响应

`403 NOT_ORDER_SENDER`：

```json
{
  "status": 403,
  "code": "NOT_ORDER_SENDER",
  "message": "Only the sender who created this order can cancel it."
}
```

`404 ORDER_NOT_FOUND`：

```json
{ "status": 404, "code": "ORDER_NOT_FOUND", "message": "This order no longer exists." }
```

`409 CANCELLATION_NOT_ALLOWED`：

```json
{
  "status": 409,
  "code": "CANCELLATION_NOT_ALLOWED",
  "message": "This parcel has already been picked up, so it can no longer be cancelled.",
  "currentState": "PICKED_UP"
}
```

---

#### 取消被拒的状态分支（409）

`/cancel` 只有一种 409 语义：**当前状态不允许取消**。按附录 A 的口径，
`CANCELLATION_NOT_ALLOWED` 的触发条件是「`PICKED_UP` 及之后」：

| 当前状态 | 返回 |
|---|---|
| `PENDING` / `ACCEPTED` | 200，取消成功 |
| `PICKED_UP` / `IN_TRANSIT` / `DELIVERED` | 409 `CANCELLATION_NOT_ALLOWED`，带 `currentState` |
| `CANCELLED` | 409 `ILLEGAL_STATUS_TRANSITION`（同状态空操作，见 §6.3） |

> **`DELIVERED` 归 `CANCELLATION_NOT_ALLOWED` 而不是 `ILLEGAL_STATUS_TRANSITION`。**
>
> §6.3 首行的「从终态再流转」举的例子是 `DELIVERED → ACCEPTED`、`CANCELLED → PENDING`，
> 那是 **PATCH 场景**的流转；而 `/cancel` 问的是「这单还能不能取消」。
> 附录 A 把该码写死为「`PICKED_UP` 及之后」，`DELIVERED` 在其中。
>
> 对用户也说得通：点取消、单已送达，该提示「已送达，无法取消」，
> 而不是「状态冲突，请刷新」。

### 7.10 `GET /orders/mine` — 我的订单 / 历史

**鉴权**：必须登录。**成功**：`200`。

#### 查询参数

| 参数 | 类型 | 必填 | 默认 | 取值 |
|---|---|---|---|---|
| `relationship` | string | 否 | `all` | `all` / `sent` / `carried` |
| `group` | string | 否 | `all` | `all` / `pending` / `active` / `completed` |
| `page` | integer | 否 | 1 | ≥ 1 |
| `pageSize` | integer | 否 | 20 | 1–20 |

**过滤语义**：

| `relationship` | 含义 |
|---|---|
| `sent` | `sender_user_id = 当前用户` |
| `carried` | `carrier_user_id = 当前用户` |
| `all` | 两者任一成立（`OR`） |

| `group` | 含哪些状态 |
|---|---|
| `pending` | `PENDING` |
| `active` | `ACCEPTED`、`PICKED_UP`、`IN_TRANSIT` |
| `completed` | `DELIVERED`、`CANCELLED` |
| `all` | 全部六个 |

> 两个参数都必须支持服务端过滤；省略时等价于 `all`，即返回该用户参与的全部订单。这样既支持客户端本地分组，也支持服务端分页查询。

#### 成功响应 `200`

```json
{
  "items": [
    {
      "orderId": "1",
      "requestId": "1",
      "status": "PENDING",
      "hasCandidates": true,
      "carrierId": null,
      "senderId": "1",
      "createdAt": "2026-12-01T02:15:00Z",
      "suggestedPrice": { "cents": 1850, "currencyCode": "MYR" },
      "totalAmount": null,
      "deliveredAt": null,
      "request": {
        "requestId": "1",
        "parcelName": "Contract envelope",
        "parcelType": "DOCUMENT",
        "weightKg": 1,
        "dimensionsCm": { "length": 30, "width": 22, "height": 3 },
        "specialHandling": ["NO_FRAGILE"],
        "pickup": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
        "destination": { "latitude": 3.1073, "longitude": 101.6649, "label": "Bangsar South" },
        "expectedPickupWindow": {
          "start": "2026-12-02T08:00:00Z",
          "end": "2026-12-02T12:00:00Z"
        },
        "createdAt": "2026-12-01T02:15:00Z"
      }
    },
    {
      "orderId": "2",
      "requestId": "2",
      "status": "ACCEPTED",
      "hasCandidates": true,
      "carrierId": "2",
      "senderId": "1",
      "createdAt": "2026-12-01T03:40:00Z",
      "suggestedPrice": { "cents": 2400, "currencyCode": "MYR" },
      "totalAmount": { "cents": 2400, "currencyCode": "MYR" },
      "deliveredAt": null,
      "request": {
        "requestId": "2",
        "parcelName": "Laptop charger",
        "parcelType": "ELECTRONICS",
        "weightKg": 2,
        "dimensionsCm": { "length": 20, "width": 15, "height": 8 },
        "specialHandling": [],
        "pickup": { "latitude": 3.139, "longitude": 101.6869, "label": "KL Sentral" },
        "destination": { "latitude": 2.7456, "longitude": 101.7072, "label": "KLIA Terminal 1" },
        "expectedPickupWindow": {
          "start": "2026-12-02T09:00:00Z",
          "end": "2026-12-02T15:00:00Z"
        },
        "createdAt": "2026-12-01T03:40:00Z"
      }
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 2
}
```

**排序**：`created_at DESC`（最新在前）。

**过滤要求（安全）**：只能返回 `sender_user_id = 当前用户 OR carrier_user_id = 当前用户` 的订单。**绝不能**返回无关订单，即使客户端传了别人的 `userId`（本接口不接受此类参数）。

#### 空结果 `200`

```json
{ "items": [], "page": 1, "pageSize": 20, "total": 0 }
```

> 空历史是正常状态，不是错误。必须返回 `200`。

#### 失败响应

`401 UNAUTHENTICATED`：

```json
{ "status": 401, "code": "UNAUTHENTICATED", "message": "Missing or invalid authentication token." }
```

---

### 7.11 `GET /admin/users` / `GET /admin/orders` — 管理员只读视图

**鉴权**：必须登录 **且** `users.is_admin = 1`。**成功**：`200`。

#### 查询参数

`page`、`pageSize`（同上，`pageSize` 上限 20）。

#### 成功响应 `200`（`/admin/users`）

```json
{
  "items": [
    {
      "userId": "1",
      "displayName": "Siti Aminah",
      "email": "siti.aminah@example.com",
      "isAdmin": false,
      "createdAt": "2026-12-01T02:00:00Z"
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 1
}
```

**响应体绝不含**：`password`、`password_hash`、`token`、缓存键、与视图无关的关系字段。

#### 失败响应

`403 ADMIN_ONLY`：

```json
{ "status": 403, "code": "ADMIN_ONLY", "message": "This endpoint requires administrator privileges." }
```

**只读铁律**：管理员接口**不得提供任何写操作**。不提供 `DELETE`、`PATCH`、`PUT` 到 `/admin/**`。管理员不能改订单状态、不能取消订单。

---

## 8. 并发与事务要求

本节是本规范**最容易实现错**、也是评审**必查**的部分。

### 8.1 接受任务的原子性（核心）

**问题**：两个承运方同时点「接受」，如果实现是「先查再写」：

```
T1: SELECT ... WHERE status='PENDING'   → 看到 PENDING
T2: SELECT ... WHERE status='PENDING'   → 也看到 PENDING
T1: UPDATE ... SET carrier_id=2
T2: UPDATE ... SET carrier_id=3         ← 订单被覆盖，两人都以为自己接到了
```

**后果**：订单被重复分配，`carrier_user_id` 被写入两次，直接违反业务铁律。

**正确实现：条件更新（乐观并发控制）**

```sql
UPDATE orders
   SET carrier_user_id = :currentUserId,
       status          = 'ACCEPTED',
       version         = version + 1,
       updated_at      = CURRENT_TIMESTAMP(3)
 WHERE order_id          = :orderId
   AND status            = 'PENDING'
   AND carrier_user_id IS NULL;
```

判断**受影响行数**（`UPDATE` 返回的 row count）：

| 受影响行数 | 含义 | 返回 |
|---|---|---|
| `1` | 抢占成功 | `200`，并在**同一事务内**写 `order_status_history` |
| `0` | 已被他人抢先 / 状态已变 | **`409 ORDER_ALREADY_ACCEPTED`** |

**关键点**：

- `WHERE` 子句里的 `status = 'PENDING' AND carrier_user_id IS NULL` 是**乐观锁**，不是重复校验
- 判断依据必须是**数据库返回的受影响行数**，不能是「先 SELECT 再判断」
- `SELECT` 后 `UPDATE` 的写法一律不通过评审

### 8.2 状态更新的原子性

同样用条件更新，把「期望的当前状态」写进 `WHERE`：

```sql
UPDATE orders
   SET status    = :toStatus,
       version   = version + 1,
       updated_at = CURRENT_TIMESTAMP(3)
 WHERE order_id         = :orderId
   AND carrier_user_id  = :currentUserId
   AND status           = :fromStatus;     -- 期望状态作为前置条件
```

| 受影响行数 | 返回 |
|---|---|
| `1` | `200`，同事务写历史 |
| `0` | 需进一步判定：订单不存在 → `404`；`carrier_user_id` 不匹配 → `403`；状态已变 → **`409`** |

**判定顺序必须固定**：先查订单是否存在（`404`）→ 再查关系（`403`）→ 再查状态（`409`）。顺序颠倒会导致「别人的订单返回 409 而不是 403」，泄漏订单存在性。

### 8.3 并发取消

```sql
UPDATE orders
   SET status          = 'CANCELLED',
       carrier_user_id = NULL,          -- 必须置空，见 §3.1 约束说明
       version         = version + 1,
       updated_at      = CURRENT_TIMESTAMP(3)
 WHERE order_id        = :orderId
   AND sender_user_id  = :currentUserId
   AND status IN ('PENDING','ACCEPTED');
```

`0` 行受影响 → 判定同上（`404` → `403` → `409`）。

> `carrier_user_id = NULL` 不是可选项。`ck_orders_carrier_state` 约束要求 `CANCELLED` 状态下承运方为空；漏掉这一句，从 `ACCEPTED` 取消的订单会抛约束违反异常，返回 500。

### 8.4 事务边界

| 操作 | 事务内必须完成 |
|---|---|
| 创建寄件请求 | INSERT `delivery_requests` + INSERT `orders` + INSERT 首条 `order_status_history`（`from_status=NULL`） |
| 接受任务 | UPDATE `orders`（条件更新）+ INSERT `order_status_history` |
| 更新状态 | UPDATE `orders`（条件更新）+ INSERT `order_status_history` |
| 取消订单 | UPDATE `orders`（条件更新）+ INSERT `order_status_history` |
| 匹配计算 | 批量 INSERT `matching_records`（可独立事务，失败不影响订单） |

**铁律**：状态变更与历史写入**必须同一事务**。否则出现「状态变了但没有历史」或「有历史但状态没变」，审计链断裂。

### 8.5 隔离级别与锁

| 项 | 要求 |
|---|---|
| 隔离级别 | `READ COMMITTED`（MySQL 默认 `REPEATABLE READ` 也可，但必须显式声明） |
| 条件更新锁 | `UPDATE ... WHERE` 自动加行锁，**无需**手写 `SELECT ... FOR UPDATE` |
| 禁止 | `LOCK TABLES`、表级锁、跨事务长持有锁 |
| 死锁处理 | 声明 `@Transactional` 时捕获 `DeadlockLoserDataAccessException`，**重试最多 2 次**后返回 500 |

### 8.6 幂等性

| 接口 | 幂等 | 说明 |
|---|---|---|
| `GET *` | ✅ | 天然幂等 |
| `POST /auth/register` | ❌ | 重复邮箱 → 409 |
| `POST /auth/login` | ✅ | 重复调用产生多个 JWT，均可使用 |
| `POST /delivery-requests` | ❌ | 重复提交产生多条请求与订单（**客户端需自行防重复点击**） |
| `POST /routes` | ❌ | 同上 |
| `POST .../accept` | ❌ | 第二次必然 409 |
| `PATCH /orders/{id}/status` | ❌ | 同状态视为非法 → 409 |
| `POST /orders/{id}/cancel` | ❌ | 第二次必然 409 |

> **`POST` / `PATCH` 绝不可在网关层或客户端做自动重试。** 超时后重发 accept 会造成「第一次其实成功了、第二次拿 409」的假冲突，用户看到莫名其妙的错误。正确做法是失败后**重新拉取状态**。

### 8.7 Redis 的正确用法

| 允许 | 禁止 |
|---|---|
| 限流计数器 | 存订单状态 |
| JWT 黑名单（`jti`） | 存 `carrier_user_id` |
| 会话辅助信息 | 作为 `GET /orders/mine` 的数据源 |
| 短期缓存（带 TTL，可穿透回 MySQL） | 任何「Redis 有就算成功」的写入路径 |

**铁律：Redis 里的数据可以丢，丢了之后系统必须仍能正常工作。** 订单状态、归属关系、状态历史的唯一权威是 **MySQL**。

---

## 9. 外部依赖：路线服务

### 9.1 调用要求

| 项 | 要求 |
|---|---|
| 用途 | 计算两点距离与时长，供匹配打分与建议价使用 |
| 超时 | 连接 **10s**，读取 **20s**。总计不超过 20s |
| 重试 | 最多 1 次，仅针对幂等的查询 |
| 并发上限 | 按配额限制，超出返回 `QUOTA_EXCEEDED` |

### 9.2 失败分类

| 原因 | `reason` 值 | 可重试 |
|---|---|---|
| 超时 | `TIMEOUT` | ✅ |
| 响应体畸形（字段缺失/类型错） | `MALFORMED_RESPONSE` | ✅ |
| 服务不可用（5xx/连不上） | `PROVIDER_UNAVAILABLE` | ✅ |
| 配额耗尽 | `QUOTA_EXCEEDED` | ❌（需等待配额恢复） |

### 9.3 失败处理铁律

1. **不得用 0 兜底**。路线失败时**不产生** `distance` / `duration` 对象。绝不允许写 `{"meters": 0}`。
2. **不得当成「无匹配」**。两者在响应里有不同的 `matchResult.type`，绝不合并。
3. **创建请求时不因路线失败而失败**。订单必须创建（返回 `201`），只是 `suggestedPrice = null`、`routeStatus.result = "FAILED"`。
4. **畸形响应按失败处理**，不得用默认值填充后继续。

---

## 10. 测试要求

**任何功能或缺陷修复，必须同时提交单元测试与接口测试。缺测试的提交一律打回。**
**凡涉及响应结构的改动，必须有快照测试（snapshot test），锁定完整响应体。**

### 10.1 每个接口的最低测试用例

| 接口 | 成功 | 必测失败 | 特殊要求 |
|---|---|---|---|
| `POST /auth/register` | 201 | 400（逐字段）、409（邮箱重复） | 断言响应体**不含** `password` / `password_hash` |
| `POST /auth/login` | 200 | 400、401 | 断言「邮箱不存在」与「密码错误」的 **401 响应体逐字节相同** |
| `POST /delivery-requests` | 201、201+路线失败 | 400、401 | 断言请求体带 `senderUserId` 时被忽略；断言订单与历史同事务创建 |
| `POST /routes` | 201 | 400、401 | 断言归属由 JWT 派生 |
| `GET /delivery-requests/available` | 200、200 空 | 401、503 | **断言自己的请求 100% 不出现**（构造自己的单，断言不在结果里） |
| `GET /delivery-requests/{id}` | 三种形态 | 403、404 | 三种 `matchResult.type` 各一条快照 |
| `POST .../accept` | 200 | 403（自己的单）、404、409 | **并发测试见 §10.2** |
| `PATCH /orders/{id}/status` | 200 | 400、403、404、409 | 36 格流转表逐格覆盖（见 §10.3） |
| `POST /orders/{id}/cancel` | 200 | 403（非 sender）、403（carrier）、404、409（取件后） | 断言取消后历史 +1、订单仍在列表 |
| `GET /orders/mine` | 200、200 空 | 401 | 断言无关订单不出现；断言分页上限 20 |

### 10.2 并发测试（必做，不接受「设计上没问题」）

**必须写的测试**：N 个线程（N ≥ 5）同时对同一 `PENDING` 订单调用 `POST .../accept`。

断言：

1. **恰好 1 个** 返回 `200`
2. 其余 **N-1 个** 全部返回 `409`，`code = "ORDER_ALREADY_ACCEPTED"`
3. 数据库中 `orders.carrier_user_id` **等于**那个成功者的 ID，且**只被写入过一次**
4. `order_status_history` 中该订单的 `ACCEPTED` 记录**恰好 1 条**

第 4 条是发现「两人都写入、后者覆盖」这类 bug 的关键断言。只断言「只有一个 200」不足以排除脏写。

**实现方式**：用真实数据库（Testcontainers 起 MySQL），不要用 H2 或内存库——内存库的锁语义与 MySQL 不同，测不出真实问题。

### 10.3 状态机测试（36 格全覆盖）

6 个状态 × 6 个目标 = **36 格，每格一个用例**：

- 6 格合法（§6.2 表）：断言流转成功、状态正确、历史 +1
- 30 格非法：断言返回 `409`、订单状态**未变**、历史**未新增**

**只测合法路径不算完成。**

### 10.4 快照测试（响应结构）

以下响应必须有快照，锁定完整字段集与嵌套结构：

| 快照 | 目的 |
|---|---|
| 错误信封（400/401/403/404/409/500/503 各一） | 锁定 `status`/`code`/`message`/`fieldErrors`/`currentState` 结构 |
| 订单摘要 | 锁定 8 个字段，防止悄悄增删字段 |
| 三种 `matchResult` | 锁定 `type` 判别式不被合并 |
| 分页信封 | 锁定 `items`/`page`/`pageSize`/`total` |
| 注册成功 | 锁定「不含密码相关字段」 |

**快照变更必须人工确认并在提交说明里给出原因**，不允许 CI 自动接受新快照。

### 10.5 断言质量门禁

| 打回条件 | 说明 |
|---|---|
| 只断言「不崩溃」 | 必须有具体值断言（状态码、错误码、字段值） |
| 快照从不更新 | 快照失去意义 |
| 跳过异常分支 | 每个 4xx/5xx 都要有至少一条用例 |
| 用内存数据库测并发 | 锁语义不对，测不出问题 |
| 断言响应体字段集用 `containsAll` 而非**精确相等** | 多出的字段会漏过，导致敏感字段泄漏 |

---

## 11. 交付验收标准

实现方交付时逐条自检，评审按此逐条核对。

### 11.1 功能性

- [ ] 12 个接口全部实现，路径与 §7.0 完全一致
- [ ] **不存在** §7.0 清单之外的路径（特别是 `/logout`、`/match`、`PUT /order/{id}/status`）
- [ ] 订单状态只有六个值，数据库中无 `MATCHED` / `COMPLETED`
- [ ] `hasCandidates` 是派生字段，不是数据库列
- [ ] 三种 `matchResult.type` 行为独立，未合并

### 11.2 安全性

- [ ] `sender_user_id` / `carrier_user_id` / `is_admin` 全部由服务端派生，请求 DTO 里不存在这些字段
- [ ] 有一条测试证明「请求体带 `senderUserId` 时落库值仍来自 JWT」
- [ ] 401 与 403 严格分开（403 不导致客户端登出）
- [ ] 所有响应体不含 `password` / `password_hash` / `token`（`/auth/login` 的 `token` 除外）
- [ ] 500 响应不含堆栈、类名、SQL、文件路径
- [ ] 登录失败文案不区分「邮箱不存在」与「密码错误」

### 11.3 一致性

- [ ] 创建请求：请求 + 订单 + 首条历史在**同一事务**
- [ ] 所有状态变更：订单更新 + 历史追加在**同一事务**
- [ ] 状态历史表只 INSERT，无 UPDATE / DELETE
- [ ] 取消后订单仍可查询到（不是删除）
- [ ] 已提交的状态在下次读取时可见（无缓存脏读）

### 11.4 并发

- [ ] 接受任务用条件更新（`WHERE ... AND carrier_user_id IS NULL`），判断受影响行数
- [ ] 有真实数据库的并发测试，断言「1 个成功 + N-1 个 409 + 历史仅 1 条」
- [ ] `POST` / `PATCH` 无自动重试
- [ ] Redis 中不含任何订单权威数据

### 11.5 测试

- [ ] 每个接口的成功与全部 4xx/5xx 分支均有测试
- [ ] 状态机 36 格全覆盖
- [ ] 并发测试用真实 MySQL（Testcontainers）
- [ ] 关键响应有快照测试
- [ ] 测试全部通过，无跳过（`@Disabled`）的用例

### 11.6 可运维

- [ ] 所有配置（数据库、JWT 密钥、路线服务凭据）从环境变量读取，无硬编码
- [ ] 提供建表迁移脚本（Flyway / Liquibase），可从空库一键建起
- [ ] 提供可复现构建说明
- [ ] 日志不含 token、密码、完整坐标

---

## 附录 A：错误码全表

| HTTP | 错误码 | 触发条件 | 所属接口 |
|---|---|---|---|
| 400 | `VALIDATION_FAILED` | 字段缺失、格式非法、越界、枚举值不在允许集合 | register / login / create request / routes / status |
| 401 | `UNAUTHENTICATED` | 无 token、token 无效、token 过期、用户不存在 | 全部受保护接口 |
| 401 | `INVALID_CREDENTIALS` | 邮箱不存在或密码错误（合并返回） | `/auth/login` |
| 403 | `CANNOT_ACCEPT_OWN_REQUEST` | 试图接受自己发布的请求 | `.../accept` |
| 403 | `NOT_ASSIGNED_CARRIER` | 非该订单被指派的承运方 | `PATCH /orders/{id}/status` |
| 403 | `NOT_ORDER_SENDER` | 非该订单的寄件方（含承运方试图取消） | `POST /orders/{id}/cancel` |
| 403 | `FORBIDDEN` | 与该资源无关系（**本期无接口返回它**，见 §4.3） | — |
| 403 | `ADMIN_ONLY` | 非管理员访问管理接口 | `/admin/**` |
| 404 | `REQUEST_NOT_FOUND` | 请求不存在 | detail / accept |
| 404 | `ORDER_NOT_FOUND` | 订单不存在 | status / cancel |
| 409 | `EMAIL_ALREADY_REGISTERED` | 邮箱已存在（含唯一键冲突） | `/auth/register` |
| 409 | `ORDER_ALREADY_ACCEPTED` | 订单已被他人接受 | `.../accept` |
| 409 | `ILLEGAL_STATUS_TRANSITION` | 非法状态流转（终态、跳步、回退、同状态） | `PATCH /orders/{id}/status` |
| 409 | `CANCELLATION_NOT_ALLOWED` | 当前状态不允许取消（`PICKED_UP` 及之后） | `POST /orders/{id}/cancel` |
| 500 | `INTERNAL_ERROR` | 未预期异常 | 全部接口 |
| 503 | `ROUTE_SERVICE_UNAVAILABLE` | 路线服务不可用 | `GET /delivery-requests/available` |

**错误码是稳定契约**：`code` 值一旦发布不可改名，只能新增。文案（`message`）可优化，但机器判断必须只依赖 `code`。

---

## 附录 B：枚举值全表

| 枚举 | 值 | 数量 |
|---|---|---|
| 订单状态 | `PENDING` / `ACCEPTED` / `PICKED_UP` / `IN_TRANSIT` / `DELIVERED` / `CANCELLED` | **6** |
| 包裹类型 | `DOCUMENT` / `ELECTRONICS` / `FOOD` / `APPAREL` / `GENERAL` | 5 |
| 特殊处理 | `NO_FRAGILE` / `NO_HEAT` / `NO_LIQUID` / `KEEP_UPRIGHT` | 4 |
| 运输方式 | `car` / `motorcycle` / `van` / `bicycle` / `walking` | 5 |
| 关系筛选 | `all` / `sent` / `carried` | 3 |
| 分组筛选 | `all` / `pending` / `active` / `completed` | 4 |
| 匹配结果类型 | `CANDIDATES` / `NO_ELIGIBLE_CANDIDATE` / `ROUTE_SERVICE_FAILED` | 3 |
| 路线状态 | `OK` / `FAILED` | 2 |
| 路线失败原因 | `TIMEOUT` / `MALFORMED_RESPONSE` / `PROVIDER_UNAVAILABLE` / `QUOTA_EXCEEDED` | 4 |

> **禁止值**：`MATCHED`、`COMPLETED`、`In Transit`、`Pending`（大小写不规范的写法）一律视为非法输入或实现缺陷。

---

## 附录 C：字段速查（订单摘要）

订单摘要 = **8 个字段的复用子集**，在创建响应、列表项、详情、状态更新里出现时结构完全一致：

> **注意 `totalAmount` / `deliveredAt` 不属于订单摘要。**
> 它们是**列表项额外带的两个键**，定义见 §5.6.1。列表项 = 本节这 8 个 + `request` + `totalAmount` + `deliveredAt` = 11 个键。
> 拿本附录的 8 个字段去校验列表项会得到「少两个」的错误结论 —— 那两个在 §5.6.1。

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `orderId` | string | 否 | 订单 ID |
| `requestId` | string | 否 | 对应请求 ID |
| `status` | string | 否 | 六个状态值之一 |
| `hasCandidates` | boolean | 否 | 派生标志，不是状态 |
| `carrierId` | string | **是** | `PENDING` 时为 `null`，其余必非空 |
| `senderId` | string | 否 | 服务端派生，客户端不可提交 |
| `createdAt` | string | 否 | ISO 8601 UTC |
| `suggestedPrice` | object | **是** | `{cents, currencyCode}`，可为 `null` |

**不变式**（实现与测试都必须保证）：

- `carrierId !== null` ⟺ `status ∈ {ACCEPTED, PICKED_UP, IN_TRANSIT, DELIVERED}`
- `carrierId === null` ⟺ `status ∈ {PENDING, CANCELLED}`
- `hasCandidates === true` **不蕴含** 任何状态变化
- `status === 'DELIVERED'` 或 `'CANCELLED'` ⟹ 不可再流转

---

## 附录 D：变更记录

| 版本 | 日期 | 变更 |
|---|---|---|
| 1.0 | 2026-12-08 | 首版交付。定义 12 个接口、6 表数据模型、六值状态机、并发原子性要求、测试门禁 |
