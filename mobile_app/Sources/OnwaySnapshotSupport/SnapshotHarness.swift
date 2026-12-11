import XCTest
import SwiftUI
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics
import AppKit
import OnwayUIKit

/// 快照（snapshot）测试基础设施。
///
/// 为什么自己实现而不是用 swift-snapshot-testing：
/// - `Package.swift` 不在本任务允许修改的文件范围内，加不了第三方依赖
/// - 本机 `swift test` 在无沙箱模式下可用 `ImageRenderer` 直接出位图，
///   足以做「基线比对」——这是 snapshot 测试的本质，不依赖具体库
///
/// 机制：
/// 1. 首次运行（或基线缺失）→ 写出基线 PNG 并**让测试失败**，提示需要 review
/// 2. 后续运行 → 逐像素比对，差异比例超过容差即失败
/// 3. `UPDATE_SNAPSHOTS=1` 环境变量 → 强制重写基线
///
/// 基线目录：`Tests/OnwayUIKitTests/__Snapshots__/`
///
/// 注意它**不再**与 harness 源文件同级。harness 已从 `Tests/OnwayUIKitTests/` 搬到
/// `Sources/OnwaySnapshotSupport/`，若沿用「本文件所在目录」的算法，基线目录会跟着
/// 跑到 Sources 下，77 张基线全部判为缺失。所以改成按包根定位，见 `baselineDirectory`。
public enum SnapshotHarness {

    /// 基线根目录。
    ///
    /// 为什么算法要改（这轮搬家唯一必要的「逻辑」改动）：
    /// 原实现是「`#filePath` 所在目录 + `__Snapshots__`」。harness 搬到
    /// `Sources/OnwaySnapshotSupport/` 之后，同一段代码会解析成
    /// `Sources/OnwaySnapshotSupport/__Snapshots__`——77 张基线一张也对不上，
    /// 每张都会走「基线缺失 → 写出新基线 → 测试失败」，git 里就是 77 删 + 77 增，
    /// 历史彻底断掉。
    ///
    /// 新算法：从本文件向上找到含 `Package.swift` 的**包根**，再拼固定的
    /// `Tests/OnwayUIKitTests/__Snapshots__`。这样**基线位置与源文件位置解耦**，
    /// harness 以后再搬也不会牵动基线。
    ///
    /// 可用环境变量 `ONWAY_SNAPSHOT_DIR` 覆盖整个路径（CI 或需要独立基线目录时）。
    public static let baselineDirectory: URL = {
        if let override = ProcessInfo.processInfo.environment["ONWAY_SNAPSHOT_DIR"],
           !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return packageRoot.appendingPathComponent(
            "Tests/OnwayUIKitTests/__Snapshots__",
            isDirectory: true
        )
    }()

    /// 包根目录：从本文件所在目录向上，找到第一个含 `Package.swift` 的目录。
    ///
    /// 为什么不用 `FileManager.currentDirectoryPath` 直接拼：`swift test` 通常在包根
    /// 运行，但 Xcode 或别的调用方式不保证。向上找 `Package.swift` 是唯一不依赖
    /// 调用方式的做法。找不到时退回当前工作目录。
    private static var packageRoot: URL {
        let fileManager = FileManager.default
        var directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

        while directory.path != "/" {
            if fileManager.fileExists(
                atPath: directory.appendingPathComponent("Package.swift").path
            ) {
                return directory
            }
            directory = directory.deletingLastPathComponent()
        }

        return URL(fileURLWithPath: fileManager.currentDirectoryPath, isDirectory: true)
    }

    /// 是否强制重写基线。
    public static var isUpdateMode: Bool {
        ProcessInfo.processInfo.environment["UPDATE_SNAPSHOTS"] == "1"
    }

    /// 允许的像素差异比例。
    ///
    /// 为什么不是 0：SwiftUI 在不同宿主上做文字抗锯齿会产生极少量差异。
    /// 但 0.5% 是**上限**，不是掩盖回归的借口——真正的视觉改动远超这个量级。
    public static let defaultTolerance: Double = 0.005

    public enum Failure: Error, CustomStringConvertible {
        case missingBaseline(String, URL)
        case sizeMismatch(name: String, expected: (Int, Int), actual: (Int, Int))
        case pixelDiff(name: String, ratio: Double, tolerance: Double, diffPath: URL?)

