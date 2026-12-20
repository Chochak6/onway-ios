import XCTest
@testable import OnwayDomain
@testable import OnwayUI
@testable import OnwayUIKit

/// T971（T965 打回的阻断）：Step1 接受小数重量后，`HomeView.makeRequestDraft` 也必须用同口径解析，
/// 并跟随 Carrier 先例向上取整成 `PositiveInt`（域契约只收整数 kg）；否则带小数的寄件单永远提交失败。
final class T971MakeRequestDraftWeightTests: XCTestCase {

    private let pickupPoint = GeoPoint(latitude: 3.1491, longitude: 101.7135)
    private let dropoffPoint = GeoPoint(latitude: 3.1186, longitude: 101.6761)

    private func address(name: String, coordinate: GeoPoint?) -> HomeSendAddress {
        HomeSendAddress(name: name, contactName: "Meng Gzuze", contactPhone: "+60 12-345 6789", coordinate: coordinate)
    }

    private func draft(weight: String) -> Result<RequestDraft, SendRequestValidationError> {
        HomeView.makeRequestDraft(
            parcel: SendParcelDraft(
                kind: .parcel,
                dimensions: ParcelDimensions(length: "40", width: "30", height: "20"),
                weightText: weight,
                quantity: 1
            ),
            pickup: address(name: "Pavilion Kuala Lumpur", coordinate: pickupPoint),
            dropoff: address(name: "Mid Valley Megamall", coordinate: dropoffPoint),
            time: SendTimeDraft(mode: .exact, exact: SendTimeDraft.defaultDate(hour: 15)),
            offeredPrice: nil
        )
    }

    private func weightKg(_ weight: String) throws -> Int {
        try draft(weight: weight).get().weightKg.value
    }

    /// 小数重量 → 向上取整（与 Carry 先例 `Int(kilograms.rounded(.up))` 同口径）。
    func testFractionalWeightsRoundUpIntoPositiveInt() throws {
        XCTAssertEqual(try weightKg("1.5"), 2)
        XCTAssertEqual(try weightKg("1.0"), 1)
        XCTAssertEqual(try weightKg("0.5"), 1)
        XCTAssertEqual(try weightKg("2.5"), 3)
        XCTAssertEqual(try weightKg("3.0"), 3)
        // 整数仍原值，不因取整而变化。
        XCTAssertEqual(try weightKg("3"), 3)
        XCTAssertEqual(try weightKg(" 5 "), 5)
    }

    /// 非法重量 → failure（原 submitIncomplete 提示），不会构造出 0/负值。
    func testInvalidWeightsFailWithSubmitIncomplete() {
        for raw in ["0", "-1", "abc", "500.01", "", "1e2", "+3", "3."] {
            switch draft(weight: raw) {
            case .success:
                XCTFail("重量「\(raw)」应失败")
            case .failure(let error):
                XCTAssertEqual(error.message, L10n.text("send.review.submitIncomplete"), "「\(raw)」应给原提示")
            }
        }
    }

    /// 与 Step1 同口径：Step1 认为合法的小数，装配层不得再失败（本卡阻断的正是这条断链）。
    func testEveryStep1ValidWeightAssembles() {
        for raw in ["0.5", "1", "1.5", "2.5", "3.0", "10.25", "500"] {
            XCTAssertNotNil(ParcelValidation.positiveKilograms(raw), "Step1 应接受 \(raw)")
            XCTAssertNoThrow(try draft(weight: raw).get(), "Step1 接受 \(raw) 时装配层也必须成功")
        }
    }

    /// parseDecimal 收紧：只接受十进制字面量（拒科学计数/正号/尾点/前点/逗号/全角）。
    func testParseDecimalAcceptsOnlyDecimalLiterals() {
        for raw in ["1.5", "3.0", "0.5", "5", " 1.5 "] {
            XCTAssertNotNil(ParcelValidation.positiveKilograms(raw), "应接受十进制字面量：\(raw)")
        }
        for raw in ["1e2", "1E2", "+3", "3.", ".5", "1,5", "１.５", "inf", "nan", "0x10", "5 kg"] {
            XCTAssertNil(ParcelValidation.positiveKilograms(raw), "不是十进制字面量，应拒绝：\(raw)")
        }
    }

    /// P2-1：重量 ≤0 的行内错误必须是重量语义，不是通用的「长度至少需要 1 个字符」。
    func testWeightTooShortUsesWeightSpecificMessage() throws {
        let page = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Sources/OnwayUI/Send/SendParcelView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(page.contains("return SendParcelCopy.weightMustBePositive"),
                      "weightErrorText 对 .tooShort 必须给重量专用文案")
        let message = SendParcelCopy.weightMustBePositive
        XCTAssertFalse(message.isEmpty)
        XCTAssertFalse(message.contains("send.parcel."), "不得回显 key")
        XCTAssertFalse(message.contains("字符") || message.lowercased().contains("characters"),
                       "重量错误不得复用字符长度文案：\(message)")
        XCTAssertFalse(message.contains("至少 1 kg") || message.lowercased().contains("at least 1 kg"),
                       "0.5 kg 已合法，不得再提示「至少 1 kg」")
    }

    /// P2-2：非法自定义值（0/abc）不得被当作有效自定义重量回显 badge/help/选中态。
    func testInvalidCustomWeightIsNotEchoedAsValid() throws {
        let options = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Sources/OnwayUI/Send/SendParcelOptions.swift"),
            encoding: .utf8
        )
        guard let start = options.range(of: "private var isCustomWeight: Bool {")?.lowerBound,
              let end = options.range(of: "@State private var weightCustomExpanded")?.lowerBound else {
            return XCTFail("找不到 isCustomWeight 切片")
        }
        let slice = options[start..<end]
        XCTAssertTrue(slice.contains("ParcelValidation.positiveKilograms(trimmed) != nil"),
                      "isCustomWeight 必须要求重量合法（0/abc 不算自定义有效值）")
        XCTAssertFalse(ParcelValidation.positiveKilograms("0").map { _ in true } ?? false)
        XCTAssertFalse(ParcelValidation.positiveKilograms("abc").map { _ in true } ?? false)
        XCTAssertTrue(ParcelValidation.positiveKilograms("1.5").map { _ in true } ?? false)
    }
}
