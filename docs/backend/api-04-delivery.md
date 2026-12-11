# M-04 发布寄件请求

> 依赖：M-01 · 优先级：P0 · **这是产品的两个核心写接口之一**

---

## 接口

| 方法 | 路径 | 说明 | 认证 |
|---|---|---|---|
| POST | `/delivery-requests` | 发布寄件请求 | 是 |
| GET | `/delivery-requests/{id}` | 详情 | 是 |
| PATCH | `/delivery-requests/{id}` | 修改（仅 `PENDING` 可改） | 是 |
| POST | `/delivery-requests/{id}/cancel` | 取消 | 是 |

---

## 单位（先看这个，最容易搞错）

| 维度 | 单位 | 绝对不用 |
|---|---|---|
| 长度 | **m（米）** | ~~cm~~ |
| 载重 | **t（吨）** | ~~kg~~ |
| 体积 | **m³（立方米）** | ~~L（升）~~ |
| 金额 | **RM（马币）** | ~~¥ / $~~ |

> PRD 明确记录：W7 曾提出「体积用 cm、重量用 kg」，**该口径已被 W14 推翻**。
> 出现 cm / kg / L 就是实现错误。

---

## POST /delivery-requests

### 请求

```json
{
  "vehicleCategory": "VAN",
  "vehicleModel": "Cold Van 4.2m",
  "capacityLengthMeters": { "min": 3.8, "max": 4.3 },
  "capacityLoadTons": { "min": 1.5, "max": 2.0 },
  "capacityVolumeM3": { "min": 12.3, "max": 19.8 },
  "accessType": "SIDE",
  "temperature": "COLD",
  "cargoType": "LIGHT_CARGO",
  "pickupLocation": {
    "lat": 3.0738,
    "lng": 101.5183,
    "address": "Subang Jaya"
  },
  "dropoffLocation": {
    "lat": 3.1390,
    "lng": 101.6869,
    "address": "Kuala Lumpur"
  },
  "serviceType": "SCHEDULED",
  "scheduleMode": "EXACT_TIME",
  "pickupTimeExact": "2026-12-12T15:00:00+08:00",
  "cargoInfo": "Two boxes of books",
  "orderNote": "Call before arriving",
  "contactPhone": "01112345678",
  "offeredPrice": "18.00"
}
```

### 字段表

| 字段 | 类型 | 必填 | 规则 |
|---|---|---|---|
| `vehicleCategory` | Enum | 是 | 10 值，见 `data-dictionary.md` |
| `vehicleModel` | String | 是 | 1–64 字符，如 `Cold Van 4.2m` |
| `capacityLengthMeters` | `{min,max}` | 是 | 单位 **m**；`0 < min ≤ max ≤ 30` |
| `capacityLoadTons` | `{min,max}` | 是 | 单位 **t**；`0 < min ≤ max ≤ 100` |
| `capacityVolumeM3` | `{min,max}` | 是 | 单位 **m³**；`0 < min ≤ max ≤ 500` |
| `accessType` | Enum | 是 | `SIDE` / `TAIL` |
| `temperature` | Enum | 是 | `COLD` / `FROZEN` / `AMBIENT` |
| `cargoType` | Enum | 否 | 见 `data-dictionary.md` |
| `pickupLocation` | Object | 是 | `{lat, lng, address}` |
| `dropoffLocation` | Object | 是 | 同上 |
| `serviceType` | Enum | 是 | `EXPRESS` / `SAME_DAY` / `SCHEDULED` / `OPEN_BID` / `PRIORITY` |
| `scheduleMode` | Enum | 是 | `EXACT_TIME` / `TIME_WINDOW` |
| `pickupTimeExact` | ISO 8601 | 条件 | `scheduleMode=EXACT_TIME` 时必填；**不得早于当前时间** |
| `pickupWindowEarliest` | ISO 8601 | 条件 | `scheduleMode=TIME_WINDOW` 时必填 |
| `pickupWindowLatest` | ISO 8601 | 条件 | 必须**晚于** `earliest` |
| `cargoInfo` | String | 否 | ≤500 字符 |
| `orderNote` | String | 否 | ≤200 字符 |
| `contactPhone` | String | 否 | 电话格式，**加密存储**（见下） |
| `offeredPrice` | String(Decimal) | 否 | ≥0，两位小数；为空表示接受建议价 |

### 坐标校验

| 字段 | 范围 |
|---|---|
| `lat` | −90 ~ 90 |
| `lng` | −180 ~ 180 |
| `address` | 1–200 字符 |

**两点不能相同**：`pickupLocation` 与 `dropoffLocation` 的 `lat/lng` 完全一致时返回 400。

**为什么要拦**：同点取送没有意义，前端虽然校验了，但接口不能靠前端。

### 客户端提交这些字段 → 一律忽略

