// OnwayUIKit · AppSearchPanel：地址搜索面板（AppSearchModel + 建议列表；style: .glass 为玻璃皮肤）。
import SwiftUI
import MapKit
import OnwayUIKit

// MARK: - 结果

/// 用户从建议里选中一条之后拿到的东西。
public struct AppSearchResult {
    /// 主地名，如 `Pavilion KL`。
    public let name: String
    /// 详细地址，如 `Bukit Bintang, 55100 Kuala Lumpur`。全空白时归一为 `nil`。
    public let detail: String?
    /// 解析出来的坐标。解析失败为 `nil`。
    public let coordinate: CLLocationCoordinate2D?

    public init(name: String, detail: String?, coordinate: CLLocationCoordinate2D?) {
        self.name = name
        self.detail = detail
        self.coordinate = coordinate
    }
}

// MARK: - 文案注入

/// 面板全部可见文案。由调用方注入，面板自己不认任何页面的文案命名空间。
public struct AppSearchPanelCopy {
    /// 面板标题，如「取件地」/「在哪里」。
    public var title: String
    /// 输入框占位。
    public var placeholder: String
    /// 还没输入时的引导句。
    public var hint: String
    /// 搜索中。
    public var searching: String
    /// 查无此地。
    public var noResult: String
    /// 搜索服务失败。
    public var failed: String
    /// 重试按钮。
    public var retry: String
    /// 「照你写的这个用」的前半句，渲染成 `前缀: 原文`。
    public var useTypedPrefix: String?
    /// 关闭按钮的无障碍标签。
    public var close: String

    public init(
        title: String,
        placeholder: String,
        hint: String,
        searching: String,
        noResult: String,
        failed: String,
        retry: String,
        useTypedPrefix: String?,
        close: String
    ) {
        self.title = title
        self.placeholder = placeholder
        self.hint = hint
        self.searching = searching
        self.noResult = noResult
        self.failed = failed
        self.retry = retry
        self.useTypedPrefix = useTypedPrefix
        self.close = close
    }
}

// MARK: - 模型

/// 搜索状态机。
@MainActor
public final class AppSearchModel: NSObject, ObservableObject {

    /// 搜索阶段。
    public enum Phase: Equatable {
        /// 还没输入（或输入已清空）。显示引导句，不显示空列表。
        case idle
        /// 正在等 completer 回调。
        case searching
        /// 有建议可点。
        case results
        /// 查完了，确实没有匹配。
        case noResult
        /// 服务失败（网络/地图服务不可用）。**这时才允许手打兜底。**
        case failed
    }

    @Published public private(set) var suggestions: [MKLocalSearchCompletion] = []

    @Published public private(set) var phase: Phase = .idle

    private let completer = MKLocalSearchCompleter()

    @Published public var query: String = "" {
        didSet { scheduleUpdate() }
    }

    public override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
        completer.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 3.1333, longitude: 101.6952),
            latitudinalMeters: 40_000,
            longitudinalMeters: 40_000
        )
    }

    private func scheduleUpdate() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            suggestions = []
            phase = .idle
            completer.queryFragment = ""
            return
        }
        phase = .searching
        completer.queryFragment = text
    }

    /// 把一条建议解析成真实的坐标与规范地址。
    public func resolve(
        _ completion: MKLocalSearchCompletion,
        completionHandler: @escaping (AppSearchResult) -> Void
    ) {
        let request = MKLocalSearch.Request(completion: completion)
        MKLocalSearch(request: request).start { response, _ in
            let item = response?.mapItems.first
            let detail = item?.placemark.title ?? completion.subtitle
            let name = item?.name ?? completion.title
            let result = AppSearchResult(
                name: name,
                detail: detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || detail == name ? nil : detail,
                coordinate: item?.placemark.coordinate
            )
            DispatchQueue.main.async { completionHandler(result) }
        }
    }
}

extension AppSearchModel: MKLocalSearchCompleterDelegate {

    public nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let results = completer.results
        Task { @MainActor in
            self.suggestions = results
            self.phase = results.isEmpty ? .noResult : .results
        }
    }

    public nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in
            self.suggestions = []
            self.phase = .failed
        }
    }
}

