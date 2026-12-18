# T789 · 单侧缺地址要拦住 Next · 真机证据

设备：iPhone 17 Pro · iOS 26.0 · 402×874（模拟器 `F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8`）

| 文件 | 状态 | 预期 |
|---|---|---|
| `partial-pickup-only.png` | P 已填（Pavilion）、D 空 | **Next 灰态禁用** + 提示「Add a drop-off location to continue.」 |
| `both-filled.png` | P、D 都已填 | Next 可用（深底白字）、**无提示行**、thread 是点线（非虚线） |

## 修的是什么

`HomeContent.isEmptyAddressCard` 原为 `isEmpty(pickup) && isEmpty(dropoff)` —— **只有两侧都空才禁用**。
实测路径：空态进入 → 只给 P 选点 → 回首页 → **Next 可点** → 进入包裹页 → 填完包裹和时间 →
到 Review 点 Submit 才报「缺坐标」→ **用户白填一遍**。

改成 `||`（任一侧缺即拦），让用户在首页就被拦住。
`buildRequestDraft` / `sendNeedMapPin` 那道最后防线**保留不动**（本卡只是提前拦，不是替代）。

## 三个自判点（Lead 要求说明）

1. **提示文案细分了**：两侧都空用设计稿原句「Add a pickup and a drop-off to continue.」；
   只缺 D 时用「Add a drop-off location to continue.」；只缺 P 时用「Add a pickup location to continue.」。
   理由：只缺一侧时原句「添加取件和送达地点」与实际状态不符，会让用户以为取件也没填。
   新增 2 个键 `home.send.empty.hint.pickup` / `.dropoff`，走 pieces → gen-strings 生成链。
2. **thread 虚线保持走 `isEmptyAddressCard`**：改 `||` 后变成「任一侧缺就虚线」。
   判断：**保持**——虚线语义是「路线未成形」，只有一端有地址时路线确实没成形，与设计稿空态一致。
3. **已填那侧显示不受影响**：`isEmpty` 是按侧的，`partial-pickup-only.png` 里 P 行仍是正常地名 +
   区域 + 联系人（ink/600），只有 D 行走占位样式。

## 文案生成链
`localization/pieces/send.xcstrings` → `./scripts/gen-strings.sh` → `./scripts/lint-strings-sync.sh` pass
→ 二次 `gen-strings.sh` 后 `git status` 无变化（收敛已验）。未直接改 `.strings`。