        public var description: String {
            switch self {
            case .missingBaseline(let name, let url):
                return """
                缺少快照基线：\(name)
                首次运行已写出基线，请肉眼 review 后提交：
                  \(url.path)
                """
            case .sizeMismatch(let name, let expected, let actual):
                return """
                快照尺寸变化：\(name)
                基线 \(expected.0)×\(expected.1) → 当前 \(actual.0)×\(actual.1)
                尺寸变化通常意味着布局回归（文字被裁、换行改变、内容丢失），必须 review。
                """
            case .pixelDiff(let name, let ratio, let tolerance, let diffPath):
                return """
                快照像素差异超限：\(name)
                差异 \(String(format: "%.4f", ratio)) > 容差 \(tolerance)
                \(diffPath.map { "差异图已写出：\($0.path)" } ?? "")
                """
            }
        }
    }

    /// 渲染一个视图为位图。
    ///
    /// - Parameters:
    ///   - view: 待渲染视图
    ///   - size: 画布尺寸（固定，避免内容自适应导致基线漂移）
    ///   - scheme: 强制配色（深/浅色基线靠它区分）
    ///   - dynamicTypeSize: 强制字号档（AX3 基线靠它驱动布局分支）
    @MainActor
    public static func render<V: View>(
        _ view: V,
        size: CGSize,
        scheme: ColorScheme = .light,
        dynamicTypeSize: DynamicTypeSize = .large
    ) -> CGImage? {
        let content = view
            .environment(\.colorScheme, scheme)
            .environment(\.dynamicTypeSize, dynamicTypeSize)
            .frame(width: size.width, height: size.height)

        let renderer = ImageRenderer(content: content)
        // 固定 1x：避免不同显示器缩放导致基线不一致
        renderer.scale = 1
        return renderer.cgImage
    }

    /// 比对/记录快照。
    @MainActor
    public static func assert<V: View>(
        _ view: V,
        name: String,
        size: CGSize,
        scheme: ColorScheme = .light,
        dynamicTypeSize: DynamicTypeSize = .large,
        tolerance: Double = defaultTolerance,
        /// 允许「画面只有背景」。
        ///
        /// 只有 AppBackdrop 自己的基线该传 true——它的内容本来就是背景。
        /// 其它任何组件传 true 都等于承认这条测试什么都没测。
        allowsBackdropOnly: Bool = false,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        guard let cgImage = render(
            view,
            size: size,
            scheme: scheme,
            dynamicTypeSize: dynamicTypeSize
        ) else {
            XCTFail("ImageRenderer 未产出位图：\(name)", file: file, line: line)
            return
        }

        // ── 产物有效性：这张图里到底有没有内容 ──
        //
        // 为什么必须有这一层：基线的本质是「一张能反映组件长什么样的像素快照」。
        // 如果一个组件在 ImageRenderer 里渲染不出来（ScrollView 内容不参与布局、
        // List 直接 SIGSEGV、系统控件变成占位符），拿到的就是一张**只有背景**的图。
        //
        // 这种图作为基线是**假测试**：它一样能通过，也一样能挡住"背景变了"，
        // 但它对组件本身零看守——改了组件它还是绿。项目已经出现过：
        // AppScreen 的基线只剩 AppBackdrop，AppList 的 empty 态基线 0.00% 内容。
        if !allowsBackdropOnly, !isUpdateMode {
            let blank = backdropSimilarity(
                image: cgImage, size: size, scheme: scheme, dynamicTypeSize: dynamicTypeSize
            )
            // 阈值 0.995 是量出来的，不是拍的：
            //   · 真空白（AppList.empty）   → 相似度 100.0%
            //   · 只有一行文字（AppKeyValueRow）→ 97%
            //   · 五个小标签（ServiceTypeBadge）→ 97%
            // 把阈值放在 99.5%，既能抓住真空白，又不会误杀"内容少但确实有内容"的组件。
            if blank > 0.995 {
                XCTFail("""
                快照 \(name) 与「只有背景」的图几乎相同（相似度 \(Int(blank * 100))%）——
                说明这个组件在当前渲染环境下没有画出任何内容，这条测试是假测试。

                该怎么做：
                  · 若组件依赖 ScrollView / List，ImageRenderer 渲染不出它的内容
                    → 放弃快照，在 gate.sh 的 EXEMPT 里写明理由
                  · 若是包装层写错了（内容没被放进 body）→ 修组件
                  · 只有 AppBackdrop 自己的基线可以传 allowsBackdropOnly: true
                """, file: file, line: line)
                return
            }
        }

        let fileName = "\(name).png"
        let baselineURL = baselineDirectory.appendingPathComponent(fileName)

        // ── 环境不同就不比像素 ──
        // 详见上面「环境指纹」的说明。这里跳过而**不是**失败，
        // 因为跨机器像素差异是可预期的噪声，不是产品缺陷。
        if !isUpdateMode, FileManager.default.fileExists(atPath: baselineURL.path) {
            let recorded = loadRecordedEnvironment(for: name)
            if let recorded, recorded != environmentFingerprint {
                skippedCrossEnvironment.append(name)
                return
            }
        }

        // 首次 / 更新模式：写基线并失败，强制人工 review
        if isUpdateMode || !FileManager.default.fileExists(atPath: baselineURL.path) {
            try FileManager.default.createDirectory(
                at: baselineDirectory,
                withIntermediateDirectories: true
            )
            try writePNG(cgImage, to: baselineURL)
            recordEnvironment(for: name)

            if !isUpdateMode {
                throw Failure.missingBaseline(name, baselineURL)
            }
            return
        }

        guard let baseline = loadPNG(from: baselineURL) else {
            throw Failure.missingBaseline(name, baselineURL)
        }

        guard baseline.width == cgImage.width, baseline.height == cgImage.height else {
            throw Failure.sizeMismatch(
                name: name,
                expected: (baseline.width, baseline.height),
                actual: (cgImage.width, cgImage.height)
            )
        }

        let ratio = pixelDifferenceRatio(baseline, cgImage)
        guard ratio <= tolerance else {
            let diffURL = try? writeDiff(baseline, cgImage, name: name)
            throw Failure.pixelDiff(
                name: name,
                ratio: ratio,
                tolerance: tolerance,
                diffPath: diffURL
            )
        }
    }

