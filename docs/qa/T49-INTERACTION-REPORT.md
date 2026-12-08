# T49 交互验证报告 —— F-01 认证流程的真实交互（非离屏）

> 验证对象：`OnwayApp.app`（`com.onway.app`，PR #11 产物，构建路径 `/tmp/onway-dd/Build/Products/Debug-iphonesimulator/OnwayApp.app`）
> 验证方式：真实模拟器 + UI driver 点击/输入，每条 before → 操作 → after 截图，全部人为看图后记录。
> 截图目录：[`docs/screenshots/interaction/`](../screenshots/interaction/)（40 张 PNG）

---

## 0. 结论：**不建议放行**

三条阻断项，全部是离屏快照永远测不出来的：

| # | 问题 | 严重度 | 证据 |
|---|---|---|---|
| 1 | **注册成功后不跳页、无任何成功反馈，且按钮立刻恢复可用** → 用户以为没提交成功，再点一次收到「邮箱已注册」，账号明明建好了却提示错误 | 阻断 | `ios27-03-tap-createaccount-after.png`、`ios27-05-tap-signin-before.png`（409 卡片）、日志 `register #2` |
| 2 | **提交后键盘自动回弹到确认密码框，把成功/错误提示顶到键盘下方（屏幕之外）** → 提交后用户看不到任何反馈 | 阻断 | `a-network500-instant.png`（提示可见）vs `a-network500-after.png`（提示被键盘盖住） |
| 3 | **iOS 26.0 上两个密码框被系统的「Automatic Strong Password」覆盖层接管**：输入不落字、显示英文内部占位文案，注册流程在 26.0 上根本走不完 | 阻断（26.0 专属） | `02-fill-four-fields-after.png` |

键盘遮挡（非阻断，但有体验问题）：见 §3，主按钮 Create account 与 Sign in 链接在键盘弹出时被遮住。

---

## 1. 环境与设备

| 用途 | 设备 | 系统 | UDID | 备注 |
|---|---|---|---|---|
| 主验证（下半场） | iPhone 17 Pro | iOS 27.0 | `3E268C98-ECB2-4A48-BAA0-5F91C5F00A18` | **本任务自建**（name=`T50-iOS27-Verify`）。原因见下方「设备替换说明」 |
| 主验证（上半场） | iPhone 17 Pro | iOS 26.0 (23A343) | `F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8` | Lead 最初指定；15:10 后被关机移除 |
| 对照 | iPhone 17 Pro | iOS 27.0 | `87B08E65-9BFB-444A-9671-FF0DFEEDB2F2` | Lead 指定；取证期间被外部操作干扰（App 反复被切后台，见下方说明），无法稳定取证 |

**设备替换说明（必须记录）**：Lead 指定的 `87B08E65` 在 15:12–15:13 之间多次在操作中途把 App 切到后台（点击 Display name → 输入 → 截图时已回到主屏，进程仍存活）。为保证证据可复现，改用**同机型同运行时**（iPhone 17 Pro / iOS 27.0）的自建设备 `3E268C98`，系统版本一致，结果可比。

> **事实与推断分开写（T133 补，评审 R-20261209-0657 第 5 项）**
>
> **可证事实**（有截图或系统日志）：
> - 15:12–15:13 期间 `com.onway.app` 多次在操作中途退到后台，进程仍存活；
> - 同一时段该设备主屏上出现 `Device Kit`、`DSH`、`岛助手` 三个非本任务的 App（截图可见）；
> - 下方「外部干扰」三条日志（重装 / 卸载 / shutdown）均确有其事。
>
> **以下为推断，不是事实**：这些操作「来自其它会话」。
> 日志只能证明**发生了**重装、卸载与 shutdown，**不能证明是谁做的** ——
> 系统日志不记录发起方的会话身份，当时的构建目录（如是否为 `/tmp/onway-review-dd` 那条构建链）
> 也未留存到可复核的程度。原文写「被其他会话占用」「其它会话的 App」是合理推测，
> 但落档时不应写成事实，故此处明确标注为**推断**。
>
> 这一区分不影响任何结论：换设备的理由是「取证被干扰、不可复现」，
> 干扰**确实发生**（事实），至于谁造成的与本报告结论无关。

