// swift-tools-version: 5.9
import PackageDescription

// GP08 移动端多模块工程
//
// 为什么用 SPM 而不是 .xcodeproj：
// 1. 能在命令行独立构建与测试，验收命令可机器判定（不需要人开 Xcode）
// 2. 依赖方向由 Package.swift 的 target 依赖强制，无法偷偷反向引用
// 3. 本机无 xcodegen，手写 pbxproj 易错且难维护
//
// 依赖方向（单向，写错编译不过）：
//   GP08UI → GP08Data → GP08Core
//   GP08UI → GP08Domain
//   GP08Data → GP08Domain
//   GP08Domain / GP08Core 不依赖任何东西

let package = Package(
    name: "GP08",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "GP08Core", targets: ["GP08Core"]),
        .library(name: "GP08Domain", targets: ["GP08Domain"]),
        .library(name: "GP08Data", targets: ["GP08Data"]),
        .library(name: "GP08UIKit", targets: ["GP08UIKit"]),
        .library(name: "GP08UI", targets: ["GP08UI"]),
    ],
    targets: [
        // Core：基础设施。网络客户端、Keychain、HTTP 错误映射、配置。
        // 只依赖 Domain 的 AppError 语义类型——因为它要做「HTTP 码 → AppError」的翻译。
        // **不依赖 Data / UI**，也不依赖任何业务实体。
        .target(name: "GP08Core", dependencies: ["GP08Domain"]),

        // Domain：业务模型。实体、状态机、匹配四态、仓库协议、AppError 语义类型。
        // **不依赖 Core**，也不 import SwiftUI / URLSession —— 必须能纯单测。
        .target(name: "GP08Domain"),

        // Data：Repository 实现。DTO、映射、Mock 与 Live 数据源。
        .target(name: "GP08Data", dependencies: ["GP08Core", "GP08Domain"]),

        // UIKit：组件库。设计 token + 基础原语 + 业务组件。
        // **页面必须在其中选组件，不得自己画样式**（门禁 G-13/G-14 强制）。
        // 依赖 Domain 是因为业务组件需要 OrderStatus 等类型；Domain 不反向依赖它。
        .target(name: "GP08UIKit", dependencies: ["GP08Domain"]),

        // UI：表现层。页面 + MVVM ViewModel，只做编排与绑定。
        .target(name: "GP08UI", dependencies: ["GP08Domain", "GP08Data", "GP08UIKit"]),

        // 测试分层与源分层一致
        .testTarget(name: "GP08CoreTests", dependencies: ["GP08Core"]),
        .testTarget(name: "GP08DomainTests", dependencies: ["GP08Domain"]),
        .testTarget(name: "GP08DataTests", dependencies: ["GP08Data", "GP08Domain", "GP08Core"]),
        .testTarget(name: "GP08UIKitTests", dependencies: ["GP08UIKit", "GP08Domain"]),

        // 预览渲染器：把 SwiftUI 组件渲染成 PNG，供设计评审用。
        // 只在 macOS 跑，不参与 iOS 构建。
        .executableTarget(
            name: "PreviewRenderer",
            dependencies: ["GP08UIKit"],
            path: "Sources/PreviewRenderer"
        ),
        .testTarget(name: "GP08UITests", dependencies: ["GP08UI", "GP08Domain", "GP08Data", "GP08UIKit"]),
    ]
)