    // MARK: - 位图 IO


    // ─────────────────────────────────────────────────────────────────────
    // 环境指纹
    // ─────────────────────────────────────────────────────────────────────
    //
    // 为什么必须有这个：快照是**逐像素**比对，而像素依赖渲染环境——
    // macOS 版本、字体版本、抗锯齿实现、AppKit 材质。同一段 SwiftUI：
    //
    //   本机 macOS 27.2.1  →  基线录在这里
    //   CI runner          →  同样的 View 差 2.7%，超容差
    //
    // 这不是 bug，是快照测试的固有性质。真实的 CI 事故：26 个测试全红，
    // 全部是像素差异，逻辑一个没错。
    //
    // 两种错误做法：
    //   · 调大容差到 3% —— 真回归（颜色改了、布局错位）也会被放过
    //   · 干脆删掉快照 —— 视觉回归彻底没人看守
    //
    // 正确做法：基线记住自己是在哪个环境录的。**环境不同就不比像素**，
    // 明确跳过并说明原因。这样：
    //   · 本机：完整像素看守（改动立刻红）
    //   · CI：跳过像素比对，但仍验证「能渲染、不是空白、不崩」
    // 代价是 CI 不再看守视觉，这是必须写在明处的取舍。

    /// 本轮因环境指纹不同而跳过比对的基线名。
    /// 测试类可以在 tearDown 里打印出来——**「跳过」必须看得见**，
    /// 否则哪天全部跳过，门禁仍是绿的，就退化成了形式测试。
    nonisolated(unsafe) public static var skippedCrossEnvironment: [String] = []

