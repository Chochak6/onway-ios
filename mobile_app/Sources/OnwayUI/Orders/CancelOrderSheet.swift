
import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 取消原因

/// 取消原因。预设选项，不是自由文本。
public enum CancelOrderReason: String, CaseIterable, Hashable, Sendable {

    case planChanged
    case waiting
    case wrongDetails
    case other

    /// 文案 key。用 `switch` 而不是字符串拼接：拼错的 key 会原样显示在界面上。
    public var titleKey: String {
        switch self {
        case .planChanged:  return "order.cancel.reason.planChanged"
        case .waiting:      return "order.cancel.reason.waiting"
        case .wrongDetails: return "order.cancel.reason.wrongDetails"
        case .other:        return "order.cancel.reason.other"
        }
    }

    public var title: String { L10n.text(titleKey) }

    /// 默认选中项。产品意图是「不给原因也能走」，所以默认落在最常见的那条。
    public static let `default`: CancelOrderReason = .planChanged
}

// MARK: - 文案（唯一来源）

/// B10 全部可见文案。
public enum CancelOrderCopy {

    public static var title: String { L10n.text("order.cancel.title") }

    /// 订单摘要：`GP-2614 · Small parcel`。
    public static func summary(orderId: String, cargo: String) -> String {
        L10n.text("order.cancel.summary", [orderId, cargo])
    }

    /// 只在**已接单**时出现：承运方已经在路上，取消会让他白跑。
    public static var noteAccepted: String { L10n.text("order.cancel.note.accepted") }

    /// 不可逆说明。
    public static var noteIrreversible: String { L10n.text("order.cancel.note.irreversible") }

    public static var warning: String { L10n.text("order.cancel.warning") }

    public static var reasonLabel: String { L10n.text("order.cancel.reason.label") }

    public static var confirm: String { L10n.text("order.cancel.confirm") }
    public static var keep: String { L10n.text("order.cancel.keep") }

    public static var allStrings: [String] {
        [
            title,
            summary(orderId: "GP-0", cargo: "Parcel"),
            noteAccepted,
            noteIrreversible,
            warning,
            reasonLabel,
            confirm,
            keep,
        ] + CancelOrderReason.allCases.map(\.title)
    }
}

// MARK: - 内容层

/// B10 的视觉内容。**无状态**（选择项与回调都由外部给），可以离屏渲染拍基线。
public struct CancelOrderContent: View {

    private let orderId: String
    private let cargoName: String
    private let status: OrderStatus
    @Binding private var reason: CancelOrderReason
    private let onConfirm: (CancelOrderReason) -> Void
    private let onKeep: () -> Void

    public init(
        orderId: String,
        cargoName: String,
        status: OrderStatus,
        reason: Binding<CancelOrderReason>,
        onConfirm: @escaping (CancelOrderReason) -> Void = { _ in },
        onKeep: @escaping () -> Void = {}
    ) {
        self.orderId = orderId
        self.cargoName = cargoName
        self.status = status
        self._reason = reason
        self.onConfirm = onConfirm
        self.onKeep = onKeep
    }

    public var body: some View {
        // T863：玻璃 sheet medium 一屏内要容纳标题+说明+4 行单选+两按钮 → 块间距压到 sm。
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(CancelOrderCopy.summary(orderId: orderId, cargo: cargoName))
                .font(AppFont.subheadline)
                .foregroundStyle(AppGlassColor.ink2)
                .lineLimit(1)

            consequenceSection
            reasonSection
            actionSection
        }
    }

    // MARK: 后果说明

    private var consequenceSection: some View {
        Text(consequenceText)
            .font(AppFont.caption)
            .foregroundStyle(AppGlassColor.ink2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var consequenceText: String {
        var parts: [String] = []
        if status == .accepted {
            parts.append(CancelOrderCopy.noteAccepted)
        }
        parts.append(CancelOrderCopy.noteIrreversible)
        parts.append(CancelOrderCopy.warning)
        return parts.joined(separator: " ")
    }

    // MARK: 原因

    private var reasonSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(CancelOrderCopy.reasonLabel)
                .font(AppFont.subheadline)
                .foregroundStyle(AppGlassColor.ink2)

            ForEach(CancelOrderReason.allCases, id: \.self) { option in
                reasonRow(option)
            }
        }
    }

    private func reasonRow(_ option: CancelOrderReason) -> some View {
        let isSelected = reason == option
        // T863：裸 Button 下沉为 UIKit 的 AppPlainButton（原生 Button + .plain），
        // 同 T802/T804 口径；不再需要 G-14 白名单豁免。
        return AppPlainButton(action: { reason = option }) {
            AppListRow(
                symbol: AppIcon.Field.info,
                title: option.title,
                value: isSelected ? "" : nil,
                valueSymbol: isSelected ? AppIcon.Field.confirm : nil,
                tint: isSelected ? AppGlassColor.teal : AppGlassColor.ink2,
                announcesAsButton: true
            )
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: 操作

    private var actionSection: some View {
        VStack(spacing: AppSpacing.sm) {
            AppButton(CancelOrderCopy.confirm, style: .danger, glass: true) {
                onConfirm(reason)
            }

            AppButton(CancelOrderCopy.keep, style: .text, glass: true) {
                onKeep()
            }
        }
    }
}

// MARK: - 外壳（挂在调用方视图上的抽屉）

private struct CancelOrderSheetModifier: ViewModifier {

    @Binding var isPresented: Bool

    let orderId: String
    let cargoName: String
    let status: OrderStatus
    let onConfirm: (CancelOrderReason) -> Void
    let onKeep: () -> Void

    @State private var reason: CancelOrderReason = .default

    func body(content: Content) -> some View {
        content.appSheet(
            isPresented: $isPresented,
            config: AppSheetConfig(
                title: CancelOrderCopy.title,
                detents: [.medium, .large],
                // T863：玻璃 sheet（顶部 36 圆角，系统 drag indicator 由原生 sheet 提供）。
                glass: true
            ),
            onClose: {
                onKeep()
            }
        ) {
            CancelOrderContent(
                orderId: orderId,
                cargoName: cargoName,
                status: status,
                reason: $reason,
                onConfirm: { selected in
                    onConfirm(selected)
                    isPresented = false
                },
                onKeep: {
                    onKeep()
                    isPresented = false
                }
            )
        }
    }
}

extension View {

    /// 挂上 B10 取消确认抽屉。
    public func cancelOrderSheet(
        isPresented: Binding<Bool>,
        orderId: String,
        cargoName: String,
        status: OrderStatus,
        onConfirm: @escaping (CancelOrderReason) -> Void = { _ in },
        onKeep: @escaping () -> Void = {}
    ) -> some View {
        modifier(
            CancelOrderSheetModifier(
                isPresented: isPresented,
                orderId: orderId,
                cargoName: cargoName,
                status: status,
                onConfirm: onConfirm,
                onKeep: onKeep
            )
        )
    }
}

// MARK: - Previews

#Preview("B10 · 待接单") {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            CancelOrderContent(
                orderId: "GP-2603",
                cargoName: "Small parcel",
                status: .pending,
                reason: .constant(.planChanged)
            )
            .padding(AppSpacing.pageHorizontal)
        }
}

#Preview("B10 · 已接单（多一句承运方在路上）") {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            CancelOrderContent(
                orderId: "GP-2609",
                cargoName: "Documents",
                status: .accepted,
                reason: .constant(.planChanged)
            )
            .padding(AppSpacing.pageHorizontal)
        }
}
