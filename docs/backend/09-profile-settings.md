# 09 · 资料与设置（Profile / Settings）

> 负责：个人资料、消息通知、支付方式、常用地址。
> 接口：`GET /users/me`、`PATCH /users/me`、`GET /notifications`、`POST /notifications/{id}/read`、`GET /payment-methods`、`GET|POST|PATCH|DELETE /addresses`。

**权威关系**：本目录为当前唯一权威。
**通用约定**见 `README.md` / `00-conventions.md`。

---

## 职责边界

| 本文件负责 | 不负责 |
|---|---|
| 当前用户的资料读写 | 注册/登录/会话 → `01-auth-session.md` |
| 通知列表与已读 | 订单状态推送的触发时机 → `06-orders.md` |
| 支付方式（**只读展示**） | 真实支付扣款（**本期不做，App 内不经手付款**） |
| 常用地址簿 CRUD | 地图/选点/逆地理（客户端 MapKit 本地完成） |

**一句重要的**：支付方式**只是展示**。本期没有任何扣款、支付、退款接口；`GET /payment-methods` 返回的是给「我的 → 支付方式」页面显示用的列表。

---

## 接口清单

| # | 方法 | 路径 | 说明 | 成功 |
|---|---|---|---|---|
| 1 | GET | `/users/me` | 读自己的资料 | 200 |
| 2 | PATCH | `/users/me` | 改自己的资料 | 200 |
| 3 | GET | `/notifications` | 通知列表 | 200 |
| 4 | POST | `/notifications/{id}/read` | 标记已读 | 200 |
| 5 | GET | `/payment-methods` | 支付方式（只读） | 200 |
| 6 | GET | `/addresses` | 地址簿列表 | 200 |
| 7 | POST | `/addresses` | 新增地址 | 201 |
| 8 | PATCH | `/addresses/{id}` | 改地址 | 200 |
| 9 | DELETE | `/addresses/{id}` | 删地址 | 200 |

---

## GET /users/me — 读资料

### 请求

无参数（身份来自 token）。`userId` 等 query 参数**静默忽略**。

### 响应

**200 OK**

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `userId` | string | 否 | `U-xxxxxxxx` |
| `displayName` | string | 否 | |
| `email` | string | 否 | 归一化后的完整邮箱 |
| `phone` | string | 是 | 本人可看完整号码 |
| `avatarUrl` | string | 是 | |
| `rating` | number | 是 | 0.0–5.0，无评分时 `null` |
| `completedOrders` | integer | 否 | 已完成单数（承运 + 寄件合计口径见下） |
| `sentOrders` | integer | 否 | 我发布的请求数 |
| `carriedOrders` | integer | 否 | 我承运并完成的单数 |
| `memberSince` | string | 否 | ISO 8601 UTC 带 `Z` |
| `isAdmin` | boolean | 否 | 只读 |

```json
{
  "userId": "U-a1b2c3d4",
  "displayName": "Meng",
  "email": "meng@example.com",
  "phone": "+60 12-345 6789",
  "avatarUrl": null,
  "rating": 4.9,
  "completedOrders": 18,
  "sentOrders": 42,
  "carriedOrders": 18,
  "memberSince": "2026-01-15T03:00:00Z",
  "isAdmin": false
}
```

### 业务规则

1. 鉴权 → `401`。
2. 用户不存在（token 有效但行被删）→ `401 UNAUTHENTICATED`（不返回 404，避免泄露）。
3. **绝不返回** `password` / `passwordHash` / `token`。
4. 统计字段实时计算或读缓存，口径必须与 `07` 的 `totalAmount` / `deliveredAt` 一致（不重复计已取消单）。

### 错误码

401、500。

---

## PATCH /users/me — 改资料

### 请求

| 字段 | 类型 | 必填 | 范围 | 校验 |
|---|---|---|---|---|
| `displayName` | string | 否 | 1–80（trim 后） | 空串或超长 → 400 |
| `phone` | string | 否 | ≤32 | 基本手机格式；传 `null` 表示清空 |
| `avatarUrl` | string | 否 | ≤512 | 必须是 http(s) URL；`null` 清空 |

**只传要改的字段**（部分更新）。**不可改的字段**：`email`、`userId`、`rating`、`isAdmin`、统计字段、`memberSince`、`createdAt`。

