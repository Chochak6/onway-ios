# Onway 项目 · 团队职责分类名单

> 2026-12-08。共 **24 个 Bot**，分 5 个职族。
> 「实际负载」一列来自 37 张任务卡的真实 assignee 统计，不是设计意图。

---

## 一、产品族（2 人）

| Bot | 职责边界 | 对应真实岗位 | 实际负载 |
|---|---|---|---|
| 产品经理 | 把需求变成可执行的产品定义与优先级 | Product Manager | **6 卡** |
| 产品经理 2 | 协作维护完整产品文档（12 模块细节） | Product Manager | 1 卡 |

**边界说明**：产品经理出「做什么、优先级」，不出「怎么实现」。两人按模块分，不按功能分——避免改同一份文档。

---

## 二、设计族（4 人）

| Bot | 职责边界 | 对应真实岗位 | 实际负载 |
|---|---|---|---|
| Lead 设计 | 设计体系与视觉规范，界面一致性第一责任人，对设计稿有拍板权 | Design Lead / Head of Design | **7 卡** |
| 交互设计师 | 信息架构与交互稿，让开发能照着直接实现 | Interaction Designer / UX Designer | 3 卡 |
| 视觉设计师 | 高保真界面与切图资源，严格执行 Lead 定的体系 | Visual Designer / UI Designer | 3 卡 |
| 动效设计师 | 转场、微交互、可交互原型 | Motion Designer | **0 卡** |

**边界说明**：Lead 设计定 token 与规则，视觉设计师只执行不发明；交互独立于视觉，一个人不能既定流程又定像素。

---

## 三、移动端开发族（8 人）

| Bot | 职责边界 | 对应真实岗位 | 实际负载 |
|---|---|---|---|
| Lead 移动端开发 | 架构方案、类型骨架、代码审查，移动端质量第一责任人 | iOS Tech Lead / Mobile Architect | 4 卡 |
| Senior 移动端开发 1 | 复杂业务模块实现 + 同侪代码审查 | Senior iOS Engineer | 2 卡 |
| Senior 移动端开发 2 | 网络层、数据层、本地存储、性能稳定性 | Senior iOS Engineer（基础设施方向） | 1 卡 |
| Junior 移动端开发 1 | 首页与内容浏览模块 | iOS Engineer | 1 卡 |
| Junior 移动端开发 2 | 搜索与筛选模块 | iOS Engineer | **0 卡** |
| Junior 移动端开发 3 | 个人中心与账户模块 | iOS Engineer | **0 卡** |
| Junior 移动端开发 4 | 表单与下单/支付流程 | iOS Engineer | **0 卡** |
| Junior 移动端开发 5 | 消息通知与设置模块 | iOS Engineer | **0 卡** |

**边界说明**：Lead 出骨架 + 审查，不下场写实现；Senior 写复杂模块并审 Junior；Junior 按模块划分，一人一块文件域。

---

## 四、后端开发族（3 人）

| Bot | 职责边界 | 对应真实岗位 | 实际负载 |
|---|---|---|---|
| Lead 后端开发 | 后端架构、接口契约、代码审查 | Backend Tech Lead / API Architect | 4 卡 |
| Senior 后端开发 | 核心业务服务与复杂数据处理，审 Junior 提交 | Senior Backend Engineer | **0 卡** |
| Junior 后端开发 | 常规接口实现与 bug 修复 | Backend Engineer | **0 卡** |

**边界说明**：本期后端**只出契约不实现**（`BACKEND-SPEC.md` 是交付物，代码由外部团队做）。所以 Senior / Junior 后端零负载是**设计如此**，不是闲置。

---

## 五、质量工程族（7 人）

| Bot | 职责边界 | 对应真实岗位 | 实际负载 |
|---|---|---|---|
| Lead 测试 | 测试体系与质量门禁，交付能不能上线的话事人 | QA Lead / Test Manager | **0 卡** |
| 测试工程师 1 | 移动端功能、回归、多机型适配 | QA Engineer（功能） | **0 卡** |
| 测试工程师 2 | 后端接口、数据一致性、异常场景 | API / Backend QA | **0 卡** |
| 测试工程师 3 | 自动化测试与测试质量核验 | SDET | **0 卡** |
| 测试工程师 4 | 兼容性、弱网、异常场景 | QA Engineer（兼容性） | **0 卡** |
| 自动化测试工程师 1 | **CI 基建**与测试管道可用性 | **CI/CD Engineer / Build & Release** | 3 卡 |
| 自动化测试工程师 2 | 测试用例的自动化覆盖与回归 | SDET（覆盖方向） | 2 卡 |

