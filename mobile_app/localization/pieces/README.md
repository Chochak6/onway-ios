# 文案分片

## 为什么分成多个文件

原来所有文案都在一个 `Localizable.xcstrings` 里。后果不是「文件大」，而是
**任何要加文案的两张卡永远无法并行**——它们都得改同一个文件，A 卡占着时
B 卡 claim 不到。

这个代价是实测的，一天内撞了四次：

| 卡 | 结果 |
|---|---|
| T176 | 等 13 个 key 进主干 |
| T191 | 同上 |
| T210 | 被 T208 占着三个 L10n 文件，等了 8 分钟 |
| T208 / T209 | 各带各的 key，合并时冲突 |

所以按功能拆：改 `carry.xcstrings` 的卡和改 `send.xcstrings` 的卡，
物理文件不重叠，可以同时跑。

## 只分「编辑」，不分「运行期表」

所有调用点都是 `L10n.text(key)` → `NSLocalizedString(key, bundle:)`，走单表。

**没有改成多表**，因为那要动 300+ 处调用点，任何一处漏改都会让界面显示 key 原文
—— 正是本项目踩过两次的事故（C4 的 `carry.available.detour`、C8 的整页 key）。

所以这些分片在构建前由 `scripts/merge-strings-pieces.py` 合并成单一
`localization/Localizable.xcstrings`，再编译成 `.lproj/Localizable.strings`。

## 怎么改

1. 只改你那张卡对应的 `<feature>.xcstrings`
2. 跑 `./scripts/gen-strings.sh` 重新生成 `.strings`
3. 跑 `./scripts/gate.sh`（G-25 查 key 缺失，G-26 查分片能否合并）

**不要手工编辑 `.lproj/*.strings`** —— 那是生成物，下次生成会被覆盖。
也不要直接编辑 `localization/Localizable.xcstrings` —— 它是合并产物。

## 分片清单

| 文件 | 覆盖的 key 前缀 |
|---|---|
| `auth.xcstrings` | `auth.*` `a1.*` |
| `carry.xcstrings` | `carry.*` |
| `home.xcstrings` | `home.*` |
| `me.xcstrings` | `me.*` |
| `orders.xcstrings` | `orders.*` |
| `send.xcstrings` | `send.*` `matches.*` |
| `main.xcstrings` | 其余（`common.*` `error.*` `a11y.*` `field.*` 等跨模块的） |

新增功能就加一个新分片，同时在 `scripts/merge-strings-pieces.py` 的
说明里补一行，并在本表登记。

## 一条硬规则

**同一个 key 不许出现在两个分片里。** 合并脚本会报冲突并退出 1，
G-26 会因此拦下。

理由：后合并的会静默覆盖前一个，于是「我改了文案但界面没变」变成一起
查不出原因的事故。
