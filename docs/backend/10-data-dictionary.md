# 数据字典

> 全部枚举值与字段约束。**实现时逐字对照，不要自造值。**
>
> **权威层级**：字段与枚举以 `docs/api/BACKEND-SPEC.md` 为准；车型目录以 `03-routes.md`「车型两级目录与『其他』派生」节为真源（2026-12-14 定稿，已合入主干 `2c7bcdd`）。本文件与 SPEC 或 03 冲突时，以 SPEC / 03 为准并回写本文件，不得双实现。本版只收录已定稿口径；未定稿的扩展值（如 `More models` 内型号）仍是待核，不得预实现。时间只写 ISO 8601 UTC 且带 `Z` 后缀。

---

## 1. 车型目录真源（两级，只读跟随）

车型**只有类型与型号两级**，没有「运输方式」层。`vehicleCategory`（大类）是封闭枚举真源；`vehicleModel`（具体型号）只能从目录选，容量由型号带出。

### 1.1 `vehicleCategory`（10 值，封闭枚举）

承运车辆大类。M-04 与 M-06 共用。**大小写敏感，全部大写；枚举外值一律 `400 VALIDATION_FAILED`，不得默认成 `CAR`**（默认会让面包车被当轿车进匹配池）。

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

> 「典型载重」只是选型直觉，不是容量字段的取值；容量以 §1.3 的 Range 结构为准，不要拿典型值做硬过滤或提交值。

### 1.2 `vehicleModel`（11 项，只读跟随）

| # | 型号 |
|---|---|
| 1 | `Cold Van 4.2m` |
| 2 | `Cold Van 3.8m` |
| 3 | `Cold Van 5.2m` |
| 4 | `Cold Van 6.2m` |
| 5 | `Cold Van 6.8m` |
| 6 | `Cold Van 7.6m` |
| 7 | `Cold Van 9.6m` |
| 8 | `Cold Van 13m` |
| 9 | `Cold Van 15m` |
| 10 | `Cold Van 17.5m` |
| 11 | `Insulated Van 4.2m` |

规则：

- 选中大类后在上面 11 项中选具体型号；容量字段按 §1.3 **只读跟随型号带出，客户端不得手改**，目录外字面量 → `400 VALIDATION_FAILED`。
- 方式层已删：`Bicycle` / `Walk` 与历史笔误 `Runner` / `Cargo` 不在枚举内、不得提交、不得留兼容入口。旧五值 `transportMode`（`car`/`motorcycle`/`van`/`bicycle`/`walking`）是 SPEC 待回写区（见 §1.4），新实现**只认两级目录**，不得双实现。
- 产品文档 M-04/M-06 的 11 项里有一项是 `Insulated Mini Van` 而无 `Cold Van 6.2m`（与本表差集 1 进 1 出）；**以主卡 `03-routes.md` 为准**，产品侧差异只作待同步记录，不预实现第二个列表。

### 1.3 三维容量（`Range` 结构，`min ≤ max`）

容量不是单值，是三个**区间**。提交形态与匹配硬过滤（`04-delivery-browse.md` 第 1 条）共用同一结构：

```json
{
  "capacityLengthMeters": { "min": 3.8, "max": 4.3 },
  "capacityLoadTons":     { "min": 1.5, "max": 2.0 },
  "capacityVolumeM3":     { "min": 12.3, "max": 19.8 }
}
```

| 字段 | 类型 | 单位 | 约束 |
|---|---|---|---|
| `capacityLengthMeters` | `{min, max}` Range<number> | **m（米）** | `0 < min ≤ max`，全局上限 30（见 §12） |
| `capacityLoadTons` | `{min, max}` Range<number> | **t（吨）** | `0 < min ≤ max`，全局上限 100（见 §12） |
| `capacityVolumeM3` | `{min, max}` Range<number> | **m³（立方米）** | `0 < min ≤ max`，全局上限 500（见 §12） |