传了不可改字段 → **`400 VALIDATION_FAILED`**，`fieldErrors` 指明字段（这里用 400 而不是 403：是请求体不合法，不是权限问题；但若客户端试图改 `isAdmin` 且用户确实非管理员，返回 `403 ADMIN_ONLY`）。

### 响应

**200 OK**：返回更新后的完整资料（字段同 `GET /users/me`）。

### 业务规则

1. 鉴权 `401`。
2. 白名单校验；空 body（`{}`）→ 200 原样返回（幂等，不报错）。
3. `email` 修改需要单独的重验证流程（本期不做）→ 400。
4. 写库后返回最新值（不要返回请求体回显，否则派生字段是旧的）。

### 错误码

400 `VALIDATION_FAILED`、401、403 `ADMIN_ONLY`（改 `isAdmin`）、500。

---

## GET /notifications — 通知列表

### 请求

| 参数 | 类型 | 必填 | 范围 | 默认 |
|---|---|---|---|---|
| `page` | integer | 否 | ≥1 | 1 |
| `pageSize` | integer | 否 | 1–20 | 20 |
| `unreadOnly` | boolean | 否 | `true` / `false` | `false` |

### 响应

**200 OK** `{ items: [Notification], page, pageSize, total, unreadCount }`

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `notificationId` | string | 否 | |
| `type` | string | 否 | `ORDER_UPDATE` / `MATCH` / `SYSTEM` / `PROMO` |
| `title` | string | 否 | 已本地化或直接展示 |
| `body` | string | 否 | |
| `createdAt` | string | 否 | ISO 8601 UTC 带 `Z` |
| `readAt` | string | 是 | 未读为 `null` |
| `isRead` | boolean | 否 | `readAt != null` 的派生值（客户端两种都可能用） |
| `deepLink` | string | 是 | 如 `onway://orders/MY-2026-1201-0001` |

```json
{
  "items": [
    { "notificationId": "N-0001", "type": "ORDER_UPDATE", "title": "Your order was accepted",
      "body": "Siti accepted your delivery request.", "createdAt": "2026-12-01T02:20:00Z",
      "readAt": null, "isRead": false, "deepLink": "onway://orders/MY-2026-1201-0001" }
  ],
  "page": 1, "pageSize": 20, "total": 1, "unreadCount": 1
}
```

### 业务规则

1. 鉴权 `401`。
2. **只返回调用方自己的通知**（`user_id = sub`）。
3. 排序：`createdAt` 降序，同值按 `notificationId` 降序。
4. 分页上限 20。
5. 空结果 `200 + items: []`。

### 错误码

400、401、500。

---

## POST /notifications/{id}/read — 标记已读

### 请求

path `id`。无 body（或 `{}`）。

### 响应

**200 OK**：`{ "notificationId": "N-0001", "isRead": true, "readAt": "2026-12-01T03:00:00Z" }`

### 业务规则

1. 鉴权 `401`。
2. 不存在 → `404 NOTIFICATION_NOT_FOUND`。
3. **别人的通知 → `404 NOTIFICATION_NOT_FOUND`**（查看类，不确认存在性）。
4. **幂等**：已读再标一次返回 200，`readAt` 保持首次时间。

### 错误码

401、404、500。

---

## GET /payment-methods — 支付方式（只读）

### 请求

无参数。

### 响应

**200 OK** `{ items: [PaymentMethod] }`

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `paymentMethodId` | string | 否 | |
| `type` | string | 否 | `CARD` / `WALLET` / `CASH` |
| `brand` | string | 是 | `VISA` / `MASTERCARD` / …（`CASH` 为 `null`） |
| `last4` | string | 是 | **只给后四位**（`CASH` 为 `null`） |
| `expiryMonth` | integer | 是 | 1–12 |
| `expiryYear` | integer | 是 | |
| `holderName` | string | 是 | |
| `isDefault` | boolean | 否 | 至多一条为 `true` |