另外记录到的外部干扰（与我无关，均有日志）：
- 15:01:38 `com.onway.app` 被**重新安装并重启**（我的操作发生在 14:57）
- 15:02:13 `com.onway.app` 被**卸载**（`installcoordinationd`: `IX terminating bundleIDs for uninstallation`）
- 15:10:23 iOS 26.0 模拟器被 **shutdown**

**「故意做错」用的故障注入**：仓库源码**未改动**。为诱导 500 与可观测的请求计数，把 `mobile_app/` 复制到 `/tmp/t50h-mobile_app`，在副本里做两件事并在报告里注明：
1. `AuthFlowRoot` 读 `SIMCTL_CHILD_ONWAY_QA_*` 环境变量配置 Mock（延迟 / 500 / 断网）；
2. `AuthRepositoryMock.register` 打一行 `NSLog("[QA-T50] register #n <email>")`，用于统计真实请求次数。
构建产物 `com.onway.app.qa`（临时目录 `/tmp/t50h-dd/`，验证完即清理、不入库），与正式包并存于同一台设备。**所有结论的主证据仍来自正式包 `com.onway.app`；变体包只用于「请求次数」和「500 提示」这种外部不可观测项。**

---

## 2. 六条交互：动作 | 有反应吗 | 状态对不对 | 截图路径

| # | 动作 | 有反应吗 | 状态对不对 | 截图路径（before / after） |
|---|---|---|---|---|
| 1 | 点 Display name 并输入 | **有**：获焦（光标出现）→ 键盘弹出 → 逐字回显 | 对。键盘占用 345pt（26.0）/ 323pt（27.0），输入框本身未被遮 | `01-tap-displayname-before.png` / `01-tap-displayname-after.png`（26.0）；`ios27-01-*.png`（27.0） |
| 2 | 依次填完四个字段 | **26.0：不完整**。Display name、Email 正常回显；两个密码框进入「Automatic Strong Password cover view text」状态，输入不落字（详见 §5-1）。**27.0：四个字段全部正常**，密码显示为 12 个圆点 | 26.0 不对；27.0 对 | `02-fill-four-fields-before.png` / `02-fill-four-fields-after.png`（26.0）；`ios27-02-*.png`（27.0） |
| 3 | 点 Create account | **请求确实发出去了，但界面上零反馈**：提交前与提交后 2 秒的整屏截图 **sha256 完全相同**（`d592941f4ab2`），按钮无 loading、无 toast、无跳页；直到第三次点击（键盘已收起）才出现 `This email is already registered.`，反证前面那次提交真的建了号。变体包（注入 2000ms 延迟）才能看到 spinner + 按钮变灰 | 26.0 无法验证（表单填不完）；27.0 **状态不对**：成功也无任何可见变化 | `ios27-03-tap-createaccount-before.png` / `-after.png`（哈希相同）；`ios27-04-after-third-tap-409-visible.png`（409 反证）；`qa-rapid5-latency-loading.png`（loading 态） |
| 4 | 注册成功后有没有跳页 | **没有跳页**。落点仍是 Create account 表单，四个字段保持原值 | **不对**。账号已建（409 反证），但 UI 停在原地，用户无从判断成功；再点一次会收到「邮箱已注册」，而且这条 409 **又被键盘盖住**（`ios27-04-409-hidden-by-keyboard.png`），用户看到的是「点了两次，什么都没发生」 | `ios27-03-tap-createaccount-after.png`；`ios27-04-409-hidden-by-keyboard.png`；`qa-rapid5-latency-after.png`（变体包成功回到同一表单）；`qa-control-after-success.png` |
| 5 | 点底部 Sign in | **有**：切到登录页 `Welcome back` | 对 | `05-tap-signin-before.png` / `05-tap-signin-after.png`（26.0）；`ios27-05-*.png`（27.0） |
| 6 | 登录页输入并点 Sign in | **有**：Email 回显、密码 12 个圆点、点击后出现「Incorrect email or password.」错误卡片 | 对（Mock 里没有该账号，401 路径正确） | `06-login-submit-before.png` / `06-login-filled.png` / `06-login-submit-after.png`（26.0）；`ios27-06-*.png`（27.0） |