    public static var environmentFingerprint: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion) \(arch)"
    }

    /// 旧版共享环境文件。**只读，用于兼容，不再写入。**
    ///
    /// 详见下方 `recordEnvironment(for:)` 的说明。
    private static let legacyEnvMapURL = baselineDirectory.appendingPathComponent("__environment.json")

    /// 每张基线自己的环境指纹文件：`<基线名>.env.json`。
    ///
    /// ## 为什么从「一个共享 JSON」改成「每张基线一个 sidecar」
    ///
    /// 旧做法把所有基线的环境指纹写进同一个 `__environment.json`。
    /// 后果是**任何一张卡只要新增基线，就必须改这个文件** ——
    /// 于是两张快照卡永远无法并行：
    ///
    ///   T210 占着 `__Snapshots__` → T212 拍完基线却 claim 不到、也无法 done
    ///   （R-20261212-0354 报的就是这个）
    ///
    /// 这跟 L10n 三个 `.strings` 文件被所有 UI 卡争抢是同一类问题：
    /// **共享的可写资源把并行工作串行化**。
    ///
    /// 改成每张基线一个 sidecar 后，两张卡改的物理文件不重叠 ——
    /// 卡边界可以精确到「我这张图的 PNG + 它的 env 文件」。
    private static func envSidecarURL(for name: String) -> URL {
        baselineDirectory.appendingPathComponent("\(name).env.json")
    }

    /// 读取某张基线登记的环境指纹。
    ///
    /// **public 是刻意的**：`testEveryBaselineHasEnvironmentFingerprint`
    /// 必须用与运行期**完全相同**的读取顺序，否则会出现
    /// 「测试说没登记、运行期却能读到」的分叉 —— 那正是本方法改成
    /// sidecar 时踩过的：写侧切了、读侧的测试没跟着切，
    /// 于是任何新增基线的卡都被判红，且卡在一个死锁里
    /// （改共享文件→越界，不改→CI 红）。
    public static func loadRecordedEnvironment(for name: String) -> String? {
        // 先读新格式
        if let data = try? Data(contentsOf: envSidecarURL(for: name)),
           let map = try? JSONDecoder().decode([String: String].self, from: data),
           let value = map[name] {
            return value
        }
        // 回落到旧的共享文件。迁移期间两套并存：
        // 130 条历史基线没有 sidecar，删掉那个文件会让它们的环境校验
        // 静默失效 —— 那等于把「跨机器像素差异」当成真实回归。
        guard let data = try? Data(contentsOf: legacyEnvMapURL),
              let map = try? JSONDecoder().decode([String: String].self, from: data)
        else { return nil }
        return map[name]
    }

    private static func recordEnvironment(for name: String) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode([name: environmentFingerprint]) {
            try? FileManager.default.createDirectory(
                at: baselineDirectory, withIntermediateDirectories: true
            )
            try? data.write(to: envSidecarURL(for: name))
        }
    }

    /// 目标图与「只有背景」的图有多相似（0 = 完全不同，1 = 一模一样）。
    ///
    /// 用来识别「渲染不出内容」的假基线。做法是把同尺寸、同 scheme 的
    /// `AppBackdrop()` 渲一张，逐像素比对。
    ///
    /// 为什么不用「文件太小」「颜色太少」这类启发式：实测都不成立——
    /// AppList 的空白基线有 18865 字节、81 种颜色，比很多正常基线还"丰富"，
    /// 因为背景本身就有渐变。只有「和纯背景比」才判得准。
    @MainActor
    public static func similarity(
        _ a: CGImage, _ b: CGImage
    ) -> Double {
        let pa = pixels(a), pb = pixels(b)
        guard pa.bpp > 0, pb.bpp > 0,
              a.width == b.width, a.height == b.height else { return 0 }

        var same = 0
        let total = a.width * a.height
        for y in 0..<a.height {
            for x in 0..<a.width {
                let oa = y * pa.bytesPerRow + x * pa.bpp
                let ob = y * pb.bytesPerRow + x * pb.bpp
                guard oa + 2 < pa.bytes.count, ob + 2 < pb.bytes.count else { continue }
                if pa.bytes[oa] == pb.bytes[ob],
                   pa.bytes[oa + 1] == pb.bytes[ob + 1],
                   pa.bytes[oa + 2] == pb.bytes[ob + 2] {
                    same += 1
                }
            }
        }
        return total > 0 ? Double(same) / Double(total) : 0
    }

    /// 渲染一张「只有背景」的图，返回相似度（无内容时接近 1）。
    @MainActor
    public static func backdropSimilarity(
        image: CGImage,
        size: CGSize,
        scheme: ColorScheme,
        dynamicTypeSize: DynamicTypeSize
    ) -> Double {
        let plain = Color.clear
            .frame(width: size.width, height: size.height)
            .background(AppBackdrop())
        guard let blank = render(
            plain, size: size, scheme: scheme, dynamicTypeSize: dynamicTypeSize
        ) else { return 0 }
        return similarity(image, blank)
    }

    public static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let dest = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    public static func loadPNG(from url: URL) -> CGImage? {
        #if canImport(ImageIO)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
        #else
        return nil
        #endif
    }

    // MARK: - 像素比对

    /// 取 RGBA 字节。
    public static func pixels(_ image: CGImage) -> (bytes: [UInt8], bytesPerRow: Int, bpp: Int) {
        let data = image.dataProvider?.data as Data? ?? Data()
        return ([UInt8](data), image.bytesPerRow, image.bitsPerPixel / 8)
    }

    /// 差异像素占比。
    public static func pixelDifferenceRatio(_ a: CGImage, _ b: CGImage) -> Double {
        let pa = pixels(a), pb = pixels(b)
        guard pa.bpp > 0, pb.bpp > 0 else { return 1.0 }

        var differing = 0
        var total = 0

        for y in 0..<min(a.height, b.height) {
            for x in 0..<min(a.width, b.width) {
                let oa = y * pa.bytesPerRow + x * pa.bpp
                let ob = y * pb.bytesPerRow + x * pb.bpp
                guard oa + 2 < pa.bytes.count, ob + 2 < pb.bytes.count else { continue }

                // 逐通道比较，阈值 2 容忍抗锯齿抖动
                let dr = abs(Int(pa.bytes[oa])     - Int(pb.bytes[ob]))
                let dg = abs(Int(pa.bytes[oa + 1]) - Int(pb.bytes[ob + 1]))
                let db = abs(Int(pa.bytes[oa + 2]) - Int(pb.bytes[ob + 2]))

                if dr > 2 || dg > 2 || db > 2 {
                    differing += 1
                }
                total += 1
            }
        }

        guard total > 0 else { return 1.0 }
        return Double(differing) / Double(total)
    }

    /// 写差异图，便于人工定位（红点标出不同像素）。
    public static func writeDiff(_ a: CGImage, _ b: CGImage, name: String) throws -> URL {
        let pa = pixels(a), pb = pixels(b)
        guard pa.bpp > 0, pb.bpp > 0 else { throw CocoaError(.featureUnsupported) }

        var output = [UInt8](repeating: 0, count: pa.bytesPerRow * a.height)
        for y in 0..<a.height {
            for x in 0..<a.width {
                let oa = y * pa.bytesPerRow + x * pa.bpp
                let ob = y * pb.bytesPerRow + x * pb.bpp
                guard oa + 2 < pa.bytes.count, ob + 2 < pb.bytes.count else { continue }

                let dr = abs(Int(pa.bytes[oa])     - Int(pb.bytes[ob]))
                let dg = abs(Int(pa.bytes[oa + 1]) - Int(pb.bytes[ob + 1]))
                let db = abs(Int(pa.bytes[oa + 2]) - Int(pb.bytes[ob + 2]))

                if dr > 2 || dg > 2 || db > 2 {
                    output[oa] = 255; output[oa + 1] = 0; output[oa + 2] = 0
                } else {
                    // 未差异处用基线灰化，突出红点
                    let gray = UInt8(Double(Int(pa.bytes[oa])) * 0.3)
                    output[oa] = gray; output[oa + 1] = gray; output[oa + 2] = gray
                }
                if oa + 3 < output.count {
                    output[oa + 3] = pa.bytes.count > oa + 3 ? pa.bytes[oa + 3] : 255
                }
            }
        }

        #if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
        guard let provider = CGDataProvider(data: Data(output) as CFData),
              let diffImage = CGImage(
                width: a.width,
                height: a.height,
                bitsPerComponent: 8,
                bitsPerPixel: pa.bpp * 8,
                bytesPerRow: pa.bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: a.bitmapInfo,
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
              ) else {
            throw CocoaError(.featureUnsupported)
        }

        // 差异图**不能**写进 baselineDirectory。
        //
        // 原来写在那儿，每失败一次就在基线目录里留一张 `__diff__*.png`。
        // 后果有两个：① 门禁按该目录里的 png 数量算覆盖率，差异图会被当成
        // 基线，覆盖率虚高；② 失败产物混在基线里，人分不清哪张是权威。
        // 移到临时目录，失败时打印路径供人工定位。
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("onway-snapshot-diffs", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(name).png")
        try writePNG(diffImage, to: url)
        return url
        #else
        throw CocoaError(.featureUnsupported)
        #endif
    }
}
