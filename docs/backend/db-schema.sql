-- ═══════════════════════════════════════════════════════════════════════════
-- Onway 后端建表脚本（PostgreSQL 14+）
-- ═══════════════════════════════════════════════════════════════════════════
--
-- 用法：
--   createdb onway
--   psql onway -f docs/backend/db-schema.sql
--
-- 这份是**建议**，不是硬性要求。字段名与 API 的 JSON 字段对应关系见注释。
-- 如果团队用 MySQL 或 SQLite，把类型换掉即可，约束语义不变。
--
-- ─────────────────────────────────────────────────────────────────────
-- 三条设计上的硬要求（写在最前面，因为最容易做错）
-- ─────────────────────────────────────────────────────────────────────
--
--   1. 金额一律 **整数分**（BIGINT），不是 NUMERIC、不是 FLOAT。
--      浮点算钱会出 0.1+0.2=0.30000000000000004，这个项目不允许。
--      API 层输出时再转成 "194.90" 这种字符串。
--
--   2. 身份字段（sender_user_id / carrier_user_id）**只从 token 写**，
--      API 层不接受客户端传来的值。数据库层面也加了 NOT NULL 兜底。
--
--   3. 状态变更**只追加** history 表，不 UPDATE 已有记录。
--      订单表上的 status 是「当前快照」，history 是「完整事实」。
--      两者不一致时以 history 为准。

BEGIN;

-- ═══════════════════════════════════════════════════════════════════════════
-- 用户
-- ═══════════════════════════════════════════════════════════════════════════