// MARK: - 面板

/// 地址搜索面板：输入 → 真实建议 → 选一条 → 回填。
public enum AppSearchPanelStyle: Sendable {
    /// 旧默认：旧背景/字体/行样式（既有像素不变）。
    case standard
    /// 玻璃：`AppGlassCanvas` 底 + 玻璃搜索条、玻璃结果卡（15-search 板）。
    case glass
}

public struct AppSearchPanel: View {

    private let copy: AppSearchPanelCopy
    private let initialQuery: String
    private let onPick: (AppSearchResult) -> Void
    private let onCancel: () -> Void
    private let style: AppSearchPanelStyle

    public init(
        copy: AppSearchPanelCopy,
        initialQuery: String,
        onPick: @escaping (AppSearchResult) -> Void,
        onCancel: @escaping () -> Void,
        style: AppSearchPanelStyle = .standard
    ) {
        self.copy = copy
        self.initialQuery = initialQuery
        self.onPick = onPick
        self.onCancel = onCancel
        self.style = style
    }

    @StateObject private var model = AppSearchModel()

    /// 搜索框焦点（T416）：选中建议 / 手打兜底后置 false 收键盘，已输内容不丢。
    @FocusState private var isSearchFocused: Bool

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
            header
            searchField
            Divider().overlay(AppColor.border)
            content
            Spacer(minLength: 0)
        }
        .background(AppColor.background)
        .onAppear {
            if model.query.isEmpty, !initialQuery.isEmpty {
                model.query = initialQuery
            }
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack(spacing: AppSpacing.sm) {
            Text(copy.title)
                .font(AppFont.headline)
                .foregroundStyle(AppColor.textPrimary)

            Spacer(minLength: AppSpacing.sm)

            Button {
                onCancel()
            } label: {
                Image(systemName: "xmark")
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
                    .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(copy.close)
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.md)
    }

    // MARK: 搜索框

    private var searchField: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: AppIcon.Nav.search)
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textDisabled)
                .accessibilityHidden(true)

            AppTextField.bareInput(
                kind: .plain,
                text: $model.query,
                placeholder: copy.placeholder,
                isFocused: Binding(get: { isSearchFocused }, set: { isSearchFocused = $0 })
            )
            .accessibilityLabel(copy.placeholder)
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .idle:
            message(copy.hint, tone: .secondary)

        case .searching:
            message(copy.searching, tone: .secondary)

        case .noResult:
            message(copy.noResult, tone: .secondary)

        case .failed:
            failureBlock

        case .results:
            suggestionList
        }
    }

    private func message(_ text: String, tone: Tone) -> some View {
        Text(text)
            .font(AppFont.caption)
            .foregroundStyle(tone == .secondary ? AppColor.textSecondary : AppColor.danger)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
    }

    private enum Tone { case secondary, danger }

    private var failureBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            message(copy.failed, tone: .danger)

            AppButton(copy.retry, style: .secondary) {
                let text = model.query
                model.query = ""
                model.query = text
            }

            if let prefix = copy.useTypedPrefix {
                AppButton("\(prefix): \(typedText)", style: .secondary) {
                    isSearchFocused = false
                    onPick(AppSearchResult(name: typedText, detail: nil, coordinate: nil))
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
    }

    private var typedText: String {
        model.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: 建议列表

    private var suggestionList: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(model.suggestions.enumerated()), id: \.offset) { index, suggestion in
                    Button {
                        model.resolve(suggestion) { result in
                            isSearchFocused = false
                            onPick(result)
                        }
                    } label: {
                        suggestionRow(suggestion)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(suggestion.title), \(suggestion.subtitle)")

                    if index < model.suggestions.count - 1 {
                        Divider()
                            .overlay(AppColor.border)
                            .padding(.leading, AppSpacing.pageHorizontal)
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private func suggestionRow(_ suggestion: MKLocalSearchCompletion) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(suggestion.title)
                    .font(AppFont.body)
                    .foregroundStyle(AppColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if !suggestion.subtitle.isEmpty {
                    Text(suggestion.subtitle)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: AppSpacing.sm)

            Image(systemName: AppIcon.Nav.forward)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textDisabled)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 玻璃（T870 新增；15-search「搜索面板 AppSearchPanel」）

    private var glassBody: some View {
        ZStack {
            AppGlassCanvas()
            VStack(alignment: .leading, spacing: 0) {
                glassHeader
                glassSearchBar
                glassContent
                Spacer(minLength: 0)
            }
        }
        .onAppear {
            if model.query.isEmpty, !initialQuery.isEmpty {
                model.query = initialQuery
            }
        }
    }

    private var glassHeader: some View {
        HStack(spacing: AppSpacing.sm) {
            Text(copy.title)
                .appGlassType(.t22)
                .foregroundStyle(AppGlassColor.ink)

            Spacer(minLength: AppSpacing.sm)

            Button {
                onCancel()
            } label: {
                AppGlyphView(.close, size: 16, weight: .semibold)
                    .foregroundStyle(AppGlassColor.ink)
                    .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                    .glassSurface(.glassStrong, radius: AppRadius.capsule)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(copy.close)
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.md)
    }

    private var glassSearchBar: some View {
        GlassSearchInputRow(
            text: $model.query,
            placeholder: copy.placeholder,
            clearTitle: nil,
            clearAccessibilityLabel: copy.close,
            externalFocus: Binding(
                get: { isSearchFocused },
                set: { isSearchFocused = $0 }
            ),
            onClear: {
            }
        )
        .padding(.horizontal, AppSpacing.lg)
        .glassSurface(.glassStrong, radius: AppRadius.capsule)
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.md)
        .accessibilityLabel(copy.placeholder)
    }

    @ViewBuilder
    private var glassContent: some View {
        switch model.phase {
        case .idle:
            glassMessageCard(copy.hint)
        case .searching:
            AppGlassSearchMessageCard(text: copy.searching, showsProgress: true)
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
        case .noResult:
            glassMessageCard(copy.noResult)
        case .failed:
            glassFailureBlock
        case .results:
            glassSuggestionList
        }
    }

    private func glassMessageCard(_ text: String) -> some View {
        AppGlassSearchMessageCard(text: text)
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
    }

    private var glassFailureBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            AppGlassSearchMessageCard(text: copy.failed, isDanger: true)

            Button {
                let text = model.query
                model.query = ""
                model.query = text
            } label: {
                Text(copy.retry)
                    .appGlassType(.t15)
                    .fontWeight(.semibold)
                    .foregroundStyle(AppGlassColor.teal)
                    .padding(.horizontal, AppSpacing.lg)
                    .frame(minHeight: AppTouchTarget.minimum)
                    .glassSurface(.glass, radius: AppRadius.capsule)
                    .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(.plain)

            if let prefix = copy.useTypedPrefix {
                Button {
                    isSearchFocused = false
                    onPick(AppSearchResult(name: typedText, detail: nil, coordinate: nil))
                } label: {
                    Text("\(prefix): \(typedText)")
                        .appGlassType(.t15)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppGlassColor.teal)
                        .padding(.horizontal, AppSpacing.lg)
                        .frame(minHeight: AppTouchTarget.minimum)
                        .glassSurface(.glass, radius: AppRadius.capsule)
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.md)
    }

    private var glassSuggestionList: some View {
        ScrollView {
            AppGlassSearchResultsCard(
                items: model.suggestions.enumerated().map { index, suggestion in
                    AppGlassSearchResultItem(
                        id: index,
                        title: suggestion.title,
                        subtitle: suggestion.subtitle
                    )
                },
                onSelect: { index in
                    guard model.suggestions.indices.contains(index) else { return }
                    model.resolve(model.suggestions[index]) { result in
                        isSearchFocused = false
                        onPick(result)
                    }
                }
            )
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
        }
        .scrollDismissesKeyboard(.immediately)
    }

}

// MARK: - T870 玻璃搜索结果卡 / 消息卡（15-search 板）

/// 一条玻璃搜索结果（主行 + 副行）。`id` 是调用方的下标，`onSelect` 原样回传。
public struct AppGlassSearchResultItem: Identifiable, Equatable, Sendable {
    public let id: Int
    public let title: String
    /// 副行；空串 = 不渲染副行。
    public let subtitle: String

    public init(id: Int, title: String, subtitle: String = "") {
        self.id = id
        self.title = title
        self.subtitle = subtitle
    }
}

/// 玻璃搜索结果卡（T870）：15-search「结果列表 AppSearchPanel」。
public struct AppGlassSearchResultsCard: View {

    private let items: [AppGlassSearchResultItem]
    private let onSelect: (Int) -> Void

    public init(items: [AppGlassSearchResultItem], onSelect: @escaping (Int) -> Void = { _ in }) {
        self.items = items
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                Button {
                    onSelect(item.id)
                } label: {
                    row(item)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.subtitle.isEmpty ? item.title : "\(item.title), \(item.subtitle)")
            }
        }
        .padding(.horizontal, AppGlassSearchMetrics.cardHorizontalPadding)
        .padding(.vertical, AppGlassSearchMetrics.cardVerticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.glass, radius: AppGlassRadius.card)
    }

    private func row(_ item: AppGlassSearchResultItem) -> some View {
        HStack(spacing: AppSpacing.md) {
            ZStack {
                RoundedRectangle(cornerRadius: AppGlassRadius.iconTile, style: .continuous)
                    .fill(AppGlassColor.soft)
                AppGlyphView(.pin, size: AppGlassSearchMetrics.glyphSize, weight: .regular)
                    .foregroundStyle(AppGlassColor.teal)
            }
            .frame(width: AppGlassSearchMetrics.tileSide, height: AppGlassSearchMetrics.tileSide)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppGlassSearchMetrics.titleSubtitleGap) {
                Text(item.title)
                    .appGlassType(.t15)
                    .fontWeight(.semibold)
                    .foregroundStyle(AppGlassColor.ink)
                    .lineLimit(1)

                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .appGlassType(.t13)
                        .foregroundStyle(AppGlassColor.ink2)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: AppSpacing.xs)

            AppGlyphView(.chevronRight, size: AppGlassSearchMetrics.chevronSize, weight: .regular)
                .foregroundStyle(AppGlassColor.ink3)
                .accessibilityHidden(true)
        }
        .frame(minHeight: AppGlassSearchMetrics.rowMinHeight)
        .contentShape(Rectangle())
    }
}

