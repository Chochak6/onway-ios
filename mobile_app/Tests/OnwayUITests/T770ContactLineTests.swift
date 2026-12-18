import XCTest
@testable import OnwayUI
@testable import OnwayDomain

/// T770 追加项（用户真机：Review 地址块看不到联系人）。
///
/// 根因不是渲染：`sampleDropoff` 没有 `contactName/contactPhone` →
/// `HomeSendAddress.contactLine` 返回 nil → `SendReviewView.addressRow` 的
/// `if let contact` 直接跳过 → D 行只剩地名 + 区域。
///
/// 这里钉两件事：
///   1. 样例补齐后 D 的 `contactLine` 与设计稿 D 行一致（`Amir Rahman · +60 12-987 6543`）；
///   2. `contactLine` 的「姓名+电话都要有」guard 与录入校验一致（`HomeContactSheet.canSave`
///      要求两项都非空），所以 **guard 不收窄也不放宽** —— 四个组合逐一断言。
final class T770ContactLineTests: XCTestCase {

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // …/Tests/OnwayUITests
            .deletingLastPathComponent()   // …/Tests
            .deletingLastPathComponent()   // …/mobile_app
    }

    // MARK: - 样例（真机缺陷的直接修复）

    func testSampleDropoffNowCarriesRecipientContact() {
        XCTAssertEqual(
            HomeSendAddress.sampleDropoff.contactName, "Amir Rahman",
            "T770：D 样补收件联系人姓名（= 设计稿 review-final 的 D 行）"
        )
        XCTAssertEqual(HomeSendAddress.sampleDropoff.contactPhone, "+60 12-987 6543")
        XCTAssertEqual(
            HomeSendAddress.sampleDropoff.contactLine,
            "Amir Rahman · +60 12-987 6543",
            "T770：D 的 contactLine 非 nil —— Review 地址块 D 行才会显示联系人"
        )
        // P 行保持原样（账号本人）
        XCTAssertEqual(
            HomeSendAddress.samplePickup.contactLine,
            "Meng Gzuze · +60 12-345 6789"
        )
    }

    /// 两个联系人同时出现在 Review 的 `SendReviewDraft`（`HomeView.makeReviewDraft()` 口径）：
    /// senderContact / recipientContact 都来自 `contactLine`。
    func testReviewDraftPullsBothContactsFromContactLine() throws {
        let home = try String(contentsOf: packageRoot.appendingPathComponent("Sources/OnwayUI/Home/HomeView.swift"), encoding: .utf8)
        XCTAssertTrue(home.contains("senderContact: pickupAddress.contactLine"))
        XCTAssertTrue(home.contains("recipientContact: dropoffAddress.contactLine"))
        // Review 的 addressRow 里联系人行：13pt secondary + 单行截断（已有，T770 不改）
        let review = try String(contentsOf: packageRoot.appendingPathComponent("Sources/OnwayUI/Send/SendReviewView.swift"), encoding: .utf8)
        XCTAssertTrue(review.contains("if let contact = trimmed(contact)"),
                      "addressRow 用 contact 拼接「姓名 · 电话」行")
        XCTAssertTrue(review.contains(".lineLimit(1)"))
        XCTAssertTrue(review.contains(".truncationMode(.tail)"))
    }

    // MARK: - guard 四种组合（与表单校验同口径）

    func testContactLineNeedsBothNameAndPhone() {
        // ① 都有 → 拼「姓名 · 电话」（去两侧空白）
        XCTAssertEqual(
            HomeSendAddress(name: "A", contactName: " Amir Rahman ", contactPhone: " +60 12-987 6543 ").contactLine,
            "Amir Rahman · +60 12-987 6543"
        )
        // ② 只有姓名 → nil（表单上 Phone number* 必填，Save 不可点 → 不会有这种入库）
        XCTAssertNil(HomeSendAddress(name: "A", contactName: "Only Name").contactLine)
        // ③ 只有电话 → nil（同理 Full name* 必填）
        XCTAssertNil(HomeSendAddress(name: "A", contactPhone: "+60 1").contactLine)
        // ④ 都没有 / 都是空白 → nil
        XCTAssertNil(HomeSendAddress(name: "A").contactLine)
        XCTAssertNil(HomeSendAddress(name: "A", contactName: "  ", contactPhone: "  ").contactLine)
    }

    /// 录入侧校验：`HomeContactSheet.canSave` 要求姓名、电话都非空才可点 Save（两字段都带 `*`），
    /// `onSave` 只在 canSave 时调用 → 库里不可能出现「只有姓名 / 只有电话」的地址联系人。
    /// 所以 `contactLine` 的 `guard !name.isEmpty, !phone.isEmpty` 与校验一致，保持不改。
    func testContactFormRequiresBothFieldsBeforeSave() throws {
        let home = try String(contentsOf: packageRoot.appendingPathComponent("Sources/OnwayUI/Home/HomeView.swift"), encoding: .utf8)
        XCTAssertTrue(
            home.contains("private var canSave: Bool {") &&
            home.contains("!trimmedName.isEmpty && !trimmedPhone.isEmpty"),
            "HomeContactSheet.canSave 必须要求姓名、电话都非空（T770 复核 contactLine guard 的依据）"
        )
        XCTAssertTrue(home.contains("isEnabled: canSave"), "Save 按钮按 canSave 禁用")
        // 写入点唯一：contactName/contactPhone 只在联系人表单 onSave 里成对写入
        let assignments = home.components(separatedBy: "contactName = name").count - 1
        let phoneAssignments = home.components(separatedBy: "contactPhone = phone").count - 1
        XCTAssertEqual(assignments, 2, "pickup/dropoff 两处成对写 contactName")
        XCTAssertEqual(phoneAssignments, 2, "pickup/dropoff 两处成对写 contactPhone")
    }
}
