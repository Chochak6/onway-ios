// OnwayUITests —— B1 包裹信息页：字段校验与「下一步」可用性
//
// 这个文件看守的是 SCREENS.md §B1 的三条硬约束：
//   1. S3「前端校验（重量 ≤ 0、尺寸缺项）→ 字段行内 danger，**不发请求**」
//   2. 禁止项「负数不可提交」
//   3. §2.6 Disabled「`.disabled(true)` + **必须有非颜色提示**」
//
// 每条用例都对着一条**会写错的地方**，不是对着一个方法名。
//
// ⚠️ 字段集合以 SCREENS.md 为准：类型 / 尺寸（长宽高）/ 重量，**没有包裹名称**。
//    卡面写了「包裹名称」，与文档冲突，已按文档实现并开单 R-20261210-1207。

import XCTest
import OnwayDomain
@testable import OnwayUI

final class SendParcelValidationTests: XCTestCase {

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 尺寸解析
    // ═══════════════════════════════════════════════════════════════════

    /// 正整数可以解析；0 与负数必须拒绝（SCREENS B1 禁止项「负数不可提交」）。
    func testPositiveCentimetresRejectsZeroAndNegative() {
        XCTAssertEqual(ParcelValidation.positiveCentimetres("30"), 30)
        XCTAssertNil(ParcelValidation.positiveCentimetres("0"), "0 不是正数")
        XCTAssertNil(ParcelValidation.positiveCentimetres("-1"), "负数不可提交")
        XCTAssertNil(ParcelValidation.positiveCentimetres("-30"))
    }

    /// 小数必须拒绝：`PositiveInt` 是整型，契约也是整型。
    ///
    /// 这条防的是「人为把 2.5 截断成 2」——那会让用户填的值与实际下单的值不一致。
    func testPositiveCentimetresRejectsDecimals() {
        XCTAssertNil(ParcelValidation.positiveCentimetres("2.5"))
        XCTAssertNil(ParcelValidation.positiveCentimetres("0.5"))
    }

    /// 带单位的输入必须拒绝：单位由组件另行显示，输入框里不该混进去。
    func testPositiveCentimetresRejectsUnitSuffix() {
        XCTAssertNil(ParcelValidation.positiveCentimetres("10cm"))
        XCTAssertNil(ParcelValidation.positiveCentimetres("10 cm"))
    }

    /// 空与纯空格必须拒绝。
    func testPositiveCentimetresRejectsEmptyAndWhitespace() {
        XCTAssertNil(ParcelValidation.positiveCentimetres(""))
        XCTAssertNil(ParcelValidation.positiveCentimetres("   "))
        XCTAssertNil(ParcelValidation.positiveCentimetres("\n"))
    }

    /// 首尾空格包围的合法数字要接受（用户粘贴时常带空格）。
    func testPositiveCentimetresAcceptsSurroundingWhitespace() {
        XCTAssertEqual(ParcelValidation.positiveCentimetres(" 30 "), 30)
    }

    /// 边界：上限通过、上限 +1 拒绝。
    func testDimensionBoundaryIsInclusive() {
        let max = ParcelValidation.dimensionMaxCentimetres
        XCTAssertEqual(ParcelValidation.positiveCentimetres("\(max)"), max)
        XCTAssertNil(ParcelValidation.positiveCentimetres("\(max + 1)"))
        XCTAssertEqual(ParcelValidation.positiveCentimetres("1"), 1, "1cm 是最小合法值")
    }