> 复现率与尝试次数：#1/#2/#5/#6 在 27.0 上各重跑 3 次，结果一致（3/3）；#3/#4 在正式包上完整走了 2 轮（每轮 3 次点击），「提交前后整屏像素不变」2/2；变体包另验 1 次（成功回到同一表单），loading 态 1 次。
>
> **补充发现（输入相关，待开发复查）**：在**同一批操作里连续**输入两个密码框时，5 次填表有 2 次出现 `Values do not match.`（两个框都显示 12 个圆点、字面内容一致）。改为**分步**输入（密码 → 读一次界面 → 再填确认）后 3/3 正常。我无法用现有工具读回安全输入框的真实字符，所以不敢断言是 App 的 bug 还是输入时序问题，**按「待复查」记录**，不作为结论。

---

## 3. 键盘遮挡（单独判定）

**测量方法**：同一台设备「无键盘」与「有键盘」两张全屏截图像素逐行比对，取差异行作为键盘上沿；再用 AX 树交叉核对（`inputView` 的 y/height）。

| 设备 | 键盘上沿 | 键盘高度 | 占屏比（屏高 874pt） | 被遮住的元素 |
|---|---|---|---|---|
| iOS 26.0 `F39EFED4` | 529pt | 345pt | 39.4% | Create account（538–586pt，**全遮**）、「Already have an account?」（602–616）、Sign in 链接（621–669） |
| iOS 27.0 `3E268C98` | 551pt | 323pt | 36.9% | Create account（540–588pt，只剩顶部 11pt）、Sign in 区（623–671，**全遮**） |

> **数值口径脚注（T133 补，评审 R-20261209-0657 第 2 项）**
> 上表两行数字**未标注来源**，而本节「测量方法」同时写了两种口径（像素逐行比对、AX `inputView`），
> 两者读数本就不同，读者无法判断表里的值出自哪一种。
>
> 复审时用像素口径独立复算（`01-tap-displayname-{before,after}.png` 与 `ios27-01-*` 逐行差异，
> 取强差异行上沿，1206×2622px → 874pt 换算）：
>
> | 设备 | 表内值（口径未标） | 像素实测 | 差异 |
> |---|---|---|---|
> | iOS 26.0 | 上沿 529pt / 高 345pt | 529.3pt / 344.7pt | 一致 |
> | iOS 27.0 | 上沿 551pt / 高 323pt | **546.0pt / 328.0pt** | **约 5pt** |
>
> 26.0 两个口径吻合，27.0 差约 5pt。**原值保留不改**：无法确认 551/323 是 AX 读数（那就不是错）
> 还是笔误（那就是错），当时的 AX 树未留存，改数字等于用一个未证的说法覆盖另一个。
> 引用 27.0 键盘数值时请以「约 546–551pt 上沿 / 323–328pt 高」的区间理解，不要当成精确值。
> 连带影响：同格「Create account 只剩顶部 11pt」按像素口径应约为 7pt。

- **输入框没被遮**：Display name 214–236、Email 290–312、Password 384–406、Confirm 477–499，全在键盘上方。滚动容器也没有为聚焦字段做额外位移（截图对比内容位置不变）。
- **被遮的是操作区**：键盘弹起时主按钮几乎不可点，用户必须先收起键盘（点空白处）才能继续。这是真机上最常见的「按不到提交」场景，离屏快照完全暴露不了。
- 证据：`01-tap-displayname-before.png` / `01-tap-displayname-after.png`（26.0 对照）、`ios27-01-*.png`（27.0 对照）。

---

## 4. 三组「故意做错」

### A. 网络 500