示例区间 `3.8–4.3 m / 1.5–2.0 t / 12.3–19.8 m³` 是容量摘要的**形状示例**（M-04/M-06 的 Length/Load/Volume 摘要），**不是 11 个型号各自的容量表**——逐型号数值未定稿，不得按示例横推整表，也不得拿典型载重（§1.1）代替。实现里型号到三维区间的映射必须来自同一份目录真源（见 §1.4），未发布前不得在两端各复制一份表。

### 1.4 版本约定（前后端共用同一真源，不得各复制一份）

| 项 | 约定 |
|---|---|
| 唯一真源 | 本节 §1.1–§1.3（大类 10 值 + 型号 11 项 + 三维 Range 形状）是唯一真源。**落库以本节为准**：SPEC §3/§7.4 的五值 `transport_mode` 与升数 `capacity_liters` 随回写废弃，不能与真源并存实现。 |
| 谁能改 | 目录是**服务端发布读**。客户端只消费服务端下发的大类枚举与型号列表（及其随附只读容量），随包静态表只能是临时实现，发布时必须切到服务端真源；两端各维护一份表必漂移，禁止。 |
| 变更纪律 | 新增大类/型号或改容量区间表结构 → 先改本节 + `03-routes.md` 真源、回写 SPEC，再同步前端。枚举**只增不删改名**（已发布值不可回滚，见 §5「不限制」派生与 U-3 理由）；改容量数值不动枚举值，但两端必须在同一目录版本下联调。 |
| 版本漂移处置 | 客户端提交目录外 `vehicleCategory`/`vehicleModel` → `400 VALIDATION_FAILED`（不兜底默认）。两端目录对不上时以最新发布真源刷新，**不做模糊匹配或别名映射**（`Runner`/`Cargo`/`Bicycle`/`Walk` 都按未知值拒绝）。 |
| 待回写（已标注） | SPEC §3 `routes` 表与 §7.4 仍是旧五值形态，冲突标注在 `03-routes.md` 对应节；统一回写另卡处理，本字典不预写 SPEC 未来字段名。 |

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

### 5.1 「其他」与「不限制」（定稿，与货物其他同形）

| 项 | 口径（定稿） |
|---|---|
| 「其他」开关 | 承运方勾选「其他」后出现手输备注框，文本 ≤ 500 字符；未勾选时**字段不出现**（不要传空字符串假装已选）。 |
| 文本字段落点 | **推荐定稿已落字（U-3）：新增独立文本字段 `otherNote?: string`（≤ 500），枚举保持封闭**——`restrictionTags` 枚举不变，「其他」只往文本字段写。备选是给枚举各扩一个 `OTHER` 值（枚举发布不可删且仍需文本，最终枚举+文本双写），**本期不采用**。 |
| 字段名（承运路线） | 承运路线落点是 `restrictionNote`（与标签数组并列的备注文本，≤ 500；未勾「其他」→ `null` 或不出现）。与货物 `otherNote` 是**同一形态约定下的两个落点**，字典 §5.1 与 §6.1 分开列，不要合并成一个全局字段，也不要在枚举里加 `OTHER`。 |
| 「不限制」 | **派生值，不设独立枚举**：三标签全不选 + 「其他」未勾 → `restrictionTags = []`、`restrictionNote = null`（或不出现），展示层显示「不限制」。保留开关外观时必须与三标签 + 其他**全互斥**（开不限制→其余全关且禁用；选任一→不限制自动关闭）。 |
| 匹配口径 | `restrictionTags = []` 表示什么都接（不限制）；非空时按 `04-delivery-browse.md` 硬过滤第 2 条判定。 |

---

## 6. `cargoType`（可选，M-04）

| 值 | 中文 |
|---|---|
| `LIGHT_CARGO` | 轻货 |
| `DOCUMENTS` | 文件 |
| `FOOD` | 食品 |
| `ELECTRONICS` | 电子产品 |
| `FURNITURE` | 家具 |

**本期可以不传**（字段是可选的）。货物选「其他」不走扩枚举，走 §6.1 的独立文本字段。

### 6.1 货物「其他」（U-3 定稿：独立文本字段，不扩枚举）

