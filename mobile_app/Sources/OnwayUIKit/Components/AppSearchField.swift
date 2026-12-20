import SwiftUI

/// 搜索输入框各阶段的文案。
public struct AppSearchFieldCopy: Equatable, Sendable {

    /// 还没输入时的占位文字。
    public var placeholder: String
    /// 正在搜索。
    public var searching: String
    /// 查完了确实没有匹配。
    public var noResult: String
    /// 搜索服务失败。
    public var failed: String
    /// 失败时的重试按钮。
    public var retry: String
    /// 清空按钮的无障碍标签。
    public var clear: String
    /// 玻璃皮肤下清空按钮的**可见**文字（如「清除」）。nil = 回退 `clear`（旧值多为无障碍短语）。
    public var clearTitle: String?

    public init(
        placeholder: String,
        searching: String,
        noResult: String,
        failed: String,
        retry: String,
        clear: String,
        clearTitle: String? = nil
    ) {
        self.placeholder = placeholder
        self.searching = searching
        self.noResult = noResult
        self.failed = failed
        self.retry = retry
        self.clear = clear
        self.clearTitle = clearTitle
    }
}

/// 搜索框皮肤（T870 additive）。
public enum AppSearchFieldStyle: Sendable {
    /// 旧默认：segmentedTrack 胶囊输入 + 原有下拉列表（既有像素不变）。
    case standard
    /// 玻璃：glass 卡（28 圆角）+ `AppGlyphView` 放大镜 + t15 输入 + 文字清除；列表走玻璃结果卡。
    case glass
}

/// 建议列表的状态。与 `AddressSearchModel.Phase` 同构，但**不复用那个类型** ——
public enum AppSearchStatus: Equatable, Sendable {
    /// 还没输入（或已清空）。不展开列表。
    case idle
    /// 正在等建议。
    case searching
    /// 有建议可点。
    case results
    /// 查完了，确实没有。
    case noResult
    /// 服务失败。
    case failed
}

/// 就地输入的搜索框：输入框 + 向下展开的建议列表。
public struct AppSearchField: View {

    @Binding private var text: String
    private let results: [String]
    private let details: [String]
    private let status: AppSearchStatus
    private let copy: AppSearchFieldCopy
    private let onSelect: (Int) -> Void
    private let onClear: () -> Void
    private let onRetry: () -> Void
    private let isFocused: Binding<Bool>?
    private let style: AppSearchFieldStyle
    /// T1013：玻璃态建议列表的高度上限。默认 280（既有行为不变）；传 `nil` = 交给外层布局决定（可占满可用高度、内部滚动）。
    private let maxListHeight: CGFloat?

    public init(
        text: Binding<String>,
        results: [String] = [],
        details: [String] = [],
        status: AppSearchStatus = .idle,
        copy: AppSearchFieldCopy,
        onSelect: @escaping (Int) -> Void = { _ in },
        onClear: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {},
        isFocused: Binding<Bool>? = nil,
        style: AppSearchFieldStyle = .standard,
        maxListHeight: CGFloat? = 280
    ) {
        self.isFocused = isFocused
        self.style = style
        self.maxListHeight = maxListHeight
        self._text = text
        self.results = results
        self.details = details
        self.status = status
        self.copy = copy
        self.onSelect = onSelect
        self.onClear = onClear
        self.onRetry = onRetry
    }

    public var body: some View {
        switch style {
        case .standard:
            standardBody
        case .glass:
            glassBody
        }
    }

    // MARK: 旧默认（T870 未改一个修饰器：旧快照逐像素不变）

    private var standardBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            field