- **我做了什么**：用变体包（仓库副本注入 `SIMCTL_CHILD_ONWAY_QA_FAIL_REGISTER=500`，`register` 抛 `AppError.unexpected`），填满四字段后点 Create account。日志确认请求发出：`[QA-T50] register #1 error.tester@example.com`。
- **我期待什么**：出现一条错误提示，最好带重试入口，页面不跳走、表单内容保留。
- **实际看到什么**：页面底部出现 `⚠ Something went wrong. Please try again later.` 卡片（`a-network500-instant.png`）。**没有独立的重试按钮**，只能再点一次 Create account。约 1 秒后**键盘自动回弹到确认密码框**，提示卡片被顶到键盘下方，屏幕上看不见（`a-network500-after.png`）。
- **可恢复吗**：**可恢复**（表单内容保留，再点一次即可重试），但**用户看不见提示**，实际体验等于「点了没反应」。

### B. 空数据直接点提交

- **我做了什么**：注册页四个字段全空，直接点 Create account（iOS 26.0 `F39EFED4`）。
- **我期待什么**：前端拦住，不发请求，四个字段各自给出「必填」提示。
- **实际看到什么**：四条行内错误同时出现——`Display name is required.` / `Email is required.` / `Password is required.` / `Confirm password is required.`，四个输入框描边变红；页面不跳转、无整页错误卡片（说明请求没有发出）（`b-empty-submit-after.png`）。
- **可恢复吗**：**可恢复**，填上内容后错误立即消失（重测 2 次一致）。

### C. 快速连点 Create account 5 次

分三轮做，因为「连点」在零延迟 Mock 上根本看不出来：

| 轮次 | 做法 | 实际看到什么 | 结论 |
|---|---|---|---|
| C-1 正式包（零延迟） | 表单填满，同一位置连点 5 次（间隔约 0.1–0.2s，键盘处于弹出状态） | 5 次点击后**没有任何可见变化**：没有 409、没有 error 卡片、表单原样（`c-rapid5-after.png`） | **不能判断**：可能被拦住、可能点击没落到按钮上、也可能 409 已经发生但被键盘盖住（`ios27-04-409-hidden-by-keyboard.png` 证明这条路存在）。零延迟 Mock 下按钮的 submitting 窗口小于一帧，这一轮**不作为结论** |
| C-2 变体包（注入延迟） | 填满后连点 5 次 | 第 1 次点击后按钮变成 **spinner + 半透明禁用**（`qa-rapid5-v2-spinner-simctl.png`，密码仍是 12 个圆点）；日志只有一行 `register #1`；完成后页面回到同一表单 | **提交期间禁用生效**：5 次点击 = **1 次请求**，无重复提交。⚠️ 第一版用的是 DeviceKit 快照（`qa-rapid5-latency-loading.png`），它**不渲染 secure 文本与系统键盘**，所以密码看起来是空的——这是取数方式的问题，不是 App 行为，勘误见本节下方「C-2 取数勘误」 |
| C-3 对照实验（关键） | 先提交一次成功，等 3 秒让按钮恢复，再连点 5 次 | 日志出现 `register #2`（`register #1` 之后第 2 次请求真的发出去了），第二个请求同样要等 2 秒；其余 3 次点击被提交中的禁用吃掉 | **成功后按钮立刻恢复可用，页面没有跳页保护**：用户完全可能再提交一次，收到 409 |

- **C 的最终答案**：提交**过程中**不会重复提交（禁用有效，5 次 = 1 次请求，有日志）；但**提交成功后**按钮马上恢复可点、页面又停在原地，第二次点击会真的再发一次请求（409）。**这不是「防重复提交」问题，是「成功后不给出口」问题**，属于 §0 的阻断项 1。

> **取证局限（T133 补，评审 R-20261209-0657 第 4 项）：C 组未记录点击坐标。**
> C-1/C-2/C-3 三轮都只写了「同一位置连点 5 次」，没有留下每次点击的 (x, y)。
> 后果：**无法排除「点击没有落在按钮上」这个替代解释** —— 尤其 C-1（零延迟）那一轮，
> 报告自己已判定「不作为结论」，理由之一正是这个。
> C-2/C-3 有请求计数日志作硬证据（`register #1` / `register #2`），所以「点击确实生效」在这两轮成立；
> 但 C-1 只有截图，缺坐标就补不上这条链。
> 原始坐标无法回溯（当时的 driver 调用记录未留存），故此处如实标注为**未记录**，不做事后补写。
> 后续再做交互取证时，点击坐标应与截图同名归档。

