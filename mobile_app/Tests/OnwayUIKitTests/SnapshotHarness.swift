import XCTest
import SwiftUI
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics
import AppKit
@testable import OnwayUIKit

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
/// 基线目录：`Tests/OnwayUIKitTests/__Snapshots__/`（与测试文件同级，入库）
enum SnapshotHarness {

    /// 基线根目录。用 `#filePath` 定位到本测试文件所在目录，避免依赖工作目录。
    static let baselineDirectory: URL = {
        let thisFile = URL(fileURLWithPath: #filePath)
        return thisFile
            .deletingLastPathComponent()
            .appendingPathComponent("__Snapshots__", isDirectory: true)
    }()

    /// 是否强制重写基线。
    static var isUpdateMode: Bool {
        ProcessInfo.processInfo.environment["UPDATE_SNAPSHOTS"] == "1"
    }

    /// 允许的像素差异比例。
    ///
    /// 为什么不是 0：SwiftUI 在不同宿主上做文字抗锯齿会产生极少量差异。
    /// 但 0.5% 是**上限**，不是掩盖回归的借口——真正的视觉改动远超这个量级。
    static let defaultTolerance: Double = 0.005

    enum Failure: Error, CustomStringConvertible {
        case missingBaseline(String, URL)
        case sizeMismatch(name: String, expected: (Int, Int), actual: (Int, Int))
        case pixelDiff(name: String, ratio: Double, tolerance: Double, diffPath: URL?)

        var description: String {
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
    static func render<V: View>(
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
    static func assert<V: View>(
        _ view: V,
        name: String,
        size: CGSize,
        scheme: ColorScheme = .light,
        dynamicTypeSize: DynamicTypeSize = .large,
        tolerance: Double = defaultTolerance,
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

        let fileName = "\(name).png"
        let baselineURL = baselineDirectory.appendingPathComponent(fileName)

        // 首次 / 更新模式：写基线并失败，强制人工 review
        if isUpdateMode || !FileManager.default.fileExists(atPath: baselineURL.path) {
            try FileManager.default.createDirectory(
                at: baselineDirectory,
                withIntermediateDirectories: true
            )
            try writePNG(cgImage, to: baselineURL)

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

    static func writePNG(_ image: CGImage, to url: URL) throws {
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

    static func loadPNG(from url: URL) -> CGImage? {
        #if canImport(ImageIO)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
        #else
        return nil
        #endif
    }

    // MARK: - 像素比对

    /// 取 RGBA 字节。
    static func pixels(_ image: CGImage) -> (bytes: [UInt8], bytesPerRow: Int, bpp: Int) {
        let data = image.dataProvider?.data as Data? ?? Data()
        return ([UInt8](data), image.bytesPerRow, image.bitsPerPixel / 8)
    }

    /// 差异像素占比。
    static func pixelDifferenceRatio(_ a: CGImage, _ b: CGImage) -> Double {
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
    static func writeDiff(_ a: CGImage, _ b: CGImage, name: String) throws -> URL {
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