    /// 重量与尺寸的上限不同，各自独立生效。
    func testWeightBoundaryIsSeparateFromDimension() {
        let maxWeight = ParcelValidation.weightMaxKilograms
        XCTAssertEqual(ParcelValidation.positiveKilograms("\(maxWeight)"), Double(maxWeight), "T956：重量改为正小数解析 → 返回 Double")
        XCTAssertNil(ParcelValidation.positiveKilograms("\(maxWeight + 1)"))
        XCTAssertNil(ParcelValidation.positiveKilograms("0"))
        XCTAssertNil(ParcelValidation.positiveKilograms("-5"))
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 逐字段错误（每条对应一种真实错法）
    // ═══════════════════════════════════════════════════════════════════

    /// 缺项 → `required`，不是 `invalidFormat`。
    ///
    /// 报成「格式错」会让用户去改内容，而真实情况是他什么都没填。
    func testDimensionErrorDistinguishesRequiredFromInvalidFormat() {
        XCTAssertEqual(
            ParcelValidation.dimensionError("", label: "Length")?.code,
            .required,
            "空值必须报 required"
        )
        XCTAssertEqual(
            ParcelValidation.dimensionError("abc", label: "Length")?.code,
            .invalidFormat,
            "非数字必须报 invalidFormat"
        )
        XCTAssertNil(ParcelValidation.dimensionError("30", label: "Length"))
    }

    /// 0 与负数 → `tooShort`（SCREENS 禁止项）。文案里带下限 1。
    func testDimensionErrorRejectsNonPositiveAsTooShort() {
        for raw in ["0", "-1", "-100"] {
            let error = ParcelValidation.dimensionError(raw, label: "Length")
            XCTAssertEqual(error?.code, .tooShort, "[\(raw)] 必须报 tooShort")
            XCTAssertEqual(error?.arguments, ["1"], "必须告诉用户下限是 1")
        }
    }

    /// 超上限 → `tooLong`，文案里带实际上限。
    func testDimensionErrorRejectsOverUpperBound() {
        let over = "\(ParcelValidation.dimensionMaxCentimetres + 1)"
        let error = ParcelValidation.dimensionError(over, label: "Width")
        XCTAssertEqual(error?.code, .tooLong)
        XCTAssertEqual(error?.arguments, ["\(ParcelValidation.dimensionMaxCentimetres)"])
    }

    /// 每个字段的错误里带自己的 label，界面才能把红字落到对应的框下面。
    ///
    /// 三个边长共用一套规则，但 `field` 必须各不相同——否则三条错误会
    /// 全落到第一个框上（`codesByField` 按 field 取值）。
    func testEachDimensionCarriesItsOwnFieldKey() {
        let errors = [
            ParcelValidation.dimensionError("", label: "Length"),
            ParcelValidation.dimensionError("", label: "Width"),
            ParcelValidation.dimensionError("", label: "Height"),
        ].compactMap { $0 }

        XCTAssertEqual(errors.count, 3)
        let fields = Set(errors.map(\.field))
        XCTAssertEqual(fields.count, 3, "三个边长的 field 必须互不相同：\(fields)")
    }

    /// 重量同样区分三种错法。
    func testWeightErrorCodes() {
        XCTAssertEqual(ParcelValidation.weightError("")?.code, .required)
        XCTAssertEqual(ParcelValidation.weightError("  ")?.code, .required)
        XCTAssertEqual(ParcelValidation.weightError("abc")?.code, .invalidFormat)
        XCTAssertEqual(ParcelValidation.weightError("0")?.code, .tooShort)
        // T971：parseDecimal 收紧为十进制字面量 → 负号属格式非法（invalidFormat），而不是 tooShort。
        XCTAssertEqual(ParcelValidation.weightError("-2")?.code, .invalidFormat)
        XCTAssertEqual(
            ParcelValidation.weightError("\(ParcelValidation.weightMaxKilograms + 1)")?.code,
            .tooLong
        )
        XCTAssertNil(ParcelValidation.weightError("5"))
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 整体可用性（决定「下一步」是否禁用）
    // ═══════════════════════════════════════════════════════════════════

    /// 三项齐全且合法 → 可以下一步。
    func testStepValidWhenAllFieldsValid() {
        XCTAssertTrue(
            ParcelValidation.isStepValid(
                dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
                weight: "5"
            )
        )
    }

    /// **类型不参与校验**——SCREENS B1 的 S3 落格只列「重量 ≤ 0、尺寸缺项」两条。
    ///
    /// 这条用例守的是一次真实的修正：第一版把「类型未选」也当阻塞条件，
    /// 但 `AppPicker` 的 selection 非可选、永远有一项选中，于是界面上
    /// 显示「已选 Parcel」而提示说「请先选择包裹类型」——自相矛盾。
    /// 现在签名为两参数，任何想重新加回 kind 参数的人会在这里被挡住。
    func testStepValidityIgnoresKindEntirely() {
        // 尺寸与重量合法 → 可下一步（不给 kind 参数，因为签名里没有）
        XCTAssertTrue(
            ParcelValidation.isStepValid(
                dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
                weight: "5"
            ),
            "尺寸与重量合法就该放行，与类型无关"
        )
    }

    /// 尺寸缺任一项 → 不可下一步（SCREENS B1 明确点名「尺寸缺项」）。
    ///
    /// 三个边长逐个测，避免「只判了第一个」这种写漏。
    func testStepInvalidWhenAnyDimensionMissing() {
        let cases: [(ParcelDimensions, String)] = [
            (ParcelDimensions(length: "", width: "20", height: "10"), "缺长"),
            (ParcelDimensions(length: "30", width: "", height: "10"), "缺宽"),
            (ParcelDimensions(length: "30", width: "20", height: ""), "缺高"),
        ]
        for (dims, reason) in cases {
            XCTAssertFalse(
                ParcelValidation.isStepValid(dimensions: dims, weight: "5"),
                "\(reason)时应不可下一步"
            )
        }
    }

    /// 重量 ≤ 0 → 不可下一步（SCREENS B1 明确点名「重量 ≤ 0」）。
    func testStepInvalidWhenWeightNonPositive() {
        let dims = ParcelDimensions(length: "30", width: "20", height: "10")
        for weight in ["0", "-1", "", "abc"] {
            XCTAssertFalse(
                ParcelValidation.isStepValid(dimensions: dims, weight: weight),
                "重量为 [\(weight)] 时不可下一步"
            )
        }
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 非颜色提示（SCREENS §2.6 Disabled 硬要求）
    // ═══════════════════════════════════════════════════════════════════

    /// 按钮禁用时**必须**能说出原因。
    ///
    /// SCREENS §2.6：「`.disabled(true)` + 必须有非颜色提示（如"请先选择取件地"）」。
    /// 只把按钮变灰等于让用户自己猜，色觉障碍用户甚至看不出变灰了。
    func testBlockerIsNonNilWheneverStepInvalid() {
        let invalidCases: [(ParcelDimensions, String, ParcelStepBlocker)] = [
            (ParcelDimensions(), "", .dimensionsInvalid),
            (ParcelDimensions(length: "30", width: "20", height: "10"), "", .weightInvalid),
        ]

        for (dims, weight, expected) in invalidCases {
            XCTAssertFalse(
                ParcelValidation.isStepValid(dimensions: dims, weight: weight),
                "前提：这组输入应当非法"
            )
            XCTAssertEqual(
                ParcelStepBlocker.first(dimensions: dims, weight: weight),
                expected,
                "非法但又说不出原因 = 用户卡死"
            )
        }
    }

    /// 全部合法时必须**没有** blocker（否则提示与按钮状态互相矛盾）。
    func testBlockerIsNilWhenStepValid() {
        XCTAssertNil(
            ParcelStepBlocker.first(
                dimensions: ParcelDimensions(length: "30", width: "20", height: "10"),
                weight: "5"
            )
        )
    }

    /// blocker 的选取按字段顺序取**第一个**。
    ///
    /// 同时列三条「你还没填完」等于把表单变成一张错误清单，
    /// 用户反而不知道先改哪个。
    func testBlockerReportsFirstProblemInFieldOrder() {
        // 尺寸空 + 重量空 → 必须报尺寸（字段顺序在前的先报）
        XCTAssertEqual(
            ParcelStepBlocker.first(dimensions: ParcelDimensions(), weight: ""),
            .dimensionsInvalid
        )
    }

    /// 每个 blocker 都必须有 L10n key（没有 key 就会显示成 key 本身）。
    func testEveryBlockerHasLocalizationKey() {
        let all: [ParcelStepBlocker] = [.dimensionsInvalid, .weightInvalid]
        for blocker in all {
            XCTAssertFalse(blocker.messageKey.isEmpty)
            XCTAssertEqual(blocker.messageKey, blocker.messageKey.lowercased(),
                           "L10n key 必须全小写点分形态")
        }
        XCTAssertEqual(Set(all.map(\.messageKey)).count, 2, "两条 key 不能重复")
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 尺寸展示形态（SCREENS B1「30 × 20 × 10 cm」）
    // ═══════════════════════════════════════════════════════════════════

    /// 三项合法时拼成 `30 × 20 × 10 cm`。
    func testDimensionsDisplayText() {
        let dims = ParcelDimensions(length: "30", width: "20", height: "10")
        XCTAssertEqual(dims.displayText, "30 × 20 × 10 cm")
    }

    /// 任一项非法时返回 `nil`——**不拿非法值拼一个看起来正常的字符串骗人**。
    func testDimensionsDisplayTextNilWhenAnyPartInvalid() {
        XCTAssertNil(ParcelDimensions(length: "0", width: "20", height: "10").displayText)
        XCTAssertNil(ParcelDimensions(length: "30", width: "abc", height: "10").displayText)
        XCTAssertNil(ParcelDimensions(length: "30", width: "20", height: "").displayText)
    }

    /// `isFilled` 只看非空，不看合法——两个概念不能混。
    func testDimensionsIsFilledIsNotValidity() {
        let filledButInvalid = ParcelDimensions(length: "0", width: "abc", height: " ")
        XCTAssertFalse(filledButInvalid.isFilled, "第三项是空格，不算填了")
        XCTAssertNil(filledButInvalid.parsed)

        let allFilledButZero = ParcelDimensions(length: "0", width: "20", height: "10")
        XCTAssertTrue(allFilledButZero.isFilled, "三项都有内容")
        XCTAssertNil(allFilledButZero.parsed, "但有 0，不合法")
    }

    // ═══════════════════════════════════════════════════════════════════
    // MARK: - 包裹类型
    // ═══════════════════════════════════════════════════════════════════

    /// 四个类型各有一把 L10n key（没有 key 就会显示成 key 本身）。
    func testEveryParcelKindHasLocalizationKey() {
        for kind in ParcelKind.allCases {
            XCTAssertTrue(kind.titleKey.hasPrefix("send.parcel.kind."))
        }
        XCTAssertEqual(
            Set(ParcelKind.allCases.map(\.titleKey)).count,
            ParcelKind.allCases.count,
            "四个类型的 key 不能重复"
        )
        XCTAssertEqual(ParcelKind.allCases.count, 5, "B1 四项 + 其他（T423）")
    }
}