| 项 | 口径 |
|---|---|
| 落点（已定稿，不再二选一待核） | **独立文本字段 `otherNote`**：`parcelType` 选「其他」时必填 `otherNote`（≤ 500 字符）；`parcelType` 枚举保持封闭（本节上表五值不变），**不新增 `OTHER` 枚举值**。备选（扩 `OTHER` 枚举）因枚举发布不可删、且仍需文本双写，本期不采用。 |
| 校验口径 | `parcelType` 为「其他」且 `otherNote` 缺失 / 空白 / 超 500 → `400 VALIDATION_FAILED`，`fieldErrors[].field = "otherNote"`。未选「其他」却传了 `otherNote` → **静默忽略**（不落库、不回显）。 |
| 字段形态 | 请求体可选字段；未选「其他」时**整字段不出现**（不传 `null`、不传空串）。回显与草稿只在选中「其他」时读它。 |
| 与限制备注的关系 | 与 §5.1 的承运路线 `restrictionNote` 是同一形态约定（文本承载可变部分、枚举保持封闭），但落点不同（货物走 `otherNote`、路线走 `restrictionNote`），不要揉成一个字段，也不要给两个枚举都加 `OTHER`。 |

---

## 7. `status`（6 值）

| 值 | 中文 | 终态 | 所属 group |
|---|---|---|---|
| `PENDING` | 等待中 | 否 | `PENDING` |
| `ACCEPTED` | 已接单 | 否 | `ACTIVE` |
| `PICKED_UP` | 已取件 | 否 | `ACTIVE` |
| `IN_TRANSIT` | 运输中 | 否 | `ACTIVE` |
| `DELIVERED` | 已送达 | **是** | `completed` |
| `CANCELLED` | 已取消 | **是** | `completed` |

**注意 `CANCELLED` 属于 `completed` 组**——它结束了，不是还在等。

> 本节两个维度要分清：**状态值**是六个全大写词（`PENDING`…`CANCELLED`，见状态机）；**`group` 查询参数**是小写过滤组（`pending` / `active` / `completed` / `all`，见 `07-orders-mine.md` 与 SPEC §7.10）。`completed` 只是筛选分组的名字，不是第七个状态，也不要把分组名当状态值提交。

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
| 金额 | **RM（马币）** | 对象 `{cents, currencyCode}`，整数分（见 §15），**不是字符串金额** |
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
| `otherNote`（货物「其他」） | 0 | 500 |
| `restrictionNote`（路线限制「其他」） | 0 | 500 |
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
| `userOfferedPrice.cents` | 0 | — | 寄件人自报价，整数分；只落库记录，不参与建议价计算（金额对象见 §15） |
| `pageSize`（分页） | 1 | 20 | 默认 20，硬上限 20；**超过截断为 20，不报错**（参数名是 `page`/`pageSize`，不是 `limit`；页码超末页返回空列表，不是错误） |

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
2. **不接受未定义值**。收到 `status: "FOO"` → 400 `VALIDATION_FAILED`，
   不能默认成某个值。
3. **不接受 null 表示「不筛选」**。可选筛选参数用**不传**表示不筛选，
   不要用 `null`。

第 3 条的理由：`null` 和「传了个空」在查询串里无法区分，
实现容易写出 `WHERE status = NULL` 这种永远为假的查询。

另注意字段级校验的口径：枚举外 / 格式非法一律落 `400 VALIDATION_FAILED`，`fieldErrors[].field` 用点号路径（如 `otherNote`、`vehicleCategory`）；不要为枚举错误自造其他错误码，也不要把「未选其他却多传 `otherNote`」当错误（§6.1 静默忽略）。

---

## 15. 金额类型 `Money` 与价格字段（`suggestedPrice` / `totalAmount` / `priceRM`）

所有金额走同一对象结构，**没有「字符串金额」这一种表示**：

| 字段 | 类型 | 可空 | 说明 |
|---|---|---|---|
| `cents` | integer | — | 整数分，**不得为负**；`0` 只在业务真的等于 0 时出现，不得拿 0 表示失败/未知（SPEC §5.5） |
| `currencyCode` | string | — | 币种代码，本期为 `MYR`；`Money` 对象内必填，客户端不得自创币种拼装 |

