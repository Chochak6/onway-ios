# 数据字典

> 全部枚举值与字段约束。**实现时逐字对照，不要自造值。**

---

## 1. `vehicleCategory`（10 值）

承运车辆的类别。M-04 与 M-06 共用。

| 值 | 中文 | 典型载重 |
|---|---|---|
| `MOTORCYCLE` | 摩托车 | 0.05–0.1 t |
| `CAR` | 轿车 | 0.1–0.3 t |
| `SMALL` | 小型货车 | 0.5–1.0 t |
| `FOUR_WHEEL` | 四轮车 | 0.8–1.5 t |
| `MINI_VAN` | 小型面包车 | 1.0–1.5 t |
| `VAN` | 面包车 | 1.5–2.0 t |
| `MEDIUM` | 中型货车 | 2.0–5.0 t |
| `LARGE` | 大型货车 | 5.0–10.0 t |
| `IVECO` | 依维柯 | 1.5–3.0 t |
| `MICRO_CARGO` | 微型货车 | 0.5–1.0 t |

**大小写敏感，全大写。**

---

## 2. `serviceType`（5 值）

| 值 | 中文 | 含义 |
|---|---|---|
| `EXPRESS` | 加急 | 尽快送达 |
| `SAME_DAY` | 当日达 | 当天内送达 |
| `SCHEDULED` | 预约 | 指定时间 |
| `OPEN_BID` | 开放报价 | 承运方出价，价格可议 |
| `PRIORITY` | 优先 | 排在普通单之前 |

---

## 3. `temperature`（3 值）

| 值 | 中文 | 含义 |
|---|---|---|
| `COLD` | 冷藏 | 2–8 °C |
| `FROZEN` | 冷冻 | 低于 −18 °C |
| `AMBIENT` | 常温 | 无温控 |

---

## 4. `accessType(s)`（2 值）

**M-04 用单数 `accessType`，M-06 用复数 `accessTypes`（数组）。**

这个不一致来自 PRD，不是笔误：
- 寄件方只关心「从哪边卸货」→ 单选
- 承运方可能两侧都能开 → 多选

| 值 | 中文 |
|---|---|
| `SIDE` | 侧开门 |
| `TAIL` | 尾门 |

**M-06 的 `accessTypes` 至少一项，空数组 → 400。**

---

## 5. `restrictionTags`（3 值，仅 M-06）

承运方声明「我接不了什么」。

| 值 | 中文 | 含义 |
|---|---|---|
| `SMALL_CARGO` | 只接小件 | 大件不接 |
| `COLD_CHAIN` | 需冷链 | 只接冷链货 |
| `NO_FRAGILE` | 不接易碎 | 易碎品不接 |

**与前端互斥项的对应**：前端 C3 有「不限制」选项，它**不是**一个 tag，
而是 `restrictionTags: []`（空数组 = 什么都接）。

---

## 6. `cargoType`（可选，M-04）

| 值 | 中文 |
|---|---|
| `LIGHT_CARGO` | 轻货 |
| `DOCUMENTS` | 文件 |
| `FOOD` | 食品 |
| `ELECTRONICS` | 电子产品 |
| `FURNITURE` | 家具 |
| `OTHER` | 其他 |

**本期可以不传**（字段是可选的）。

---

## 7. `status`（6 值）

| 值 | 中文 | 终态 | 所属 group |
|---|---|---|---|
| `PENDING` | 等待中 | 否 | `PENDING` |
| `ACCEPTED` | 已接单 | 否 | `ACTIVE` |
| `PICKED_UP` | 已取件 | 否 | `ACTIVE` |
| `IN_TRANSIT` | 运输中 | 否 | `ACTIVE` |
| `DELIVERED` | 已送达 | **是** | `COMPLETED` |
| `CANCELLED` | 已取消 | **是** | `COMPLETED` |

**注意 `CANCELLED` 属于 `COMPLETED` 组**——它结束了，不是还在等。

---

## 8. `publishType`（2 值，仅 M-06）

| 值 | 含义 |
|---|---|
| `ROUTE` | 走固定路线，顺路带货 |
| `SERVICE_AREA` | 在某个区域内接单 |

---

## 9. `scheduleMode`（2 值，M-04）

| 值 | 含义 | 配套字段 |
|---|---|---|
| `EXACT_TIME` | 精确时刻 | `pickupTimeExact` |
| `TIME_WINDOW` | 时间窗 | `pickupWindowEarliest` + `pickupWindowLatest` |

---

## 10. 单位（绝对不许混用）

| 维度 | 单位 | 字段后缀 |
|---|---|---|
| 长度 | **m（米）** | `...M` / `...Meters` |
| 载重 | **t（吨）** | `...T` / `...Tons` |
| 体积 | **m³（立方米）** | `...M3` |
| 金额 | **RM（马币）** | 无后缀，字符串两位小数 |
| 距离 | **km（公里）** | `radiusKm` |

看到 `cm` / `kg` / `L` 就是实现错误。

---

## 11. 字段长度约束

| 字段 | 最小 | 最大 |
|---|---|---|
| `email` | 3 | 254 |
| `password` | 8 | 64（UTF-8 ≤72 字节） |
| `displayName` | 1 | 50 |
| `plateNumber` | 1 | 16 |
| `vehicleModel` | 1 | 64 |
| `cargoInfo` | 0 | 500 |
| `orderNote` | 0 | 200 |
| `contactPhone` | 7 | 20 |
| `startAreaName` / `destinationAreaName` / `areaName` | 1 | 120 |
| `address` | 1 | 200 |
| `keyword`（搜索） | 1 | 100 |
| 取消原因 `reason` | 0 | 200 |

---

## 12. 数值范围

| 字段 | 最小 | 最大 | 说明 |
|---|---|---|---|
| `capacityLengthMeters` | >0 | 30 | 米 |
| `capacityLoadTons` | >0 | 100 | 吨 |
| `capacityVolumeM3` | >0 | 500 | 立方米 |
| `radiusKm` | 0.5 | 50.0 | 公里 |
| `lat` | −90 | 90 | |
| `lng` | −180 | 180 | |
| `offeredPrice` | 0 | — | 无上限 |
| `limit`（分页） | 1 | 50 | M-11 是 50；M-06 的 mine 是 100 |

**Range 类型的约束**：`min ≤ max`，两者都 >0。

---

## 13. 客户端不得提交的字段（全部接口通用）

| 字段 | 为什么 |
|---|---|
| `senderId` / `senderUserId` | 从 token 推导 |
| `carrierId` / `carrierUserId` | 从 token 推导 |
| `userId` | 从 token 推导 |
| `status` | 服务端状态机决定 |
| `orderId` / `routeId` | 服务端生成 |
| `createdAt` / `updatedAt` | 服务端生成 |
| `isActive` / `isDeleted` | 内部字段 |

**行为**：客户端传了 → **静默忽略**，不报错。

**为什么忽略而不报错**：前端可能把详情接口返回的对象整体回传
（这是常见的「读-改-写」模式）。报错会让这种用法直接失败，
而它本身并没有恶意。

---

## 14. 枚举校验的通用要求

1. **大小写敏感**。`pending` ≠ `PENDING`。
2. **不接受未定义值**。收到 `status: "FOO"` → 400 `INVALID_FORMAT`，
   不能默认成某个值。
3. **不接受 null 表示「不筛选」**。可选筛选参数用**不传**表示不筛选，
   不要用 `null`。

第 3 条的理由：`null` 和「传了个空」在查询串里无法区分，
实现容易写出 `WHERE status = NULL` 这种永远为假的查询。