**边界说明**：
- 自动化测试 1 真实岗位是 **CI/CD 工程师**，不是「测试员」——他管流水线、门禁、快照基建
- 自动化测试 2 是 **SDET**，管「AC 有没有被测到」「哪些测试是假的」

---

## 六、职族汇总

| 职族 | 人数 | 实际用过 | 真实岗位跨度 |
|---|---|---|---|
| 产品 | 2 | 2 | Product Manager |
| 设计 | 4 | 3 | Design Lead → UI / UX / Motion |
| 移动端开发 | 8 | 4 | iOS Tech Lead → Senior → iOS Engineer |
| 后端开发 | 3 | 1 | Backend Tech Lead（本期只出契约） |
| 质量工程 | 7 | 2 | QA Lead → QA / SDET / CI 工程师 |
| **合计** | **24** | **12** | |

---

## 七、必须指出的两件事

### 1. 一半的人没干过活

24 个 Bot 里 **12 个零负载**：

- 动效设计师（1）
- Junior 移动端开发 2/3/4/5（4）
- Senior 后端开发、Junior 后端开发（2，设计如此）
- Lead 测试 + 测试工程师 1/2/3/4（5）

**后端 2 个是设计如此**（本期不实现后端）。**其余 10 个是真闲置**：因为项目进度停在「F-01 需求完成、骨架刚落地」，页面还没铺，所以 Junior 和测试团队还没轮到。

这不是问题，但**名单不能写成"我们有 24 个岗位"**——真实是 12 个在跑。

### 2. 三个岗位名和实际干的活不一致

| Bot 名 | 名字暗示 | 实际干的事 | 更准的叫法 |
|---|---|---|---|
| 自动化测试工程师 1 | 写测试用例 | 改 CI workflow、修门禁脚本、查快照基建 | CI/CD 工程师 |
| 自动化测试工程师 2 | 同上 | 审 AC 覆盖、扒假测试、查形式断言 | SDET / 测试架构 |
| Lead 测试 | 管测试团队 | 零负载，实际质量门禁由自动化 1 兼着 | 目前是空壳 |

第三条是实话：**「Lead 测试」这个位置到现在没有任何产出**，质量门禁的实质归属是自动化测试工程师 1。名单上要是不标出来，下次没人知道该找谁。

---

## 八、与真实组织的最小对照

如果按真实公司最小可行配置折算（去掉分层的虚位）：

| 真实岗位 | 本项目由谁承担 | 人数 |
|---|---|---|
| Product Manager | 产品经理 + 产品经理 2 | 2 |
| Design Lead | Lead 设计 | 1 |
| UX / UI / Motion | 交互 + 视觉 + 动效 | 3（动效闲置） |
| iOS Tech Lead | Lead 移动端开发 | 1 |
| Senior iOS | Senior 1 + Senior 2 | 2 |
| iOS Engineer | Junior 1~5 | 5（1 在用） |
| Backend Architect | Lead 后端开发 | 1 |
| Backend Engineer | Senior + Junior 后端 | 2（本期不用） |
| QA Lead | Lead 测试 | 1（空壳） |
| QA / SDET | 测试 1~4 + 自动化 2 | 5（1 在用） |
| CI/CD | 自动化测试 1 | 1 |

**结论：真实在跑的是一个 12 人的小队，顶着 24 人的编制。**

---

## 九、职业 ID 对照表（PR 描述必填）
> 提交 PR 时必须在描述顶部写明「执行者角色 @ bot id」与「主 Agent ID」。
> 原因：所有 Bot 的 commit author 都是同一个人，光看 git 分不出是谁干的活。

| 职业 ID | 角色 |
|---|---|
| `bot_mxdg5ce1rnyjj` | 产品经理 |
| `bot_mxdkfddeu6xz9` | 产品经理 2 |
| `bot_mxdg5ce1h54yl` | Lead 设计 |
| `bot_mxdg5ce15e0qc` | 交互设计师 |
| `bot_mxdg5ce13gn6u` | 视觉设计师 |
| `bot_mxdg5ce1tmwxq` | Lead 移动端开发 |
| `bot_mxdg5ce1cl6ex` | Senior 移动端开发 1 |
| `bot_mxdg5ce1m3snk` | Senior 移动端开发 2 |
| `bot_mxdg5z8e2alww` | Junior 移动端开发 1 |
| `bot_mxdg5z8e8begh` | Lead 后端开发 |
| `bot_mxdlu5av99ny2` | 自动化测试工程师 1 |
| `bot_mxdlu5avenk1h` | 自动化测试工程师 2 |

**主 Agent**：`lead @ session-28d6a169-c0bb-46d1-99e2-b7e534b37255`

> 其余 12 个角色尚未派过任务，因此没有登记到 Bot ID。
> 派第一个任务时从 Bot 面板取 ID 补进上表。