```json
{
  "items": [
    { "paymentMethodId": "PM-0001", "type": "CARD", "brand": "VISA", "last4": "4242",
      "expiryMonth": 11, "expiryYear": 2028, "holderName": "MENG", "isDefault": true },
    { "paymentMethodId": "PM-0002", "type": "CASH", "brand": null, "last4": null,
      "expiryMonth": null, "expiryYear": null, "holderName": null, "isDefault": false }
  ]
}
```

### 业务规则

1. 鉴权 `401`。
2. **只返回自己的**。
3. **硬要求：绝不返回完整卡号、CVV、磁条/芯片数据、token 化的支付凭据。** 只给 `last4` + brand + 有效期。
4. 本接口**只读**：没有 `POST` / `DELETE /payment-methods`（本期不支持增删卡）。
5. 本期**没有**扣款/支付/退款接口；`CASH` 表示线下现金。

### 错误码

401、500。

---

## 地址簿

### GET /addresses

| 参数 | 类型 | 必填 | 默认 |
|---|---|---|---|
| `page` | integer | 否 | 1 |
| `pageSize` | integer | 否 | 20（上限 20） |

**200 OK** `{ items: [Address], page, pageSize, total }`

`Address` 字段：

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `addressId` | string | 否 | |
| `label` | string | 是 | 如 `Home` / `Office` |
| `recipientName` | string | 否 | |
| `phone` | string | 否 | 本人地址簿，给完整号码 |
| `line1` | string | 否 | 街道门牌 |
| `line2` | string | 是 | 楼层/单元 |
| `city` | string | 否 | |
| `state` | string | 否 | |
| `postcode` | string | 否 | |
| `country` | string | 否 | 默认 `MY` |
| `latitude` | number | 否 | −90…90 |
| `longitude` | number | 否 | −180…180 |
| `isDefault` | boolean | 否 | 至多一条 |

```json
{
  "items": [
    { "addressId": "ADDR-0001", "label": "Home", "recipientName": "Meng",
      "phone": "+60 12-345 6789", "line1": "12 Jalan SS2/24", "line2": "Unit 8-3",
      "city": "Petaling Jaya", "state": "Selangor", "postcode": "47300", "country": "MY",
      "latitude": 3.1187, "longitude": 101.6212, "isDefault": true }
  ],
  "page": 1, "pageSize": 20, "total": 1
}
```

### POST /addresses

**请求**（必填项与上表同，除 `addressId` 由服务端生成）：

| 字段 | 类型 | 必填 | 范围 |
|---|---|---|---|
| `label` | string | 否 | ≤40 |
| `recipientName` | string | 是 | 1–80 |
| `phone` | string | 是 | 基本手机格式 |
| `line1` | string | 是 | 1–200 |
| `line2` | string | 否 | ≤200 |
| `city` | string | 是 | 1–80 |
| `state` | string | 是 | 1–80 |
| `postcode` | string | 是 | 1–16 |
| `country` | string | 否 | 默认 `MY` |
| `latitude` | number | 是 | −90…90 |
| `longitude` | number | 是 | −180…180 |
| `isDefault` | boolean | 否 | 默认 `false`；设为 `true` 时把其它条改为 `false` |

**201 Created**：返回完整 `Address`。

**规则**：鉴权 401；字段校验 400；单用户地址数上限 **50**（超了 400 `ADDRESS_LIMIT_REACHED` 或 400 `VALIDATION_FAILED`，写明一种即可）；`isDefault` 唯一性在同一事务内保证。

### PATCH /addresses/{id}

部分更新，字段白名单同上（不可改 `addressId`）。**200** 返回最新地址。
不存在 → `404 ADDRESS_NOT_FOUND`；别人的 → **`404 ADDRESS_NOT_FOUND`**（不确认存在性）；字段非法 → 400。

### DELETE /addresses/{id}

**200** `{ "addressId": "ADDR-0001", "deleted": true }`。
不存在 → 404；别人的 → 404。**幂等**：删两次第二次也 404（删除不是幂等操作，第二次确实没有对象了；若要 200 也可以，写明一种）。

---

## 依赖

| 依赖 | 用途 |
|---|---|
| `01-auth-session.md` | 鉴权、401、身份派生 |
| `06-orders.md` | 通知里的订单 deepLink 目标、统计口径 |
| `10-data-dictionary.md` | 通知类型、支付类型枚举 |
| `12-testing.md` | 本域验收用例 |