### C-2 取数勘误（评审提出，已用同一次提交复验）

评审指出的矛盾是真的：`qa-rapid5-latency-loading.png` / `-instant.png` 里密码框空白，而 `RegisterContent.submit()` 在密码为空时直接 return，不可能出现 spinner。**结论：不是时机错、不是拼接，是两种截图方式的渲染差异 + 我的文件时间戳失真。** 三件事分开说清：

1. **根因（取数方式）**：这两张是 `mobile_save_screenshot`（DeviceKit runner）的快照，它**不合成 secure 输入框的文字，也不合成系统键盘**；同一时刻用 `xcrun simctl io screenshot` 拍的全屏图是正常的。评审算出的「密码区深色像素 0」正是这个原因。
2. **时间戳失真（我的错）**：`qa-rapid5-latency-loading.png` 的 mtime 是 15:27:31，那是我 `cp` 到仓库的时间，**不是拍摄时间**；原图在 `/tmp` 里拍于点击后约 0.4s（约 15:27:15），被我覆盖后无法再自证。评审看到的「16 秒差」由此而来——这一点是我的记录方式有问题。
3. **`-before` / `-after` 字节完全相同**：不是复用帧。两张都是 `simctl` 全屏图，拍摄时间 15:27:07 与 15:27:34，中间确实连点了 5 次；像素完全相同恰好是 §0 阻断项 1 的直接证据——**成功后页面没有任何变化**。

**同一次提交内的复验（可复核）**：变体包注入 20000ms 延迟，点一次 Create account，然后在**同一次请求的 submitting 窗口内**分别用两种方式抓帧：

| 帧 | 拍摄时刻 | 请求日志 | 密码框深色像素（两框） | spinner |
|---|---|---|---|---|
| `qa-rapid5-v2-samerun-devicekit.png` | 17:33:56 | `register #1 samerun.test@example.com` @ **17:33:55.461** | password 0 / confirm 0 | 有 |
| `qa-rapid5-v2-samerun-simctl.png` | 17:34:06 | 同上（同一次请求，延迟 20s） | password **4284** / confirm **4284** | 有 |

同一个提交窗口内：`simctl` 帧有 4284 个深色像素（12 个圆点，和评审算的数字一致），DeviceKit 帧是 0。**App 状态是「密码已填 + 提交中」，旧图里的「空密码」纯粹是快照不渲染 secure 文本造成的。**

另附一帧 8000ms 延迟下的 `simctl` 全屏图 `qa-rapid5-v2-spinner-simctl.png`：日志 `register #1` 在 17:33:04.238，该图拍摄于 17:33:10（窗口内），画面是 spinner + 两个密码框各 12 个圆点。

---

## 5. 只在特定环境才出现的问题

### 5-1 iOS 26.0：密码框被系统「Automatic Strong Password」覆盖层占用（阻断）

