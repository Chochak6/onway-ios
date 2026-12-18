# UI 改动截图证据

规则：**凡是 UI 有改动，PR 正文必须贴真机/模拟器截图或录屏。**
本目录存放这些截图，供 PR 正文以相对路径引用（GitHub 会直接渲染）。

截图环境统一为：**iPhone 17 Pro 模拟器 · iOS 26.0 · 402×874**（不是 macOS 宿主——宿主语义字号比 iOS 小一档，尺寸判断会偏乐观约 67pt）。

| 目录 | 任务卡 | 内容 |
|---|---|---|
| `T781-order/` | T781 | Review 顶部 Route Thread 顺序：`Parcel → Schedule → Review`（当前步最右）。依据 T780 设计裁定（源码对、旧 PNG 因 CSS `:nth-of-type` 把 `.rail` 算进兄弟计数而错位）。 |
| `T775-home/` | T775 | 首页地址卡：两块独立灰 tile + 中间点线 + 36pt 浮层互换钮。注意此图摄于 `addressTileFill` 修值前（#278），灰底对比度偏低。 |

## 相关规范

- 净空（内容底 vs Submit 顶）必须在真 iOS 模拟器上量，宿主读数不算。
- 设计稿有三份源（CSS/HTML、导出 PNG、设计文档），会互相矛盾；PNG 是渲染产物，可能带 bug。详见团队 wiki `W38 设计稿三源可能矛盾`。
