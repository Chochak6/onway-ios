# T787 · 首页空态 · 真机证据

设备：iPhone 17 Pro · iOS 26.0 · 402×874（模拟器 `F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8`）

| 文件 | 说明 |
|---|---|
| `home-empty-en.png` | 英文空态（`Pickup location` / `Drop-off location`） |
| `home-empty-zh.png` | 中文空态（`取件地点` / `送达地点`） |

## 空态 7 处（对照设计稿 `~/.dsh/evidence/T767/flow/01-home-empty-light.png`）

| # | 项 | 实现 |
|---|---|---|
| 1 | P 主行 | `Pickup location` / `取件地点`，`AppColor.textTertiary`(ink3) + `.medium`(500) |
| 2 | P 副行 | `Search for a place, or pick it on the map` / `搜索地点，或在地图上选点`，13/400 secondary |
| 3 | D 主行 | `Drop-off location` / `送达地点`，同上 ink3 + 500 |
| 4 | D 副行 | `Where should this parcel be delivered?` / `这个包裹要送到哪里？` |
| 5 | thread | **虚线**（`dash: [4,4]` + `primaryBorderSoft`）；已填态是点线 `[0.01,4]` + `primary` |
| 6 | Next | **禁用**（`.disabled(isEmptyAddressCard)` → 灰底灰字） |
| 7 | 提示行 | `Add a pickup and a drop-off to continue.` / `添加取件和送达地点后继续。`，13/400 secondary、居中、上距 10pt |

空态**没有**联系人行、**没有** `+ Add recipient details *`（与设计稿一致）。

## 真机可见性（本卡核心）

`HomeView.swift:214/217` 原先把 `pickupAddress`/`dropoffAddress` 写死为 `.samplePickup`/`.sampleDropoff`，
导致**真机永远显示已填态、空态只在快照里存在**。本次改成：

```swift
@State private var pickupAddress = HomeSendAddress(name: "")
@State private var dropoffAddress = HomeSendAddress(name: "")
```

→ 首次进入就是空态（上面两张真机截图即证据）。`HomeContent` 的 `samplePickup`/`sampleDropoff`
默认值**未动**（30+ 处既有调用与已填态快照零回归）。

判空规则：`HomeSendAddress.name` trim 后为空 = 该侧未填；两侧都空 = 整卡空态
（`isEmptyAddressCard`）。单侧为空时该侧显示占位文案，整卡不算空态（Next 仍可用）。

## 文案（5 个新键，走 pieces 生成链）

| 键 | en | zh-Hans |
|---|---|---|
| `home.send.pickup.placeholder` | Pickup location | 取件地点 |
| `home.send.pickup.hint` | Search for a place, or pick it on the map | 搜索地点，或在地图上选点 |
| `home.send.dropoff.placeholder` | Drop-off location | 送达地点 |
| `home.send.dropoff.hint` | Where should this parcel be delivered? | 这个包裹要送到哪里？ |
| `home.send.empty.hint` | Add a pickup and a drop-off to continue. | 添加取件和送达地点后继续。 |

流程：改 `localization/pieces/send.xcstrings` → `gen-strings.sh` → `lint-strings-sync.sh` pass
→ **二次 `gen-strings.sh` 后 `git status` 无变化（收敛已验）**。未直接改 `.strings`。