CREATE TABLE users (
    id              TEXT PRIMARY KEY,              -- 'U-a1b2c3d4'
    email           TEXT NOT NULL UNIQUE,          -- 归一化后的小写形式
    password_hash   TEXT NOT NULL,                 -- bcrypt / argon2id，禁止明文
    display_name    TEXT NOT NULL CHECK (length(display_name) BETWEEN 1 AND 50),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- email 唯一约束由 UNIQUE 保证。**不要**在应用层先 SELECT 再 INSERT ——
-- 并发下两个请求都会查到「不存在」然后都插进去。靠数据库报唯一键冲突，
-- 应用层捕获后返回 409。
CREATE UNIQUE INDEX idx_users_email_lower ON users (lower(email));

COMMENT ON COLUMN users.email IS 'API: email。注册时 trim + 小写归一化后存入';
COMMENT ON COLUMN users.password_hash IS 'API 永不返回此字段';

-- ═══════════════════════════════════════════════════════════════════════════
-- 寄件请求 / 订单
-- ═══════════════════════════════════════════════════════════════════════════
--
-- 一个 design 上的说明：**订单表和寄件请求表是同一张表**。
--
--   寄件请求（M-04）创建后就是一条 PENDING 订单。没有「请求」和「订单」
--   两个实体 —— PRD M-04 §5.3 的响应里直接返回 orderId 就说明这是同一件事。
--
--   分开建两张表会带来「什么时候从请求变成订单」这个多余的状态，
--   而且两边字段 90% 重复。

CREATE TABLE orders (
    -- 订单号。API 的 orderId。
    -- 用 bigserial 保证并发唯一；展示层拼成 'MY-2026-1212-0001'。
    -- **不要**用 SELECT COUNT(*)+1 生成 —— 并发下会撞号。
    id              BIGSERIAL PRIMARY KEY,
    order_no        TEXT NOT NULL UNIQUE,          -- 'MY-2026-1212-0001'

    -- 归属。**只从 token 写，永不读客户端传值。**
    sender_user_id  TEXT NOT NULL REFERENCES users (id),
    carrier_user_id TEXT REFERENCES users (id),    -- 未接单时为 NULL

    status          TEXT NOT NULL DEFAULT 'PENDING'
                    CHECK (status IN ('PENDING','ACCEPTED','PICKED_UP',
                                      'IN_TRANSIT','DELIVERED','CANCELLED')),

    -- ── 货物需求（M-04） ──
    vehicle_category     TEXT NOT NULL CHECK (vehicle_category IN (
        'MOTORCYCLE','CAR','SMALL','FOUR_WHEEL','MINI_VAN',
        'VAN','MEDIUM','LARGE','IVECO','MICRO_CARGO')),
    vehicle_model        TEXT NOT NULL CHECK (length(vehicle_model) <= 64),
    length_min_m         NUMERIC(6,2) NOT NULL CHECK (length_min_m > 0),
    length_max_m         NUMERIC(6,2) NOT NULL,
    load_min_t           NUMERIC(7,3) NOT NULL CHECK (load_min_t > 0),
    load_max_t           NUMERIC(7,3) NOT NULL,
    volume_min_m3        NUMERIC(8,2) NOT NULL CHECK (volume_min_m3 > 0),
    volume_max_m3        NUMERIC(8,2) NOT NULL,
    access_type          TEXT NOT NULL CHECK (access_type IN ('SIDE','TAIL')),
    temperature          TEXT NOT NULL CHECK (temperature IN ('COLD','FROZEN','AMBIENT')),
    cargo_type           TEXT CHECK (cargo_type IN (
        'LIGHT_CARGO','DOCUMENTS','FOOD','ELECTRONICS','FURNITURE','OTHER')),

    -- Range 必须 min ≤ max。用 CHECK 兜住，不靠应用层。
    CONSTRAINT chk_length_range CHECK (length_min_m <= length_max_m),
    CONSTRAINT chk_load_range   CHECK (load_min_t   <= load_max_t),
    CONSTRAINT chk_volume_range CHECK (volume_min_m3 <= volume_max_m3),

    -- ── 起终点 ──
    pickup_lat      DOUBLE PRECISION NOT NULL CHECK (pickup_lat BETWEEN -90 AND 90),
    pickup_lng      DOUBLE PRECISION NOT NULL CHECK (pickup_lng BETWEEN -180 AND 180),
    pickup_address  TEXT NOT NULL CHECK (length(pickup_address) <= 200),
    dropoff_lat     DOUBLE PRECISION NOT NULL CHECK (dropoff_lat BETWEEN -90 AND 90),
    dropoff_lng     DOUBLE PRECISION NOT NULL CHECK (dropoff_lng BETWEEN -180 AND 180),
    dropoff_address TEXT NOT NULL CHECK (length(dropoff_address) <= 200),

    -- 取送点不能完全重合。**这条在应用层也要检查**，
    -- 因为浮点相等判断在这里是精确比较，而用户可能填了极近但不相等的点。
    CONSTRAINT chk_pickup_not_dropoff CHECK (
        pickup_lat <> dropoff_lat OR pickup_lng <> dropoff_lng
    ),

    -- ── 时间 ──
    service_type        TEXT NOT NULL CHECK (service_type IN (
        'EXPRESS','SAME_DAY','SCHEDULED','OPEN_BID','PRIORITY')),
    schedule_mode       TEXT NOT NULL CHECK (schedule_mode IN ('EXACT_TIME','TIME_WINDOW')),
    pickup_time_exact   TIMESTAMPTZ,
    pickup_window_from  TIMESTAMPTZ,
    pickup_window_to    TIMESTAMPTZ,

    -- 条件必填：两种模式各要各的字段。
    CONSTRAINT chk_schedule_fields CHECK (
        (schedule_mode = 'EXACT_TIME'
            AND pickup_time_exact IS NOT NULL
            AND pickup_window_from IS NULL AND pickup_window_to IS NULL)
        OR
        (schedule_mode = 'TIME_WINDOW'
            AND pickup_time_exact IS NULL
            AND pickup_window_from IS NOT NULL AND pickup_window_to IS NOT NULL
            AND pickup_window_to > pickup_window_from)
    ),

    -- ── 补充信息 ──
    cargo_info      TEXT CHECK (length(cargo_info) <= 500),
    order_note      TEXT CHECK (length(order_note) <= 200),
    -- 加密存储（AES-256-GCM 或同等）。**不是明文。**
    contact_phone_encrypted BYTEA,

    -- ── 金额（整数分） ──
    offered_price_cents   BIGINT CHECK (offered_price_cents >= 0),
    suggested_price_cents BIGINT CHECK (suggested_price_cents >= 0),

    -- ── 匹配状态 ──
    has_candidates  BOOLEAN NOT NULL DEFAULT FALSE,

    -- ── 时间戳 ──
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    delivered_at    TIMESTAMPTZ,
    cancelled_at    TIMESTAMPTZ
);

-- 列表查询的主力索引：按用户 + 关系 + 时间倒序。
CREATE INDEX idx_orders_sender  ON orders (sender_user_id, created_at DESC);
CREATE INDEX idx_orders_carrier ON orders (carrier_user_id, created_at DESC)
    WHERE carrier_user_id IS NOT NULL;
CREATE INDEX idx_orders_status  ON orders (status);
CREATE INDEX idx_orders_created ON orders (created_at DESC, id DESC);

COMMENT ON COLUMN orders.contact_phone_encrypted IS 'API 返回时解密；日志与错误响应里绝不出现';
COMMENT ON COLUMN orders.offered_price_cents IS 'API: offeredPrice，输出 "18.00" 字符串';

-- ═══════════════════════════════════════════════════════════════════════════
-- 状态变更历史（只追加）
-- ═══════════════════════════════════════════════════════════════════════════

CREATE TABLE order_status_history (
    id          BIGSERIAL PRIMARY KEY,
    order_id    BIGINT NOT NULL REFERENCES orders (id) ON DELETE RESTRICT,
    from_status TEXT NOT NULL CHECK (from_status IN (
        'PENDING','ACCEPTED','PICKED_UP','IN_TRANSIT','DELIVERED','CANCELLED')),
    to_status   TEXT NOT NULL CHECK (to_status IN (
        'PENDING','ACCEPTED','PICKED_UP','IN_TRANSIT','DELIVERED','CANCELLED')),
    actor_id    TEXT NOT NULL REFERENCES users (id),
    at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    note        TEXT CHECK (length(note) <= 200)
);

CREATE INDEX idx_history_order ON order_status_history (order_id, at ASC);

-- 历史不可改。用触发器挡住 UPDATE 与 DELETE。
-- **这条不是洁癖**：订单历史是纠纷排查的唯一依据，改了就失去证据价值。
CREATE OR REPLACE FUNCTION forbid_history_mutation() RETURNS TRIGGER AS $$
BEGIN
    RAISE EXCEPTION 'order_status_history is append-only';
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_history_no_update
    BEFORE UPDATE ON order_status_history
    FOR EACH ROW EXECUTE FUNCTION forbid_history_mutation();

CREATE TRIGGER trg_history_no_delete
    BEFORE DELETE ON order_status_history
    FOR EACH ROW EXECUTE FUNCTION forbid_history_mutation();

-- ═══════════════════════════════════════════════════════════════════════════
-- 承运能力（路线 / 服务区域）
-- ═══════════════════════════════════════════════════════════════════════════

CREATE TABLE routes (
    id              BIGSERIAL PRIMARY KEY,
    route_no        TEXT NOT NULL UNIQUE,          -- 'R-7f3e9a2c'

    -- 归属。**只从 token 写。**
    carrier_user_id TEXT NOT NULL REFERENCES users (id),

    status          TEXT NOT NULL DEFAULT 'ACTIVE'
                    CHECK (status IN ('ACTIVE','CLOSED')),

    -- ── 二选一（PRD M-06 §6.4 硬要求） ──
    publish_type    TEXT NOT NULL CHECK (publish_type IN ('ROUTE','SERVICE_AREA')),

    -- ── 车辆 ──
    vehicle_category TEXT NOT NULL CHECK (vehicle_category IN (
        'MOTORCYCLE','CAR','SMALL','FOUR_WHEEL','MINI_VAN',
        'VAN','MEDIUM','LARGE','IVECO','MICRO_CARGO')),
    vehicle_model    TEXT NOT NULL CHECK (length(vehicle_model) <= 64),
    plate_number     TEXT NOT NULL CHECK (length(plate_number) BETWEEN 1 AND 16),

    length_min_m     NUMERIC(6,2) NOT NULL CHECK (length_min_m > 0),
    length_max_m     NUMERIC(6,2) NOT NULL,
    load_min_t       NUMERIC(7,3) NOT NULL CHECK (load_min_t > 0),
    load_max_t       NUMERIC(7,3) NOT NULL,
    volume_min_m3    NUMERIC(8,2) NOT NULL CHECK (volume_min_m3 > 0),
    volume_max_m3    NUMERIC(8,2) NOT NULL,

    CONSTRAINT chk_route_length_range CHECK (length_min_m <= length_max_m),
    CONSTRAINT chk_route_load_range   CHECK (load_min_t <= load_max_t),
    CONSTRAINT chk_route_volume_range CHECK (volume_min_m3 <= volume_max_m3),

    -- 多选，存成数组。至少一项。
    access_types    TEXT[] NOT NULL CHECK (array_length(access_types, 1) >= 1),
    temperature     TEXT NOT NULL CHECK (temperature IN ('COLD','FROZEN','AMBIENT')),

    -- 空数组 = 什么都接（对应前端「不限制」）
    restriction_tags TEXT[] NOT NULL DEFAULT '{}',

    -- ── 区域名 ──
    start_area_name       TEXT NOT NULL CHECK (length(start_area_name) <= 120),
    destination_area_name TEXT CHECK (length(destination_area_name) <= 120),

    -- ── SERVICE_AREA 专有 ──
    center_lat      DOUBLE PRECISION CHECK (center_lat BETWEEN -90 AND 90),
    center_lng      DOUBLE PRECISION CHECK (center_lng BETWEEN -180 AND 180),
    radius_km       NUMERIC(5,1) CHECK (radius_km BETWEEN 0.5 AND 50.0),
    area_name       TEXT CHECK (length(area_name) <= 120),

    -- ROUTE 必须有终点；SERVICE_AREA 必须有中心点与半径。
    CONSTRAINT chk_publish_type_fields CHECK (
        (publish_type = 'ROUTE' AND destination_area_name IS NOT NULL)
        OR
        (publish_type = 'SERVICE_AREA'
            AND center_lat IS NOT NULL AND center_lng IS NOT NULL
            AND radius_km IS NOT NULL AND area_name IS NOT NULL)
    ),

    -- ── 时间窗 ──
    travel_start_at TIMESTAMPTZ NOT NULL,
    travel_end_at   TIMESTAMPTZ NOT NULL,
    CONSTRAINT chk_travel_range CHECK (travel_end_at > travel_start_at),

    available_for_shared_delivery BOOLEAN NOT NULL DEFAULT TRUE,

    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    closed_at       TIMESTAMPTZ
);

CREATE INDEX idx_routes_carrier ON routes (carrier_user_id, created_at DESC);
CREATE INDEX idx_routes_active  ON routes (status) WHERE status = 'ACTIVE';
-- 匹配查询用：只看可共享的活跃路线
CREATE INDEX idx_routes_matching ON routes (travel_start_at, travel_end_at)
    WHERE status = 'ACTIVE' AND available_for_shared_delivery = TRUE;

-- ═══════════════════════════════════════════════════════════════════════════
-- 幂等键（防重复提交）
-- ═══════════════════════════════════════════════════════════════════════════

CREATE TABLE idempotency_keys (
    key         TEXT PRIMARY KEY,                  -- 客户端生成的 UUID
    user_id     TEXT NOT NULL REFERENCES users (id),
    endpoint    TEXT NOT NULL,                     -- 'POST /delivery-requests'
    response    JSONB NOT NULL,                    -- 第一次的结果，原样回放
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_idem_created ON idempotency_keys (created_at);
-- 24 小时清理：由定时任务 DELETE WHERE created_at < now() - interval '24 hours'

-- ═══════════════════════════════════════════════════════════════════════════
-- 常用查询
-- ═══════════════════════════════════════════════════════════════════════════

-- 我的订单列表（relationship=sent, group=ACTIVE）
-- SELECT id, order_no, status, created_at
--   FROM orders
--  WHERE sender_user_id = $1
--    AND status IN ('ACCEPTED','PICKED_UP','IN_TRANSIT')
--  ORDER BY created_at DESC, id DESC
--  LIMIT 21;                                  -- 多取一条判断 hasMore

-- 激活订单统计（M-10 用）
-- SELECT status, count(*) FROM orders
--  WHERE sender_user_id = $1 OR carrier_user_id = $1
--  GROUP BY status;

-- 承运月收益（CarryRepository.monthlyEarnings）
-- SELECT coalesce(sum(offered_price_cents), 0)
--   FROM orders
--  WHERE carrier_user_id = $1
--    AND status = 'DELIVERED'
--    AND delivered_at >= $2 AND delivered_at < $3;
-- 注意：用 delivered_at 而不是 created_at —— 收益按送达月结算。

COMMIT;

-- ═══════════════════════════════════════════════════════════════════════════
-- 上线前检查
-- ═══════════════════════════════════════════════════════════════════════════
--
--   [ ] users.email 有唯一索引（不是普通索引）
--   [ ] 金额字段是 BIGINT（不是 NUMERIC / FLOAT）
--   [ ] orders 的 CHECK 约束都在（试插一条非法数据验证）
--   [ ] order_status_history 的触发器生效（试 UPDATE 一条，应报错）
--   [ ] routes 的 chk_publish_type_fields 生效（试插一条缺 destination 的 ROUTE）
--   [ ] 所有 user 归属字段都有 REFERENCES
--   [ ] 没有明文存储的密码或电话
