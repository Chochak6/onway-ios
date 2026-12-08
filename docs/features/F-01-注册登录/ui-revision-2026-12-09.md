# F-01 认证页修订规格（2026-12-09，Owner 人工检查提出）

> 状态：已派工（T95）。本文是验收依据，改完对照逐条核。

## 一、问题清单（带证据）

| # | 问题 | 证据 | 严重度 |
|---|---|---|---|
| 1 | **首屏是注册页**，用户要先看到「Create account」 | `OnwayApp.swift:47` `@State private var step: Step = .register` | 高（流程逻辑错） |
| 2 | **登录页可以滚动**，内容明明一屏放得下 | `AppScreen.swift:51` 无条件包 `ScrollView` | 中（体验怪） |
| 3 | **注册页字段顺序**：Display name 在 Email 前 | `RegisterContent.swift:81` 起顺序 name→email→password→confirm | 中（应先账号后密码） |
| 4 | **常驻提示太多**：注册页两条永久 hint（密码规则 + 邮箱不可改），首屏即注册时用户第一眼全是字 | `RegisterContent.swift:106`（passwordHint）、`:140`（emailImmutableNote） | 中（不美观） |

登录页本身字段顺序（email→password）是对的，问题 3 只在注册页。

## 二、裁决

| # | 裁决 | 理由 |
|---|---|---|
| 1 | 首屏改**登录**；注册从登录页的入口进 | Owner 指定。符合常规产品逻辑：老用户多于新用户 |
| 2 | `AppScreen` 加 `scrolls` 参数（默认 true 保持其它页行为），**认证两页传 false** | 一屏放得下的页面不该滚。不改默认值是因为 25 页里多数页内容超一屏 |
| 3 | 注册页顺序改：**Email → Password → Confirm → Display name** | Owner：「先是输入账号，才输入密码」。Display name 是资料项，放最后 |
| 4 | **删掉密码规则常驻 hint**（规则已在校验错误里：tooShort/tooLong/tooLongBytes 三态齐全，违规时才出现）；**邮箱不可改提示保留但降级**：只在 Email 字段通过格式校验后显示一行 caption | 密码 hint 是纯规则复述，错误态已覆盖；邮箱不可改是产品级告知（删了用户填错邮箱无法挽回），但不应常驻抢视觉 |

## 三、不动的

- 校验规则本身（AuthValidation 一行不改）
- 错误文案与多语言 key（只删 hint 的 key 若不再用，走 lint-xcstrings-keys-used 流程）
- 六态状态机与 ViewModel
- 快照基线流程：改 UI 必须重录受影响基线并全量绿（硬规则）

## 四、验收对照

1. `OnwayApp.swift` 首屏 = `.login`
2. `AppScreen` 有 `scrolls` 参数；LoginView / RegisterView 传 `scrolls: false`
3. `RegisterContent` 中 Email 的 AppTextField 行号 < Password 的行号 < Display name 的行号
4. `RegisterContent` 无 `passwordHint` 常驻渲染；emailImmutableNote 仅在 email 校验通过后出现
5. 全量 `swift test` 绿；受影响快照基线已重录且 G-16 绿