| 字段 | 为什么 |
|---|---|
| `senderId` / `senderUserId` | 身份从 token 推导 |
| `carrierId` / `carrierUserId` | 此阶段无承运方 |
| `status` | 服务端置 `PENDING` |
| `orderId` / `createdAt` | 服务端生成 |

**实现要求**：不要因为客户端传了就报错，**静默忽略**即可。报错会让前端调试困惑（它可能从详情接口拿到的对象直接回传）。

### `contactPhone` 加密存储

PRD M-04 §5.1 要求 `contactPhone` **加密存储**。

最低要求：**存密文，不要存明文**。AES-256-GCM 或同等。

如果本期来不及做加密：**至少不要放进日志、不要放进错误响应**。并在 code review 里标注 TODO。

### 响应 201

```json
{
  "orderId": "MY-2026-1212-0001",
  "status": "PENDING",
  "suggestedPrice": null,
  "hasCandidates": false,
  "createdAt": "2026-12-12T10:30:00+08:00"
}
```

| 字段 | 说明 |
|---|---|
| `orderId` | 格式 `MY-YYYY-MMDD-NNNN`，当日自增 |
| `status` | **恒为 `PENDING`** |
| `suggestedPrice` | 本期返回 `null`（M-08 未实现） |
| `hasCandidates` | 初始 `false` |
| `createdAt` | 服务端时间 |

### 订单号生成（并发安全）

`MY-2026-1212-0001` 的 `NNNN` 是当日序号。

**错误做法**：`SELECT COUNT(*) + 1` —— 并发下两个请求会拿到同一个号。

**正确做法**（任选）：

```sql
-- 方案 A：PostgreSQL 序列 + 日期分区
CREATE TABLE daily_order_seq (
  day DATE PRIMARY KEY,
  seq INT NOT NULL DEFAULT 0
);
INSERT INTO daily_order_seq (day, seq) VALUES (CURRENT_DATE, 1)
ON CONFLICT (day) DO UPDATE SET seq = daily_order_seq.seq + 1
RETURNING seq;
```

```sql
-- 方案 B：直接依赖数据库自增，显示时再格式化
-- orderId 用 bigserial，MY-2026-1212-NNNN 只在展示层拼
```

方案 B 更简单，**推荐**。订单号只要全局唯一且看起来对就行，不需要真的每天从 1 开始。

### 错误

| 状态 | code | 触发条件 |
|---|---|---|
| 400 | `VALIDATION_FAILED` | 字段格式不对，带 `fieldErrors` |
| 400 | `PICKUP_TIME_IN_PAST` | `pickupTimeExact` 早于当前时间 |
| 400 | `INVALID_TIME_WINDOW` | `latest` 不晚于 `earliest` |
| 400 | `SAME_PICKUP_AND_DROPOFF` | 取送点坐标相同 |
| 401 | `UNAUTHENTICATED` | token 无效 |

---

## GET /delivery-requests/{id}

### 响应 200

```json
{
  "orderId": "MY-2026-1212-0001",
  "status": "PENDING",
  "vehicleCategory": "VAN",
  "vehicleModel": "Cold Van 4.2m",
  "capacityLengthMeters": { "min": 3.8, "max": 4.3 },
  "capacityLoadTons": { "min": 1.5, "max": 2.0 },
  "capacityVolumeM3": { "min": 12.3, "max": 19.8 },
  "accessType": "SIDE",
  "temperature": "COLD",
  "cargoType": "LIGHT_CARGO",
  "pickupLocation": { "lat": 3.0738, "lng": 101.5183, "address": "Subang Jaya" },
  "dropoffLocation": { "lat": 3.1390, "lng": 101.6869, "address": "Kuala Lumpur" },
  "serviceType": "SCHEDULED",
  "scheduleMode": "EXACT_TIME",
  "pickupTimeExact": "2026-12-12T15:00:00+08:00",
  "pickupWindowEarliest": null,
  "pickupWindowLatest": null,
  "cargoInfo": "Two boxes of books",
  "orderNote": "Call before arriving",
  "contactPhone": "01112345678",
  "offeredPrice": "18.00",
  "suggestedPrice": null,
  "hasCandidates": false,
  "createdAt": "2026-12-12T10:30:00+08:00",
  "updatedAt": "2026-12-12T10:30:00+08:00"
}
```

**返回全部字段**（包括 `scheduleMode` 用不到的那些，值为 `null`）——前端解析时不必判断字段是否存在。

### 权限

**只有 `senderUserId` 本人能看。**

别人查 → **404 `NOT_FOUND`**，不是 403。

**为什么是 404**：403 会告诉对方「这个订单存在但你无权看」，等于泄露订单是否存在。404 什么都不告诉。

### 错误

| 状态 | code |
|---|---|
| 401 | `UNAUTHENTICATED` |
| 404 | `NOT_FOUND` |

---

## PATCH /delivery-requests/{id}

**只允许 `status = PENDING` 时修改。**

