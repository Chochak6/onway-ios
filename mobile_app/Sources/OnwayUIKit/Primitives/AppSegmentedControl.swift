import SwiftUI

/// 页内分段控制器。
public struct AppSegmentedControl<ID: Hashable & Sendable>: View {

    /// 一个分段。
    public struct Option: Identifiable, Sendable {
        public let id: ID
        public let label: String
        /// 可选前置图标（SF Symbol 名）。`nil` = 只渲染文字 —— 旧调用与旧基线零变化。
        public let icon: String?

        public init(id: ID, label: String, icon: String? = nil) {
            self.id = id
            self.label = label
            self.icon = icon
        }
    }

    private let options: [Option]
    private let selection: ID
    private let onSelect: (ID) -> Void
    private let glass: Bool

    public init(
        options: [Option],
        selection: ID,
        glass: Bool = false,
        onSelect: @escaping (ID) -> Void
    ) {
        self.options = options
        self.selection = selection
        self.glass = glass
        self.onSelect = onSelect
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            glassBody
        } else {
            classicBody
        }
    }

    private var classicBody: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                segmentButton(option)
            }
        }
        .padding(3)
        .background(
            segmentTrackFill
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.text("common.segmentedControl"))
    }

    // MARK: - T858 玻璃分段（additive，仅 glass == true）

    private var glassBody: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                glassSegmentButton(option)
            }
        }
        .padding(4)
        .glassSurface(.glass, radius: AppRadius.capsule)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.text("common.segmentedControl"))
    }

    @ViewBuilder
    private func glassSegmentButton(_ option: Option) -> some View {
        let isSelected = option.id == selection
        Button {
            guard !isSelected else { return }
            onSelect(option.id)
        } label: {
            HStack(spacing: AppSpacing.xs) {
                if let icon = option.icon {
                    AppGlassGlyph(symbol: icon, size: 16, weight: .medium)
                        .accessibilityHidden(true)
                }
                Text(option.label)
                    .appGlassType(.t15)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? AppGlassColor.ink : AppGlassColor.ink2)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(AppGlassLevel.glassStrong.fill)
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(AppGlassColor.glassBorder,
                                              lineWidth: AppGlassControlMetrics.hairline)
                        }
                        .shadow(color: AppGlassLevel.glassStrong.shadowColor,
                                radius: 6, x: 0, y: 2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var selectedIndex: Int {
        options.firstIndex { $0.id == selection } ?? 0
    }

    @ViewBuilder
    private var segmentTrackFill: some View {
        ZStack {
            Capsule(style: .continuous).fill(AppColor.surface)
            Capsule(style: .continuous).fill(AppColor.segmentTrack)
        }
    }

    @ViewBuilder
    private func segmentButton(_ option: Option) -> some View {
        let isSelected = option.id == selection
        Button {
            guard !isSelected else { return }
            onSelect(option.id)
        } label: {
            HStack(spacing: AppSpacing.xs) {
                if let icon = option.icon {
                    Image(systemName: icon)
                        .font(AppFont.caption)
                        .accessibilityHidden(true)
                }
                Text(option.label)
                    .font(AppFont.caption.weight(isSelected ? .medium : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? AppColor.textPrimary : AppColor.textSecondary)
            .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.xs)
                .background(
                    Group {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(AppColor.surface)
                                .overlay {
                                    Capsule(style: .continuous)
                                        .stroke(AppColor.hairline, lineWidth: 0.5)
                                }
                        } else {
                            segmentTrackFill
                        }
                    }
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

// MARK: - 可单测的纯逻辑

extension AppSegmentedControl {

    /// 选项数量是否在允许区间（1...4）。
    public static func isValidOptionCount(_ count: Int) -> Bool {
        count >= 1 && count <= 4
    }

    /// 给定当前选中，应高亮第几段（0 基）。
    public static func index<ID: Hashable>(of selection: ID, in ids: [ID]) -> Int {
        ids.firstIndex(of: selection) ?? 0
    }
}
