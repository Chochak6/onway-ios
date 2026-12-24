# Onway 文档索引

**Onway** 是一个「顺路带」共享配送 App：寄件方发布请求，承运方发布自己的路线与运力，系统把顺路的人和货匹配起来。界面为 SwiftUI（iOS），后端为独立服务。本文件是全项目**唯一文档入口**。

**CI 文档完整性检查只要求 4 份必存在**：`SOP.md`、`product/PRODUCT.md`、`api/BACKEND-SPEC.md`、`design/COMPONENTS.md`。其余为配套（README 索引、mobile 概览、`backend/` 后端规格、roles.json 机读配置）。

## 保留的文档

| 文档 | 讲什么 |
|---|---|
| [SOP.md](SOP.md) | 开发流程：规格 → 实现 → 自测 → 门禁 → PR 评审 → 合并 |
| [product/PRODUCT.md](product/PRODUCT.md) | 产品定义：用户、12 个模块、边界、订单状态机（唯一权威） |
| [api/BACKEND-SPEC.md](api/BACKEND-SPEC.md) | **v1 历史归档，不再维护**（2026-12-08 版；当前后端规格见 `backend/`） |
| [design/COMPONENTS.md](design/COMPONENTS.md) | 移动端设计系统：颜色 / 字阶 / 间距 / 圆角 token 与组件清单 |
| [mobile/README.md](mobile/README.md) | 客户端一页概览：分层、领域模型、页面流程、验收 |
| [backend/README.md](backend/README.md) | **后端接口契约的唯一权威**：索引 + 阅读顺序（同目录 `_TEMPLATE.md` 与 `00`–`12` 共 15 份规格） |

机读配置（不是文档）：`agentTeamConfig/roles.json` —— CI 的审批可见性检查直接读它，勿删。

## 怎么改

- 文档只保留这一套。新增内容优先并入上表对应文件，**不再新建文件**。
- 代码是事实的唯一来源；文档写的是契约与口径，冲突时先改代码或先改文档，不要两套并存。
- 删掉的口：模块明细（原 `product/MODULES/`）、设计评审与历史（原 `design/` 其余）、自动化与团队治理（原 `AUTOMATION-*`、`CI-OWNERSHIP.md`、`TEAM-ROLES.md` 等）。需要时查 git 历史。
- 现存 `evidence/T863/` 是一次性验收证据（用户已决定保留，不新增同类；新证据放 `~/.dsh/evidence/<卡号>/`）。
