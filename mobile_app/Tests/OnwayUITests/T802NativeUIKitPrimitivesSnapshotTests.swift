import XCTest
import SwiftUI
import OnwayUIKit
import OnwaySnapshotSupport

/// T802（原生化重塑 ③）—— 5 个下沉到 OnwayUIKit 的原生基座原语的像素基线。
///
/// G-16：每个 `public struct X: View` 至少 2 张基线（默认态 + 深色态）。
/// 这 5 个原语此前是页面层的 private 组件（`AmountStepButton` / `SendParcelNoteSheet` /
/// `HomeContactSheet` / `LocationBanner` / `AddressSearchPanel`），从未有过自己的基线；
/// 下沉为共享原语后必须补上，否则「改了 UIKit 原语、没人发现」是真实风险。
///
/// 基线名避开 `AppSearchPanel_*`：它的内部是原生 TextField（经 `AppTextField.bareInput`）+ 系统列表，
/// 离屏渲染能否出真容需实测后再定名（见 `testSearchPanel` 的跳过说明）。
final class T802NativeUIKitPrimitivesSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    // MARK: - AppIconButton（原 AmountStepButton，44pt 描边圆钮）

    @MainActor
    func testIconButtonDefault() throws {
        try SnapshotHarness.assert(
            stage(HStack(spacing: AppSpacing.sm) {
                AppIconButton(symbol: "minus", accessibilityLabel: "Decrease") {}
                AppIconButton(symbol: "plus", accessibilityLabel: "Increase") {}
            }),
            name: "AppIconButton_default",
            size: CGSize(width: width, height: 90)
        )
    }

    @MainActor
    func testIconButtonDark() throws {
        try SnapshotHarness.assert(
            stage(HStack(spacing: AppSpacing.sm) {
                AppIconButton(symbol: "minus", accessibilityLabel: "Decrease") {}
                AppIconButton(symbol: "plus", accessibilityLabel: "Increase") {}
            }),
            name: "AppIconButton_default_dark",
            size: CGSize(width: width, height: 90),
            scheme: .dark
        )
    }

    // MARK: - AppNoteSheet（原 SendParcelNoteSheet，备注弹层内容）

    private func noteCopy() -> AppNoteSheetCopy {
        AppNoteSheetCopy(
            subtitle: "Anything the person carrying your parcel should know.",
            fieldLabel: "Note",
            placeholder: "Add a note (optional)",
            tooLongText: "Note is too long (500 characters max).",
            saveTitle: "Save",
            cancelTitle: "Cancel"
        )
    }

    @MainActor
    func testNoteSheetDefault() throws {
        try SnapshotHarness.assert(
            stage(AppNoteSheet(
                copy: noteCopy(),
                note: .constant("Handle with care — glass inside"),
                onSave: {},
                onCancel: {}
            )),
            name: "AppNoteSheet_default",
            size: CGSize(width: width, height: 360)
        )
    }

    @MainActor
    func testNoteSheetDark() throws {
        try SnapshotHarness.assert(
            stage(AppNoteSheet(
                copy: noteCopy(),
                note: .constant("Handle with care — glass inside"),
                onSave: {},
                onCancel: {}
            )),
            name: "AppNoteSheet_default_dark",
            size: CGSize(width: width, height: 360),
            scheme: .dark
        )
    }

    // MARK: - AppContactSheet（原 HomeContactSheet，联系人弹层内容）

    private func contactCopy() -> AppContactSheetCopy {
        AppContactSheetCopy(
            subtitle: "Who should we contact for this address?",
            nameLabel: "Full name",
            namePlaceholder: "",
            phoneLabel: "Phone number",
            phonePlaceholder: "+60 12-345 6789",
            saveTitle: "Save"
        )
    }

    @MainActor
    func testContactSheetDefault() throws {
        try SnapshotHarness.assert(
            stage(AppContactSheet(
                copy: contactCopy(),
                initialName: "Amir Rahman",
                initialPhone: "+60 12-987 6543",
                onSave: { _, _ in }
            )),
            name: "AppContactSheet_default",
            size: CGSize(width: width, height: 360)
        )
    }

    @MainActor
    func testContactSheetDark() throws {
        try SnapshotHarness.assert(
            stage(AppContactSheet(
                copy: contactCopy(),
                initialName: "Amir Rahman",
                initialPhone: "+60 12-987 6543",
                onSave: { _, _ in }
            )),
            name: "AppContactSheet_default_dark",
            size: CGSize(width: width, height: 360),
            scheme: .dark
        )
    }

    // MARK: - AppBanner（原 LocationBanner，提示横幅）

    private func deniedBanner() -> AppBannerModel {
        AppBannerModel(
            symbol: AppIcon.Field.warning,
            message: "Location access is off. Turn it on in Settings to use your current location.",
            tint: AppColor.danger,
            actionTitle: "Open Settings",
            onAction: {}
        )
    }

    @MainActor
    func testBannerDefault() throws {
        try SnapshotHarness.assert(
            stage(AppBanner(model: deniedBanner())),
            name: "AppBanner_default",
            size: CGSize(width: width, height: 140)
        )
    }

    @MainActor
    func testBannerDark() throws {
        try SnapshotHarness.assert(
            stage(AppBanner(model: deniedBanner())),
            name: "AppBanner_default_dark",
            size: CGSize(width: width, height: 140),
            scheme: .dark
        )
    }

    // MARK: - AppSearchPanel（原 AddressSearchPanel，地址搜索面板）

    private func searchCopy() -> AppSearchPanelCopy {
        AppSearchPanelCopy(
            title: "Pickup address",
            placeholder: "Search address",
            hint: "Type to search for an address",
            searching: "Searching…",
            noResult: "No matching place",
            failed: "Search failed",
            retry: "Retry",
            useTypedPrefix: "Use what you typed",
            close: "Close"
        )
    }

    /// 只拍 `idle` 态（未输入时的引导句）：它是纯文本渲染，离屏可拍。
    /// `results` 态是 `ScrollView` 里的列表 —— ImageRenderer 不布局 scroll content，
    /// 拍出来只有背景，所以不在这里挂假基线（那等于「改了也绿」）。
    @MainActor
    func testSearchPanelDefault() throws {
        try SnapshotHarness.assert(
            stage(AppSearchPanel(
                copy: searchCopy(),
                initialQuery: "",
                onPick: { _ in },
                onCancel: {}
            )),
            name: "AppSearchPanel_default",
            size: CGSize(width: width, height: 260)
        )
    }

    @MainActor
    func testSearchPanelDark() throws {
        try SnapshotHarness.assert(
            stage(AppSearchPanel(
                copy: searchCopy(),
                initialQuery: "",
                onPick: { _ in },
                onCancel: {}
            )),
            name: "AppSearchPanel_default_dark",
            size: CGSize(width: width, height: 260),
            scheme: .dark
        )
    }
}