`Money` 对象 = `{ "cents": <int>, "currencyCode": "MYR" }`。任何金额字段出现数值或字符串两种形态都是实现错误。

| 金额字段 | 类型（字典层） | 可空口径 | 语义（不得混用） |
|---|---|---|---|
| `suggestedPrice` | `Money \| null` | 路线服务失败或未定价时为 `null` | **建议价**：系统估算的参考价（对象可空），路线失败仍 `201`。U-5 定稿为**单一值**，不做区间对象 `{lowCents, highCents, currencyCode}`（备选牵动 `totalAmount` 取值端，本期不采用）。 |
| `totalAmount` | `Money \| null` | **`PENDING` / `CANCELLED` 或未定价时为 `null`**；非空时等于 `suggestedPrice` | **已确定金额**：不是建议价，也不能拿建议价顶替（`PENDING` 拿建议价顶替 = 把系统估的价说成双方已定的价）。为 `null` 时客户端**不得当 `0`**，页面显示「金额待定」。 |
| `priceRM` | `Money` | 本期非空对象（候选报价恒为已报价金额） | **候选承运方报价**，不是建议价、不是订单已收金额；只出现在候选下发（见 §16）。 |
| `userOfferedPrice` | `Money`（可选） | 可不传 | 寄件人自报价，只落库记录，不参与建议价计算。 |

> 字典层只定义类型与可空性；逐接口响应示例以 SPEC §5.6.1 / §7.10 与 `04`/`07` 为准。订单摘要里 `suggestedPrice` 是「字段必有、值可为 `null`」，不要把「字段缺席」与「值为 `null`」混为一谈（区分见 `04`）。

---

## 16. 候选下发口径（详情接口 `matchResult.candidates[]`）

候选只在**详情接口形态一**下发（有合格候选时）。本节是字典层对下发字段集的终核，逐字段必填与排序语义见 `04-delivery-browse.md` 与 SPEC §7.3：

| 字段 | 类型与约束 |
|---|---|
| `displayName` | string，承运方姓名，直接上屏（线下认人）；别名 `carrierDisplayName` 同义，线缆以 `displayName` 为准 |
| `vehicleModel` | string，必须在 §1.2 的 11 项目录内；示例里的 `Cold Van` 是截短展示值，全称以目录字面量为准 |
| `plateNumber` | string，1–16 字符（§11）；如 `WQK 8184`。与 `vehicleModel` 一起出现（认车），缺一即不合规 |
| `etaMinutes` | integer，预计到取件点分钟数（别名 `etaToPickupMinutes` 同义）；线缆以 `etaMinutes` 为准 |
| `matchPercent` | integer，0–100，**服务端算好下发**（`matchPercent = round(score × 100)`） |
| `score` | number，0.0–1.0，保留 4 位小数；排序与阈值判定用它 |
| `priceRM` | `Money` 对象（§15），候选报价 |
| `carrierId` / `requestId` | 标识字段（卡片跳转与参与判定必需；不要因「只回六字段」误删） |
| `detour` / `timeWindowFit` | 附加对账字段（`detour.meters > 0`；`timeWindowFit` 与时间兼容度同源）——仍按 `04` 下发，字典层不另立删除 |

**U-4 定稿（已落字）**：接口只回总分 `score` / `matchPercent`，**分数三分量（路线/容量/时间）与绕路罚分不展开下发**（调参排障看服务端日志，不进响应体）。「只回总百分比」就是本期采用的备选形态，已实现为「只回总分」；不要再下发分量原值让客户端自算。

排序与门槛（字典层只记口径，算法真源在 `04`）：按 `score` 严格降序，同分 `carrierId` 升序；低于服务端阈值的候选不进列表；`candidateLimit` 默认 20。没有合格候选走形态二（正常业务结果，不是错误），路线服务失败走形态三（错误码见 `09` 的 `ROUTE_SERVICE_UNAVAILABLE`）——**空结果不得用错误码冒充**。