/// 玻璃搜索消息卡（T870）：15-search「空结果」—— `glass` 卡（28 圆角、16 内边距）
public struct AppGlassSearchMessageCard: View {

    private let text: String
    private let detail: String?
    private let isDanger: Bool
    private let showsProgress: Bool

    public init(text: String, detail: String? = nil, isDanger: Bool = false, showsProgress: Bool = false) {
        self.text = text
        self.detail = detail
        self.isDanger = isDanger
        self.showsProgress = showsProgress
    }

    public var body: some View {
        VStack(spacing: AppGlassSearchMetrics.messageDetailGap) {
            HStack(spacing: AppSpacing.xs) {
                if showsProgress {
                    AppGlyphView(.clock, size: 14, weight: .regular)
                        .foregroundStyle(AppGlassColor.ink2)
                        .accessibilityHidden(true)
                }
                Text(text)
                    .appGlassType(.t15)
                    .foregroundStyle(isDanger ? AppGlassColor.danger : AppGlassColor.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let detail, !detail.isEmpty {
                Text(detail)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink3)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AppGlassSearchMetrics.messagePadding)
        .frame(maxWidth: .infinity)
        .glassSurface(.glass, radius: AppGlassRadius.card)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
    }
}

enum AppGlassSearchMetrics {
    static let cardHorizontalPadding: CGFloat = 16
    static let cardVerticalPadding: CGFloat = 4
    static let rowMinHeight: CGFloat = 58
    static let tileSide: CGFloat = 34
    static let glyphSize: CGFloat = 18
    static let chevronSize: CGFloat = 18
    static let titleSubtitleGap: CGFloat = 2
    static let messagePadding: CGFloat = 16
    static let messageDetailGap: CGFloat = 3
}
