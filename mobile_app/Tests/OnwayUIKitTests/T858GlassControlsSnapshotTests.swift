import XCTest
import SwiftUI
import OnwayDomain
import OnwayUIKit
import OnwaySnapshotSupport

/// T858 · 玻璃重设计 ② 表单类控件：每个 glass 变体的 default + dark 基线。
///
/// 视图都在 `AppGlassCanvas` 上拍（新设计的光斑画布），与组件板 01/02/03/04/05/12/13
/// 同一语境。每个组件一个 board（含关键态），light / dark 成对：
///   AppButton · AppPlainButton · AppIconButton · AppTextField · AppSegmentedControl
///   AppToggle · AppDatePicker · AppChoiceGrid · AppStepper · AppParcelOptions
///   AppPicker · StatusChip · ServiceTypeBadge
final class T858GlassControlsSnapshotTests: XCTestCase {

    private let width: CGFloat = 393

    private func fixedDate(hour: Int = 15, minute: Int = 0) -> Date {
        var c = DateComponents()
        c.year = 2026; c.month = 12; c.day = 12
        c.hour = hour; c.minute = minute
        c.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSince1970: 0)
    }

    @MainActor
    private func assertPair<V: View>(
        _ view: V,
        name: String,
        height: CGFloat
    ) throws {
        let base = ZStack {
            AppGlassCanvas()
            view
                .padding(AppSpacing.pageHorizontal)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        try SnapshotHarness.assert(base, name: "\(name)", size: CGSize(width: width, height: height))
        try SnapshotHarness.assert(base, name: "\(name)_dark", size: CGSize(width: width, height: height), scheme: .dark)
    }

    // MARK: - 01 Buttons（AppButton + AppIconButton）

    @MainActor
    func testGlassButtonsBoard() throws {
        let board = VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(spacing: AppSpacing.md) {
                AppButton("Next", glass: true) {}
                AppButton("Next", isEnabled: false, glass: true) {}
            }
            HStack(spacing: AppSpacing.md) {
                AppButton("Cancel", style: .secondary, glass: true) {}
                AppButton("Edit", style: .tinted, glass: true) {}
            }
            HStack(spacing: AppSpacing.md) {
                AppButton("Cancel order", style: .danger, glass: true) {}
                AppButton("Submit", style: .primary, glass: true) {}
            }
            HStack(spacing: AppSpacing.md) {
                AppButton("Learn more", style: .text, glass: true) {}
                AppButton("Change route", style: .text, isEnabled: false, glass: true) {}
                AppButton("Sign out", style: .destructive, glass: true) {}
            }
            HStack(spacing: AppSpacing.md) {
                AppIconButton(glyph: .chevronLeft, accessibilityLabel: "Back") {}
                AppIconButton(glyph: .map, accessibilityLabel: "Map") {}
                AppIconButton(glyph: .chevronLeft, accessibilityLabel: "Back disabled") {}
                    .disabled(true)
                AppIconButton(glyph: .message, accessibilityLabel: "Message") {}
            }
        }
        try assertPair(board, name: "AppButton_glass_board", height: 380)
    }

    // MARK: - AppPlainButton

    @MainActor
    func testGlassPlainButton() throws {
        let board = AppPlainButton(action: {}, glassLevel: .glass) {
            HStack(spacing: AppSpacing.md) {
                AppGlyphView(.truck, size: 22)
                    .foregroundStyle(AppGlassColor.teal)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Plain glass row")
                        .appGlassType(.t17)
                        .foregroundStyle(AppGlassColor.ink)
                    Text("AppPlainButton + glassSurface(.glass)")
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                }
                Spacer(minLength: AppSpacing.sm)
                AppGlyphView(.chevronRight, size: 16)
                    .foregroundStyle(AppGlassColor.ink3)
            }
            .padding(AppSpacing.cardPadding)
        }
        try assertPair(board, name: "AppPlainButton_glass_default", height: 150)
    }

    // MARK: - 02 Text fields

    @MainActor
    func testGlassTextFieldBoard() throws {
        let board = VStack(alignment: .leading, spacing: AppSpacing.md) {
            AppTextField(label: "Place name", text: .constant(""), placeholder: "Enter pickup point", glass: true)
            AppTextField(label: "Phone number", text: .constant("+60 12-345 6789"), glass: true)
            AppTextField(
                label: "Weight (kg)",
                text: .constant("0"),
                glass: true,
                errorMessage: "Capacity must be greater than 0"
            )
            AppTextField(label: "Plate number", text: .constant(""), isEnabled: false, placeholder: "—", glass: true)
        }
        try assertPair(board, name: "AppTextField_glass_default", height: 460)
    }

    // MARK: - 03 Segmented

    @MainActor
    func testGlassSegmentedBoard() throws {
        let board = VStack(alignment: .leading, spacing: AppSpacing.md) {
            AppSegmentedControl(
                options: [.init(id: "send", label: "Send", icon: "shippingbox"),
                          .init(id: "carry", label: "Carry", icon: "box.truck")],
                selection: "send", glass: true, onSelect: { _ in }
            )
            AppSegmentedControl(
                options: [.init(id: "exact", label: "Departure appointment"),
                          .init(id: "window", label: "Departure window")],
                selection: "window", glass: true, onSelect: { _ in }
            )
            AppSegmentedControl(
                options: [.init(id: "car", label: "Car"),
                          .init(id: "walk", label: "Walk"),
                          .init(id: "bike", label: "Bike")],
                selection: "car", glass: true, onSelect: { _ in }
            )
        }
        try assertPair(board, name: "AppSegmentedControl_glass_default", height: 210)
    }

    // MARK: - 04 Chips（AppChoiceGrid · StatusChip · ServiceTypeBadge）

    @MainActor
    func testGlassChipsBoard() throws {
        let tiles: [AppChoiceTile<String>] = [
            .init(value: "documents", symbol: "doc.text", label: "Documents"),
            .init(value: "parcel", symbol: "cube.box", label: "Parcel"),
            .init(value: "box", symbol: "shippingbox", label: "Box"),
            .init(value: "fragile", symbol: "exclamationmark.triangle", label: "Fragile"),
        ]
        let board = VStack(alignment: .leading, spacing: AppSpacing.md) {
            AppChoiceGrid(tiles: tiles, selection: .constant("parcel"), glass: true)
            HStack(spacing: AppSpacing.sm) {
                StatusChip(status: .pending, glass: true)
                StatusChip(status: .accepted, glass: true)
                StatusChip(status: .pickedUp, glass: true)
            }
            HStack(spacing: AppSpacing.sm) {
                StatusChip(status: .inTransit, glass: true)
                StatusChip(status: .delivered, glass: true)
                StatusChip(status: .cancelled, glass: true)
            }
            HStack(spacing: AppSpacing.sm) {
                ServiceTypeBadge(.express, glass: true)
                ServiceTypeBadge(.sameDay, glass: true)
                ServiceTypeBadge(.priority, glass: true)
            }
        }
        try assertPair(board, name: "AppChoiceGrid_glass_default", height: 270)
    }

    @MainActor
    func testGlassStatusChipBoard() throws {
        let board = VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(spacing: AppSpacing.sm) {
                StatusChip(status: .pending, glass: true)
                StatusChip(status: .accepted, glass: true)
                StatusChip(status: .pickedUp, glass: true)
            }
            HStack(spacing: AppSpacing.sm) {
                StatusChip(status: .inTransit, glass: true)
                StatusChip(status: .delivered, glass: true)
                StatusChip(status: .cancelled, glass: true)
            }
        }
        try assertPair(board, name: "StatusChip_glass_default", height: 140)
    }

    @MainActor
    func testGlassServiceTypeBadgeBoard() throws {
        let board = VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                ServiceTypeBadge(.express, glass: true)
                ServiceTypeBadge(.sameDay, glass: true)
                ServiceTypeBadge(.scheduled, glass: true)
            }
            HStack(spacing: AppSpacing.sm) {
                ServiceTypeBadge(.openBid, glass: true)
                ServiceTypeBadge(.priority, glass: true)
            }
        }
        try assertPair(board, name: "ServiceTypeBadge_glass_default", height: 130)
    }

    // MARK: - 05 Stepper / ParcelOptions

    @MainActor
    func testGlassStepperBoard() throws {
        let quantity = AppStepper(
            valueText: "1",
            decreaseLabel: "Decrease quantity",
            increaseLabel: "Increase quantity",
            glass: true,
            onDecrease: {},
            onIncrease: {}
        )
        .appGlassType(.t17)
        .padding(AppGlassControlMetrics.stepperPadding)
        .glassSurface(.glassStrong, radius: AppRadius.capsule)

        let amount = AppStepper(
            valueText: "RM 20",
            decreaseLabel: "Decrease amount",
            increaseLabel: "Increase amount",
            glass: true,
            onDecrease: {},
            onIncrease: {}
        )
        .appGlassType(.t22)

        let board = VStack(alignment: .leading, spacing: AppSpacing.lg) {
            HStack(spacing: AppSpacing.md) {
                Text("Quantity").appGlassType(.t17).foregroundStyle(AppGlassColor.ink)
                quantity
            }
            AppGlassCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Recommended amount").appGlassType(.t13).foregroundStyle(AppGlassColor.teal)
                        amount
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        try assertPair(board, name: "AppStepper_glass_default", height: 200)
    }

    @MainActor
    func testGlassParcelOptionsBoard() throws {
        let board = AppParcelOptions(
            preset: .constant(.medium),
            lengthText: .constant(""),
            widthText: .constant(""),
            heightText: .constant(""),
            weightText: .constant("3"),
            kindRaw: .constant("parcel"),
            otherName: .constant(""),
            quantity: .constant(2),
            glass: true
        )
        try assertPair(board, name: "AppParcelOptions_glass_default", height: 620)
    }

    // MARK: - 12 Date picker

    @MainActor
    func testGlassDatePickerBoard() throws {
        let board = VStack(alignment: .leading, spacing: AppSpacing.md) {
            AppDatePicker(
                label: "Date",
                selection: .constant(fixedDate()),
                mode: .dateTime,
                glass: true
            )
            AppDatePicker(
                label: "Expected pickup time",
                selection: .constant(fixedDate(hour: 14, minute: 30)),
                errorMessage: "Time cannot be earlier than now",
                glass: true
            )
        }
        try assertPair(board, name: "AppDatePicker_glass_default", height: 300)
    }

    // MARK: - 13 Toggle

    @MainActor
    func testGlassToggleBoard() throws {
        let board = AppGlassCard {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                AppToggle(label: "No restrictions", isOn: .constant(true), glass: true)
                AppToggle(label: "Cold chain", isOn: .constant(false), glass: true)
                AppToggle(label: "No fragile goods", isOn: .constant(true), isEnabled: false, glass: true)
                AppToggle(label: "Small cargo", isOn: .constant(false), isEnabled: false, glass: true)
            }
        }
        try assertPair(board, name: "AppToggle_glass_default", height: 300)
    }

    // MARK: - AppPicker

    @MainActor
    func testGlassPickerBoard() throws {
        let board = VStack(alignment: .leading, spacing: AppSpacing.md) {
            AppPicker(
                label: "Transport mode",
                selection: .constant("car"),
                options: [.init("car", label: "Car"), .init("van", label: "Van"), .init("bike", label: "Bike")],
                glass: true
            )
            AppPicker(
                label: "Weight (kg)",
                selection: .constant("0"),
                options: [.init("1", label: "1 kg"), .init("3", label: "3 kg")],
                errorMessage: "Capacity must be greater than 0",
                glass: true
            )
        }
        try assertPair(board, name: "AppPicker_glass_default", height: 220)
    }
}