- **现象**：点进 Password / Confirm password 后，两个框都渲染成**黄底高亮的英文内部文案** `Automatic Strong Password cover view text`，下方同时出现 `Must be at least 8 characters.`；键盘不弹；输入不落字。
- **尝试过的输入方式（全部失败，3/3）**：① 一次输入 8 字符 `abcdefgh`；② 一次输入 24 字符；③ 分 8 次逐字符输入 `a`…`h`。三次结果一致：字段里只有 1 个字符的状态，校验一直报「至少 8 个字符」。
- **旁证**：同一台 26.0 设备上，**登录页的单密码框是正常的**（`06-login-submit-before.png` / `06-login-filled.png` 显示 12 个圆点），只有注册页（两个安全输入框 + 新账号语义）被接管。
- **设备/系统**：iPhone 17 Pro / iOS 26.0 (23A343) / `F39EFED4-4CAB-4CD8-B8EE-BBEC74A23DA8`
- **截图**：`02-fill-four-fields-after.png`
- **iOS 27.0 交叉验证**：同一条路径在 iOS 27.0 上 3/3 正常（`ios27-02-fill-four-fields-after.png`），所以这是**系统版本相关**，不是随机。
- **可能诱因（供开发参考，不是我改的）**：`AppTextField` 的 `.secure` 分支直接 `SecureField(placeholder, text:)`，没有声明 `textContentType`（`Sources/OnwayUIKit/Primitives/AppTextField.swift`）。iOS 26 在「新账号 + 两个安全输入框」时按启发式挂上强密码覆盖层，覆盖层的内部占位文案被直接画了出来。
- **可恢复吗**：**不可恢复**（用户无法在这个页面上输入符合规则的密码，注册流程走不完）。

### 5-2 iOS 27.0：首次安装后冷启动有 >4 秒白屏

- **现象**：全新安装后第一次 `simctl launch`，第 3 秒截图只有状态栏和纯白背景（`/tmp` 临时截图，未入档）；第 7 秒才出现注册页。之后每次冷启动都很快。
- **设备/系统**：iPhone 17 Pro / iOS 27.0 / `87B08E65`（1 次）与 `3E268C98`（同样 1 次，首次安装）
- **复现率**：首次安装后冷启动 2/2；再次启动 0/6。
- **可恢复吗**：**可恢复**（等待即可），但需要确认是否有长亮白屏兜底，避免用户以为卡死。

### 5-3 提交后键盘自动回弹（两台系统都有，27.0 最明显）

- **现象**：点 Create account 后键盘先收起（能看到 loading / 结果一秒），随后键盘**自动重新弹出并聚焦 Confirm password**，把页面底部的错误卡片或「账号已创建」提示顶到键盘下面。
- **证据**：`a-network500-instant.png`（键盘收起，提示可见）→ `a-network500-after.png`（键盘弹出，提示消失）；`ios27-04-409-hidden-by-keyboard.png`（提交后键盘回弹，409 卡片被顶到屏幕外）；`qa-control-after-success.png`（第二次请求的 409 已发生，屏上只有键盘）。
- **复现率**：5/5（每次提交后都会出现）。
- **可恢复吗**：**可恢复**（下划或收键盘能看到提示），但用户不会知道要往下看。

---

## 6. 玻璃质感确认（iOS 27.0，作为「真玻璃」基准）

Lead 新增要求：确认卡片确实是玻璃材质（边缘高光 + 背景折射），这张 27.0 截图要留作未来 iOS 17 `material` 回退分支的对比基准。

**我做的检查**（像素级，不是凭感觉）：

1. **边缘高光：在**。沿卡片上沿（x=600）扫描 y=430–560，最亮行落在 `y=504`，颜色 `(255,255,255)`，即一条 1px 的纯白高光边；放大图 `glass-edge-zoom.png` 里左上圆角的高光清晰可见。
2. **背景透出（材质半透明）：在，但很淡**。卡片内空白区（x=80）从 `y=520` 的 `(236,248,247)` 渐变到 `y=1560` 的 `(244,249,249)`，与页面背景同向渐变；同高度卡片外背景为 `(233,242,240)`～`(240,247,246)`，两者差异约 5–10/255——是「磨砂玻璃」的淡着色，不是不透明色块。
3. **强折射/背景模糊：观察不到**。页背景是纯色渐变，没有可折射的内容，因此**只能证明「有玻璃材质 + 边缘高光」**，无法证明 Liquid Glass 的折射效果。

**给回退分支的对比口径**：`ios27-03-tap-createaccount-before.png` 为基准图；比对时看三处——卡片上沿 1px 白高光（应消失或变灰）、卡片内渐变（应变成单一不透明填充）、圆角外侧是否有轻微暗边。

---

## 7. 我验不了的交互（以及为什么）

