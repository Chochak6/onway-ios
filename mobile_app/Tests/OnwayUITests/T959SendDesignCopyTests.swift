import XCTest
import OnwayUIKit
import OnwayDomain
@testable import OnwayUI

/// T959 · T955 报的 08 Time / 09 Review / 10 匹配 / 提交后浮卡 文案·日期格式·副标·a11y 修复的守卫。
///
/// 守住 5 项（对齐设计 08/09/10/26）：
/// 1) 08 分段文案：出发预约时间 / 出发时间段（原「取货…」）；
/// 2) 日期格式统一走 `AppDateTimeText`：zh `2026 年 12 月 12 日，15:00`、en `12 Dec 2026, 15:00`，
///    AppDatePicker（08）与 HomeView.pickupTimeItem（09）同源 → 不再出现「12 12月 2026」混排；
/// 3) 08 副标 zh `第 2 步，共 3 步`（中文逗号，不是「/」）；
/// 4) 提交后首页浮卡标题对齐设计 26/16：`正在匹配订单` / `Matching orders`（保留单号/路线 meta 行）；
/// 5) 10 候选卡整卡读屏标签非空：`Aina Rahman，匹配度 96%，RM 189`。
final class T959SendDesignCopyTests: XCTestCase {

    private func packageRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
    }

    private func source(_ relativePath: String) throws -> String {
        try String(contentsOf: packageRoot().appendingPathComponent(relativePath), encoding: .utf8)
    }

    private func piece(_ relativePath: String) throws -> [String: Any] {
        let data = try Data(contentsOf: packageRoot().appendingPathComponent(relativePath))
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return (root?["strings"] as? [String: Any]) ?? [:]
    }

    private func value(_ strings: [String: Any], _ key: String, _ lang: String) -> String? {
        let entry = strings[key] as? [String: Any]
        let loc = entry?["localizations"] as? [String: Any]
        let langEntry = loc?[lang] as? [String: Any]
        let unit = langEntry?["stringUnit"] as? [String: Any]
        return unit?["value"] as? String
    }

    private func sampleDate(hour: Int = 15) -> Date {
        var c = DateComponents()
        c.year = 2026; c.month = 12; c.day = 12; c.hour = hour; c.minute = 0
        c.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        return Calendar(identifier: .gregorian).date(from: c)!
    }

    // MARK: 1) 08 分段文案

    func testSendTimeModeCopyUsesDepartureWording() throws {
        let send = try piece("localization/pieces/send.xcstrings")
        XCTAssertEqual(value(send, "send.time.mode.exact", "zh-Hans"), "出发预约时间")
        XCTAssertEqual(value(send, "send.time.mode.exact", "en"), "Departure appointment")
        XCTAssertEqual(value(send, "send.time.mode.window", "zh-Hans"), "出发时间段")
        XCTAssertEqual(value(send, "send.time.mode.window", "en"), "Departure window")
    }

    // MARK: 2) 日期格式（同一 helper，zh/en 都覆盖）

    func testUnifiedDateTimeTextZhAndEn() {
        let date = sampleDate()
        XCTAssertEqual(
            AppDateTimeText.string(from: date, locale: Locale(identifier: "zh-Hans-CN")),
            "2026 年 12 月 12 日，15:00",
            "zh 设计格式：YYYY 年 M 月 D 日，HH:mm"
        )
        XCTAssertEqual(
            AppDateTimeText.string(from: date, locale: Locale(identifier: "zh_CN")),
            "2026 年 12 月 12 日，15:00",
            "zh_CN（下划线 locale）也要走中文格式"
        )
        XCTAssertEqual(
            AppDateTimeText.string(from: date, locale: Locale(identifier: "en_MY")),
            "12 Dec 2026, 15:00",
            "en 设计格式：12 Dec 2026, 15:00"
        )
        // 不再有「12 12月 2026」这种 dd + zh 月名混排。
        for locale in ["zh-Hans-CN", "zh_CN", "en_MY", "en_US"] {
            let text = AppDateTimeText.string(from: date, locale: Locale(identifier: locale))
            XCTAssertFalse(text.contains("12月 2026"), "混排回归：\(text)")
            XCTAssertFalse(text.contains("12月2026"), "混排回归：\(text)")
        }
        // 时区固定吉隆坡：同刻 UTC 15:00 在 KL 是 23:00。
        let utc = ISO8601DateFormatter().date(from: "2026-12-12T15:00:00Z")!
        XCTAssertEqual(
            AppDateTimeText.string(from: utc, locale: Locale(identifier: "zh-Hans")),
            "2026 年 12 月 12 日，23:00",
            "必须固定 Asia/Kuala_Lumpur 时区"
        )
    }

    func testDatePickerAndHomePickupTimeShareTheSameFormatter() throws {
        let picker = try source("Sources/OnwayUIKit/Primitives/AppDatePicker.swift")
        XCTAssertTrue(picker.contains("public enum AppDateTimeText"))
        XCTAssertTrue(picker.contains("AppDateTimeText.string(from: selection)"))
        XCTAssertFalse(picker.contains("dd MMM yyyy, HH:mm"), "AppDatePicker 不得再硬编码旧格式")

        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        XCTAssertTrue(home.contains("AppDateTimeText.string(from: sendTime.exact)"))
        XCTAssertTrue(home.contains("AppDateTimeText.string(from: sendTime.earliest)"))
        XCTAssertTrue(home.contains("AppDateTimeText.string(from: sendTime.latest)"))
        XCTAssertFalse(home.contains("DateFormatter()"), "pickupTimeItem 不得再用自建 DateFormatter（曾致 12 12月 混排）")
    }

    // MARK: 3) 08 副标中文逗号

    func testSendTimeSubtitleUsesChineseComma() throws {
        let send = try piece("localization/pieces/send.xcstrings")
        XCTAssertEqual(value(send, "send.time.subtitle", "zh-Hans"), "第 2 步，共 3 步")
        XCTAssertEqual(value(send, "send.time.subtitle", "en"), "Step 2 of 3")
    }

    // MARK: 4) 提交后首页浮卡标题对齐设计 26/16

    func testHomeFloatingCardTitleMatchesDesign() throws {
        let home = try piece("localization/pieces/home.xcstrings")
        XCTAssertEqual(value(home, "home.active.candidates", "zh-Hans"), "正在匹配订单")
        XCTAssertEqual(value(home, "home.active.candidates", "en"), "Matching orders")
        XCTAssertEqual(value(home, "home.active.waiting", "zh-Hans"), "正在匹配订单")
        XCTAssertEqual(value(home, "home.active.waiting", "en"), "Matching orders")
        // 设计 26/16 原文（carry 匹配浮卡标题）——两侧一致。
        let carry = try piece("localization/pieces/carry.xcstrings")
        XCTAssertEqual(value(carry, "carry.order.matching.title", "zh-Hans"), "正在匹配订单")
        XCTAssertEqual(value(carry, "carry.order.matching.title", "en"), "Matching orders")
    }

    // MARK: 5) 10 候选卡读屏标签

    func testCandidateCardAccessibilityLabel() throws {
        let send = try piece("localization/pieces/send.xcstrings")
        let zh = value(send, "matches.candidate.a11y", "zh-Hans") ?? ""
        let en = value(send, "matches.candidate.a11y", "en") ?? ""
        XCTAssertFalse(zh.isEmpty); XCTAssertFalse(en.isEmpty)

        let summary = CandidateSummary(
            userId: "U-a1", displayName: "Aina Rahman", initials: "AR",
            vehicleModel: "Cold Van 4.2m", plateNumber: "WQK 8184",
            matchPercent: 96, priceRM: Money(cents: 18900)!, etaMinutes: 18
        )
        let zhLabel = MatchesCopy.candidateAccessibilityLabel(summary)
        let enLabel = MatchesCopy.candidateAccessibilityLabel(summary)
        XCTAssertTrue(zhLabel.contains("Aina Rahman"), zhLabel)
        XCTAssertTrue(zhLabel.contains("%"), "必须含匹配度百分比：\(zhLabel)")
        XCTAssertTrue(zhLabel.contains("96"), "必须含匹配度数字：\(zhLabel)")
        XCTAssertTrue(zhLabel.contains("189"), "必须含价格：\(zhLabel)")
        XCTAssertFalse(zhLabel.isEmpty)
        XCTAssertTrue(enLabel.contains("Aina Rahman"))

        let matches = try source("Sources/OnwayUI/Send/MatchesView.swift")
        XCTAssertTrue(matches.contains(".accessibilityElement(children: .ignore)"))
        XCTAssertTrue(matches.contains(".accessibilityLabel(MatchesCopy.candidateAccessibilityLabel(summary))"))
        XCTAssertTrue(matches.contains(".accessibilityAction {"))
        XCTAssertTrue(matches.contains("matches.candidate.a11y"))
    }
}