            if showsList {
                list
                    .background(AppColor.background)
                    .clipShape(RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous)
                            .stroke(AppColor.outline, lineWidth: 1)
                    }
                    .padding(.top, AppSpacing.xs)
                    .frame(maxHeight: 280)
                    .transition(.opacity)
            }
        }
    }

    // MARK: 玻璃（T870 新增；15-search「搜索框 AppSearchField」）

    private var glassBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            glassField

            if showsList {
                // T999：只给列表限高并让它自己滚动。原写法把 `maxHeight: 280` 直接加在
                // `AppGlassSearchResultsCard`（非滚动 VStack）上 → 卡片按 280 布局、内容溢出
                // 卡片外，画到下面「在地图上选点」行与搜索框上（深色 + 多候选时最明显）。
                ScrollView {
                    glassList
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: maxListHeight)
                .padding(.top, AppSpacing.sm)
                .transition(.opacity)
            }
        }
    }

    private var glassField: some View {
        GlassSearchInputRow(
            text: $text,
            placeholder: copy.placeholder,
            clearTitle: copy.clearTitle ?? copy.clear,
            clearAccessibilityLabel: copy.clear,
            externalFocus: isFocused,
            onClear: onClear
        )
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSearchFieldGlassMetrics.verticalPadding)
        .glassSurface(.glass, radius: AppGlassRadius.card)
        .accessibilityLabel(copy.placeholder)
    }

    @ViewBuilder
    private var glassList: some View {
        if !results.isEmpty {
            AppGlassSearchResultsCard(
                items: results.enumerated().map { index, title in
                    AppGlassSearchResultItem(id: index, title: title, subtitle: detail(at: index))
                },
                onSelect: onSelect
            )
        } else {
            glassStatus
        }
    }

    @ViewBuilder
    private var glassStatus: some View {
        switch status {
        case .searching:
            AppGlassSearchMessageCard(text: copy.searching, showsProgress: true)
        case .noResult:
            AppGlassSearchMessageCard(text: copy.noResult)
        case .failed:
            VStack(spacing: AppSpacing.sm) {
                AppGlassSearchMessageCard(text: copy.failed)
                Button {
                    onRetry()
                } label: {
                    Text(copy.retry)
                        .appGlassType(.t13)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppGlassColor.teal)
                        .padding(.horizontal, AppSpacing.lg)
                        .frame(minHeight: AppTouchTarget.minimum)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
        case .idle, .results:
            EmptyView()
        }
    }

    private var showsList: Bool {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        if !results.isEmpty { return true }
        switch status {
        case .noResult, .failed: return true
        case .idle, .searching, .results: return false
        }
    }

    // MARK: - 输入框

    private var field: some View {
        AppTextField.bareInput(
            kind: .plain,
            text: $text,
            placeholder: copy.placeholder,
            isFocused: isFocused,
            leadingIcon: AppIcon.Nav.search,
            shape: .capsule,
            showsClearButton: true,
            clearLabel: copy.clear,
            onClear: onClear
        )
        .accessibilityLabel(copy.placeholder)
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .background(AppColor.background)
        .clipShape(Capsule(style: .continuous))
    }

    // MARK: - 建议列表

    @ViewBuilder
    private var rows: some View {
        ForEach(Array(results.enumerated()), id: \.offset) { index, title in
            row(index: index, title: title, detail: detail(at: index))
            if index < results.count - 1 {
                Divider().background(AppColor.hairline)
            }
        }
    }

    @ViewBuilder
    private var list: some View {
        if !results.isEmpty {
            if results.count <= 5 {
                VStack(spacing: 0) { rows }
            } else {
                ScrollView {
                    VStack(spacing: 0) { rows }
                }
            }
        } else {
            statusLine
        }
    }

    private func detail(at index: Int) -> String {
        guard index < details.count else { return "" }
        return details[index]
    }

    private func row(index: Int, title: String, detail: String) -> some View {
        Button {
            onSelect(index)
        } label: {
            HStack(spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(title)
                        .font(AppFont.body)
                        .foregroundStyle(AppColor.textPrimary)
                        .lineLimit(1)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(AppFont.caption)
                            .foregroundStyle(AppColor.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: AppSpacing.xs)
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(detail.isEmpty ? title : "\(title), \(detail)")
    }

    @ViewBuilder
    private var statusLine: some View {
        HStack(spacing: AppSpacing.sm) {
            if status == .searching {
                ProgressView().scaleEffect(0.7)
            }
            Text(statusText)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
            Spacer(minLength: AppSpacing.xs)
            if status == .failed {
                Button(copy.retry) { onRetry() }
                    .font(AppFont.caption)
                    .buttonStyle(.plain)
                    .foregroundStyle(AppColor.primary)
                    .accessibilityAddTraits(.isButton)
            }
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
    }

    private var statusText: String {
        switch status {
        case .searching: return copy.searching
        case .noResult: return copy.noResult
        case .failed: return copy.failed
        case .idle, .results: return ""
        }
    }
}

// MARK: - 玻璃搜索输入行（T870）

private struct AppSearchFieldGlassMetrics {
    static let verticalPadding: CGFloat = 12
    static let rowVerticalPadding: CGFloat = 4
}

struct GlassSearchInputRow: View {

    @Binding var text: String
    let placeholder: String
    let clearTitle: String?
    let clearAccessibilityLabel: String
    let externalFocus: Binding<Bool>?
    let onClear: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: AppSpacing.sm) {
            AppGlyphView(.search, size: 20, weight: .regular)
                .foregroundStyle(AppGlassColor.ink3)
                .accessibilityHidden(true)

            ObservableField(
                kind: .plain,
                text: $text,
                placeholder: placeholder,
                isFocused: $isFocused,
                isEnabled: true,
                font: AppGlassType.t15.font,
                textColor: AppGlassColor.ink,
                placeholderColor: AppGlassColor.ink3
            )

            if let clearTitle, !text.isEmpty {
                Button {
                    text = ""
                    onClear()
                } label: {
                    Text(clearTitle)
                        .appGlassType(.t13)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppGlassColor.teal)
                        .fixedSize(horizontal: true, vertical: false)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clearAccessibilityLabel)
            }
        }
        .padding(.vertical, AppSearchFieldGlassMetrics.rowVerticalPadding)
        .frame(minHeight: AppTouchTarget.minimum)
        .contentShape(Rectangle())
        .onTapGesture {
            isFocused = true
        }
        .onChange(of: externalFocus?.wrappedValue) { _, newValue in
            if let newValue, newValue != isFocused { isFocused = newValue }
        }
        .onChange(of: isFocused) { _, newValue in
            if let externalFocus, externalFocus.wrappedValue != newValue {
                externalFocus.wrappedValue = newValue
            }
        }
    }
}
