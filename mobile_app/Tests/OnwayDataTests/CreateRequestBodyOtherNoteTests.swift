import XCTest
@testable import OnwayData
import OnwayDomain

/// T743：`CreateRequestBody` 对 `otherNote` 的**编码口径**（U-3 定稿）。
///
/// 为什么必须在编码层测、而不是只测 `RequestDraft.otherNote`：
/// spec（`docs/backend/02-delivery-create.md` §U-3 / 10-data-dictionary §6.1）要求
/// **未选「其他」时整个字段不出现**（不是 `null`、不是空串）。
/// 「字段在不在」只有把请求体真的编码成 JSON 才看得见 —— 断言 Swift 属性为 nil
/// 不能证明它没被序列化成 `"otherNote": null`。
final class CreateRequestBodyOtherNoteTests: XCTestCase {

    /// `GeoPoint` 是 failable init（越界/非有限值返回 nil），测试夹具用固定合法坐标。
    private var pickup: GeoPoint { GeoPoint(latitude: 3.1491, longitude: 101.7135)! }
    private var dropoff: GeoPoint { GeoPoint(latitude: 3.1186, longitude: 101.6761)! }

    private func draft(otherNote: String?) -> RequestDraft {
        RequestDraft(
            parcelName: "Parcel",
            parcelType: "GENERAL",
            weightKg: PositiveInt(3)!,
            dimensions: PackageDimensions(length: 40, width: 30, height: 20)!,
            pickup: pickup,
            destination: dropoff,
            expectedPickupWindow: DateInterval(
                start: Date(timeIntervalSince1970: 1_800_000_000),
                duration: 3600
            ),
            userOfferedPrice: nil,
            otherNote: otherNote
        )
    }

    /// 把请求体编码成 JSON 字典（与 `HTTPClient` 用同一个 `JSONEncoder`）。
    private func encode(_ draft: RequestDraft) throws -> [String: Any] {
        let data = try JSONEncoder().encode(CreateRequestBody(draft: draft))
        return try XCTUnwrap(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
    }

    /// 有 otherNote → 键存在且值原样（大小写、空白保持装配层的 trim 结果）。
    func testOtherNoteIsEncodedWhenPresent() throws {
        let json = try encode(draft(otherNote: "Wooden crate"))
        XCTAssertEqual(json["otherNote"] as? String, "Wooden crate")
        XCTAssertEqual(json["parcelType"] as? String, "GENERAL")
    }

    /// 无 otherNote → **键整个不出现**（不是 null、不是空串）。
    func testOtherNoteKeyIsAbsentWhenNil() throws {
        let json = try encode(draft(otherNote: nil))
        XCTAssertNil(json["otherNote"], "未选「其他」时该字段必须整字段不出现")
        XCTAssertFalse(
            json.keys.contains("otherNote"),
            "spec 要求未选「其他」时不传该字段（null/空串都不行）"
        )
    }

    /// 空白串 / 超 500 → 编码层降级为「不带该字段」，不发非法值给后端。
    func testBlankOrOversizedOtherNoteIsDropped() throws {
        for bad in ["", "   ", String(repeating: "x", count: 501)] {
            let json = try encode(draft(otherNote: bad))
            XCTAssertNil(
                json["otherNote"],
                "空白/超长 otherNote（\(bad.count) 字符）不该被发出去"
            )
        }
    }

    /// 恰好 500 字符 → 保留（边界不能误丢）。
    func testOtherNoteAtLimitIsKept() throws {
        let note = String(repeating: "y", count: 500)
        let json = try encode(draft(otherNote: note))
        XCTAssertEqual((json["otherNote"] as? String)?.count, 500)
    }

    // MARK: - parcelName 的 1–80 编码兜底（T744 复审缺陷）

    /// 超长 `parcelName` 在编码层被降级为空串（不截断、不静默改写），
    /// 让后端按 spec 明确报 `parcelName` 必填失败 —— 而不是发 81 字符换回通用 400。
    func testOversizedParcelNameIsDroppedNotTruncated() throws {
        var draft = draft(otherNote: nil)
        draft.parcelName = String(repeating: "n", count: 81)
        let json = try encode(draft)
        XCTAssertEqual(json["parcelName"] as? String, "", "超长名称降级为空串，不截断成 80 字符冒充合法")
    }

    /// 空白名称同样降级为空串（spec：空白串按缺失处理）。
    func testBlankParcelNameIsDropped() throws {
        var draft = draft(otherNote: nil)
        draft.parcelName = "   "
        XCTAssertEqual(try encode(draft)["parcelName"] as? String, "")
    }

    /// 合法名称（1–80，含边界 80）原样通过，且前后空白被 trim。
    func testValidParcelNamePassesThroughAndIsTrimmed() throws {
        var draft = draft(otherNote: nil)
        draft.parcelName = "  Small parcel  "
        XCTAssertEqual(try encode(draft)["parcelName"] as? String, "Small parcel")

        draft.parcelName = String(repeating: "m", count: 80)
        XCTAssertEqual((try encode(draft)["parcelName"] as? String)?.count, 80)
    }

    /// `parcelType` 仍统一大写化（映射表给的值本来就是大写，这里守回归）。
    func testParcelTypeIsUppercased() throws {
        var lower = draft(otherNote: nil)
        lower.parcelType = "general"
        XCTAssertEqual(try encode(lower)["parcelType"] as? String, "GENERAL")
    }
}