已接单（`ACCEPTED` 及之后）再改 → 409 `ORDER_NOT_EDITABLE`。

### 请求

只传要改的字段，**未传的保持不变**：

```json
{
  "cargoInfo": "Three boxes now",
  "orderNote": "Ring the bell twice"
}
```

### 可改字段

`cargoInfo`、`orderNote`、`contactPhone`、`offeredPrice`、
`pickupLocation`、`dropoffLocation`、`pickupTimeExact`、`pickupWindowEarliest`、`pickupWindowLatest`

### 不可改字段

`vehicleCategory`、`vehicleModel`、`capacity*`、`accessType`、`temperature`、`serviceType`

传了也忽略。

**为什么车型不能改**：车型决定了匹配池。改了等于换一个订单，应该取消重建。

### 响应 200

返回修改后的完整对象（同 GET）。

---

## POST /delivery-requests/{id}/cancel

### 请求

```json
{ "reason": "No longer needed" }
```

`reason` 可选，≤200 字符。

### 响应 200

```json
{
  "orderId": "MY-2026-1212-0001",
  "status": "CANCELLED",
  "cancelledAt": "2026-12-12T11:00:00+08:00"
}
```

### 允许取消的状态

`PENDING`、`ACCEPTED`（承运方还没取件）。

`PICKED_UP` 及之后 → 409 `ORDER_NOT_CANCELLABLE`。

### 错误

| 状态 | code | 触发条件 |
|---|---|---|
| 401 | `UNAUTHENTICATED` | |
| 404 | `NOT_FOUND` | 不是自己的订单 |
| 409 | `ORDER_NOT_CANCELLABLE` | 状态不允许取消 |

---

## 验证清单

- [ ] 完整请求返回 201，`status` 是 `PENDING`
- [ ] `orderId` 格式 `MY-YYYY-MMDD-NNNN`
- [ ] 客户端传 `senderId` 被忽略，数据库里是 token 对应的用户
- [ ] 客户端传 `status=ACCEPTED` 被忽略，仍是 `PENDING`
- [ ] `pickupTimeExact` 传过去时间 → 400 `PICKUP_TIME_IN_PAST`
- [ ] `scheduleMode=EXACT_TIME` 但没给 `pickupTimeExact` → 400 且 `fieldErrors` 指向该字段
- [ ] `scheduleMode=TIME_WINDOW` 但 `latest < earliest` → 400 `INVALID_TIME_WINDOW`
- [ ] 取送点坐标相同 → 400 `SAME_PICKUP_AND_DROPOFF`
- [ ] 别人查我的订单 → 404（不是 403）
- [ ] 已取消的订单再改 → 409
- [ ] 取消后再取消 → 409 `ORDER_NOT_CANCELLABLE`
- [ ] `offeredPrice` 传 `"18"` 和 `"18.00"` 都能接受，返回统一 `"18.00"`
- [ ] 响应里 `contactPhone` 是明文（用户自己要看），但数据库里是密文

---

## 附录：与当前前端实现的已知差异

**这份 spec 以 PRD 为准。前端目前是一个简化版，接后端前需要对齐。**

| 项 | 本 spec（PRD） | 前端当前实现 |
|---|---|---|
| 货物描述 | 车型 + 载重(t) + 体积(m³) + 长度(m) + 装卸方式 + 温控 | 包裹类型 + 长宽高(cm) + 重量(kg) |
| 起终点 | `{lat, lng, address}` 坐标 | 纯文本地址字符串 |
| 服务类型 | 5 种（Express / Same Day / …） | 无此字段 |
| 报价 | `offeredPrice` 可选 | 无此字段 |

对应代码：`mobile_app/Sources/OnwayDomain/Repositories.swift`

```swift
public struct RequestDraft {
    public var parcelName: String        // PRD 没有这个
    public var parcelType: String        // PRD 是 vehicleCategory
    public var weightKg: PositiveInt     // PRD 是 capacityLoadTons（t）
    public var pickup: GeoPoint          // 已对齐
    public var destination: GeoPoint     // 已对齐
    public var expectedPickupWindow: DateInterval
    public var userOfferedPrice: Money?  // 已对齐
}
```

### 后端该怎么处理这个差异

**按本 spec 实现，不要迁就前端现状。**

理由：spec 是长期契约，前端是临时实现。为了迁就临时实现而缩窄接口，
等前端做完对齐还要再改一次后端。

### 前端什么时候对齐

在接真后端之前。步骤：

1. 改 `RequestDraft` 为 PRD 字段（这是一次类型骨架变更，需要单独排期）
2. 改 B1 表单：包裹尺寸 → 车型芯片 + 载重/体积/长度区间
3. 改 B2：手输地址 → 地图选点（依赖 M-03）

**在第 1、2 步完成前，前端连不上这份 spec 的 `POST /delivery-requests`。**
这不是后端的问题，是前端还没做完。
