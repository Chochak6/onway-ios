import XCTest
import SwiftUI
@testable import OnwayUI
import OnwayUIKit
import OnwaySnapshotSupport

/// T763：三张选择 sheet 的像素基线（Size / Item type / Weight）。
///
/// sheet 本体是 `AppInsetGroupedSection` 单选行（checkmark）+ 展开输入 + 两个
/// AppButton（Save / Cancel）。**不是**系统 `List` / `Picker`（ImageRenderer 黄条）。
///
/// 这些 sheet 是 `internal` 的（G-16 只强制 `public struct`），但它们是 T763 的
/// 全部新 UI 逻辑所在 —— 给默认态 + 各自的展开态各留一张基线，防单选行/展开字段漂移。
final class SendParcelSheetSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    // MARK: - Size sheet

    @MainActor
    func testSizeSheetDefault() throws {
        try SnapshotHarness.assert(
            stage(SendParcelSizeSheet(
                initialPreset: nil,
                initialDimensions: ParcelDimensions(),
                onDone: { _, _ in }, onCancel: {}
            )),
            name: "SendParcelSizeSheet_default",
            size: CGSize(width: width, height: 420)
        )
    }

    /// XL 选中态：行打勾 + 三格自定义三维（含 cm 后缀）展开。
    @MainActor
    func testSizeSheetXL() throws {
        try SnapshotHarness.assert(
            stage(SendParcelSizeSheet(
                initialPreset: .extraLarge,
                initialDimensions: ParcelDimensions(length: "120", width: "80", height: "60"),
                onDone: { _, _ in }, onCancel: {}
            )),
            name: "SendParcelSizeSheet_xl",
            size: CGSize(width: width, height: 500)
        )
    }

    @MainActor
    func testSizeSheetXLDark() throws {
        try SnapshotHarness.assert(
            stage(SendParcelSizeSheet(
                initialPreset: .extraLarge,
                initialDimensions: ParcelDimensions(length: "120", width: "80", height: "60"),
                onDone: { _, _ in }, onCancel: {}
            )),
            name: "SendParcelSizeSheet_xl_dark",
            size: CGSize(width: width, height: 500),
            scheme: .dark
        )
    }

    // MARK: - Item type sheet

    @MainActor
    func testItemTypeSheetDefault() throws {
        try SnapshotHarness.assert(
            stage(SendParcelItemTypeSheet(
                initialKind: .parcel, initialName: "",
                onDone: { _, _ in }, onCancel: {}
            )),
            name: "SendParcelItemTypeSheet_default",
            size: CGSize(width: width, height: 420)
        )
    }

    /// 选中 Other：同 sheet 内展开品名输入（AppTextField）。
    @MainActor
    func testItemTypeSheetOther() throws {
        try SnapshotHarness.assert(
            stage(SendParcelItemTypeSheet(
                initialKind: .other, initialName: "Furniture",
                onDone: { _, _ in }, onCancel: {}
            )),
            name: "SendParcelItemTypeSheet_other",
            size: CGSize(width: width, height: 520)
        )
    }

    @MainActor
    func testItemTypeSheetOtherDark() throws {
        try SnapshotHarness.assert(
            stage(SendParcelItemTypeSheet(
                initialKind: .other, initialName: "Furniture",
                onDone: { _, _ in }, onCancel: {}
            )),
            name: "SendParcelItemTypeSheet_other_dark",
            size: CGSize(width: width, height: 520),
            scheme: .dark
        )
    }

    // MARK: - Weight sheet

    /// 预设档选中（3 kg 打勾）。
    @MainActor
    func testWeightSheetPreset() throws {
        try SnapshotHarness.assert(
            stage(SendParcelWeightSheet(
                initialWeight: "3", initialPreset: .three,
                onDone: { _, _ in }, onCancel: {}
            )),
            name: "SendParcelWeightSheet_preset",
            size: CGSize(width: width, height: 460)
        )
    }

    /// Custom 选中：展开数值输入 + kg 后缀 + 帮助句。
    @MainActor
    func testWeightSheetCustom() throws {
        try SnapshotHarness.assert(
            stage(SendParcelWeightSheet(
                initialWeight: "7", initialPreset: nil,
                onDone: { _, _ in }, onCancel: {}
            )),
            name: "SendParcelWeightSheet_custom",
            size: CGSize(width: width, height: 540)
        )
    }

    @MainActor
    func testWeightSheetCustomDark() throws {
        try SnapshotHarness.assert(
            stage(SendParcelWeightSheet(
                initialWeight: "7", initialPreset: nil,
                onDone: { _, _ in }, onCancel: {}
            )),
            name: "SendParcelWeightSheet_custom_dark",
            size: CGSize(width: width, height: 540),
            scheme: .dark
        )
    }
}