| 项 | 为什么验不了 |
|---|---|
| 触觉反馈（按钮震动） | 模拟器不产生触觉，`simctl` 也没有任何触觉回读接口；只能真机验。 |
| 真实网络下的超时/断网/弱网 | 本期 App 的 `AuthRepository` 是**内存 Mock**，全程没有网络请求（日志里 `register` 调用即返回）；「断网」对它没有影响。500/延迟只能在仓库副本里注入，已按 §4-A 记录，但**不能代表真实网络行为**。 |
| iOS 17 的 `material` 回退分支 | 本机没有 iOS 17 runtime（只有 26.0 / 27.0 / 27.1），装不起来，无法验证回退外观。 |
| iOS 26.0 上的 #3 / #4 / C | 被 §5-1 的密码框覆盖层阻断，注册表单填不满，提交路径走不到。 |

---

## 8. 最该先修的三个问题（按严重程度）

1. **注册成功后没有出口**（`OnwayApp.swift` 里 `onAuthenticated: {}` 是空的，页面不知道该跳哪）。用户看到的是：点完没反应 → 再点 → 「邮箱已注册」。修法上要么给成功页/跳走，要么至少把按钮置灰并显示「账号已创建」。**这是本次最重要的发现**，`register #2` 的日志和 409 卡片是硬证据。
2. **提交后键盘回弹把提示顶出屏幕**。任何结果（成功 / 400 / 409 / 500）都会被盖住，等于没有反馈。建议提交时主动 `resignFirstResponder` 并不再自动回焦，或把结果区域滚动到可见位置。
3. **iOS 26.0 密码框不可用**。现象确凿（两个安全输入框被系统强密码覆盖层接管，表单填不满、注册走不通），但**根因未定、修法未验**。
   - 与 §5-1 保持一致的表述：`AppTextField` 的 `.secure` 分支未声明 `textContentType`，只是**可能诱因**，不是已确认的根因。
   - ⚠️ **方向可能是反的**：`.newPassword` 恰恰是给系统「这是新密码字段，请接管」的信号。给 `SecureField` 加 `.textContentType(.newPassword)` 有可能**加重**覆盖层接管，而不是解除它。
   - 所以这里**不给结论性修法，请勿照做**。要修必须先在 iOS 26.0 真机/模拟器上做对照实验（加 vs 不加 vs 改 `.oneTimeCode` 等其它取值），确认覆盖层消失且密码可正常输入后，再落进代码并补回归。
   - 唯一可以现在就确定的结论是：**这是一个阻断级缺陷**（26.0 上注册流程走不完），需要开卡处理，而不是等「顺手修」。

---

## 附：证据索引

- 截图（40 张，`ls docs/screenshots/interaction/*.png | wc -l` 实测）：`docs/screenshots/interaction/`
  - 26.0：`01-*`、`02-*`、`05-*`、`06-*`、`b-*`
  - 27.0（自建设备 `3E268C98`）：`ios27-*`、`a-*`、`c-*`、`qa-*`、`glass-edge-zoom.png`
  - C-2 复验（同一次提交内两帧对照）：`qa-rapid5-v2-samerun-devicekit.png`、`qa-rapid5-v2-samerun-simctl.png`、`qa-rapid5-v2-spinner-simctl.png`、`qa-rapid5-v2-before.png`
- 请求计数日志（变体包，`simctl spawn <UDID> log show --predicate 'process == "OnwayApp"' | grep QA-T50`）：
  ```
  15:27:15  [QA-T50] register #1 rapid.qa@example.com          ← 5 连点只产生 1 次
  15:28:24  [QA-T50] register #1 error.tester@example.com      ← 500 场景，请求确实发出
  15:30:15  [QA-T50] register #1 control.test@example.com      ← 成功
  15:30:19  [QA-T50] register #2 control.test@example.com      ← 成功后按钮恢复，第二次请求真的发出
  ```
- 复现步骤（27.0）：装 `com.onway.app` → 启动 → 点 Display name 输入 `Siti Aminah` → 填 email/password/confirm → 点 Create account → 观察 2 秒内页面无变化 → 再点一次 → 出现 `This email is already registered.`
