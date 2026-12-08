// swift-tools-version: 5.9
import PackageDescription

// Onway 移动端多模块工程
//
// 为什么用 SPM 而不是 .xcodeproj：
// 1. 能在命令行独立构建与测试，验收命令可机器判定（不需要人开 Xcode）
// 2. 依赖方向由 Package.swift 的 target 依赖强制，无法偷偷反向引用
// 3. 本机无 xcodegen，手写 pbxproj 易错且难维护
//
// 依赖方向（单向，写错编译不过）：
//   OnwayUI → OnwayData → OnwayCore
//   OnwayUI → OnwayDomain
//   OnwayData → OnwayDomain
//   OnwayDomain / OnwayCore 不依赖任何东西

let package = Package(
    name: "Onway",
    // 本地化资源的源语言。有 `.lproj` 资源时 SPM 要求显式声明，
    // 否则报 "manifest property 'defaultLocalization' not set"。
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "OnwayCore", targets: ["OnwayCore"]),
        .library(name: "OnwayDomain", targets: ["OnwayDomain"]),
        .library(name: "OnwayData", targets: ["OnwayData"]),
        .library(name: "OnwayUIKit", targets: ["OnwayUIKit"]),
        .library(name: "OnwayUI", targets: ["OnwayUI"]),
    ],
    targets: [
        // Core：基础设施。网络客户端、Keychain、HTTP 错误映射、配置。
        // 只依赖 Domain 的 AppError 语义类型——因为它要做「HTTP 码 → AppError」的翻译。
        // **不依赖 Data / UI**，也不依赖任何业务实体。
        .target(name: "OnwayCore", dependencies: ["OnwayDomain"]),

        // Domain：业务模型。实体、状态机、匹配四态、仓库协议、AppError 语义类型。
        // **不依赖 Core**，也不 import SwiftUI / URLSession —— 必须能纯单测。
        .target(name: "OnwayDomain"),

        // Data：Repository 实现。DTO、映射、Mock 与 Live 数据源。
        .target(name: "OnwayData", dependencies: ["OnwayCore", "OnwayDomain"]),

        // UIKit：组件库。设计 token + 基础原语 + 业务组件。
        // **页面必须在其中选组件，不得自己画样式**（门禁 G-13/G-14 强制）。
        // 依赖 Domain 是因为业务组件需要 OrderStatus 等类型；Domain 不反向依赖它。
        .target(name: "OnwayUIKit", dependencies: ["OnwayDomain", "OnwayLocalization"]),

        // Localization：全项目唯一的 catalog 与查表入口。
        // **无依赖**——它必须能被 OnwayUIKit 与 OnwayUI 同时依赖，
        // 而 OnwayUIKit 不能依赖 OnwayUI（方向反了）。
        .target(
            name: "OnwayLocalization",
            resources: [.process("Resources")]
        ),

        // UI：表现层。页面 + MVVM ViewModel，只做编排与绑定。
        // 文案取自 OnwayLocalization（全项目唯一 catalog），本 target 不再声明 Resources。
        .target(
            name: "OnwayUI",
            dependencies: ["OnwayDomain", "OnwayData", "OnwayUIKit", "OnwayLocalization"]
        ),

        // SnapshotSupport：快照测试基础设施。
        //
        // 为什么必须是 library target 而不是留在测试目录里：
        // SPM 的 testTarget **不能被别的 target 依赖**。harness 原来住在
        // Tests/OnwayUIKitTests/，于是只有那个测试 target 能用它，
        // OnwayUITests 拿不到 —— 页面写出来就没法拍快照，
        // 而「UI 必须有 Snapshot Test」是用户硬规则。
        //
        // 依赖 OnwayUIKit 是因为空白检测要用 AppBackdrop 渲染「只有背景」的对照图。
        .target(name: "OnwaySnapshotSupport", dependencies: ["OnwayUIKit"]),

        // 测试分层与源分层一致
        .testTarget(name: "OnwayCoreTests", dependencies: ["OnwayCore"]),
        .testTarget(name: "OnwayDomainTests", dependencies: ["OnwayDomain"]),
        .testTarget(name: "OnwayDataTests", dependencies: ["OnwayData", "OnwayDomain", "OnwayCore"]),
        .testTarget(
            name: "OnwayUIKitTests",
            dependencies: ["OnwayUIKit", "OnwayDomain", "OnwaySnapshotSupport"],
            // 快照基线是测试数据，必须声明为 resource。
            // 不声明时 swift test 每次刷 73 行 "found N file(s) which are unhandled"，
            // 真警告会被淹掉。
            resources: [.copy("__Snapshots__")]
        ),

        // 集成测试：跨层协作（ViewModel + Repository + Domain），
        // 用户硬规则要求「涉及交互的功能必须有 Integration Test」（W28）
        .testTarget(
            name: "OnwayIntegrationTests",
            dependencies: ["OnwayDomain", "OnwayData", "OnwayUIKit", "OnwayCore"],
            exclude: ["README.md"]
        ),

        // 预览渲染器：把 SwiftUI 组件渲染成 PNG，供设计评审用。
        // 只在 macOS 跑，不参与 iOS 构建。
        .executableTarget(
            name: "PreviewRenderer",
            dependencies: ["OnwayUIKit"],
            path: "Sources/PreviewRenderer"
        ),
        // OnwayUITests 依赖 OnwaySnapshotSupport：页面快照测试要用同一个 harness。
        .testTarget(
            name: "OnwayUITests",
            dependencies: ["OnwayUI", "OnwayDomain", "OnwayData", "OnwayUIKit", "OnwaySnapshotSupport"]
        ),
    ]
)
