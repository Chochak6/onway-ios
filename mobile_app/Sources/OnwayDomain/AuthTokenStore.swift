// OnwayDomain —— 认证 token 的存储契约
//
// 为什么在 Domain 而不是 UI：
//   `OnwayData` 只依赖 `OnwayDomain`。协议若在 `OnwayUI`，
//   `HTTPClient` 与所有 `*RepositoryLive` 都取不到 token，
//   「接后端只换实现、UI 一行不改」当场失效。
//
// 实现有两类：
//   · `InMemoryAuthTokenStore`（in-memory，进程结束即失，给测试与骨架用）
//   · Keychain 实现（持久化，将来加）

import Foundation

public protocol AuthTokenStore: Sendable {
    func read() throws -> String?
    func write(_ token: String) throws
    func clear() throws
}
