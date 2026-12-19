import SwiftUI
import MapKit
import OnwayUIKit

// MARK: - 文案

/// 搜索抽屉全部可见文案。由调用方注入（L10n key 在 `home.address.search.*`）。
struct HomeAddressSearchCopy: Sendable {
    /// 抽屉标题：`Edit pickup address` / `Edit dropoff address`。
    var title: String
    /// 搜索框占位。
    var searchPlaceholder: String
    /// `Choose on map` 行文字（图标/箭头由 View 固定布局，不注入）。
    var chooseOnMapTitle: String
    /// 还没输入时的引导句。
    var emptyPrompt: String
    /// 正在查询。
    var loadingText: String
    /// 查完没有匹配。
    var noResultsText: String
    /// 查询失败。
    var failedText: String
    /// 失败后的重试按钮。
    var retryText: String
    /// 右上角关闭钮的读屏标签。
    var closeLabel: String
    /// 搜索框清空钮的读屏标签。
    var clearLabel: String
}

// MARK: - 搜索抽屉（纯内容层）

struct HomeAddressSearchSheet: View {

    private let copy: HomeAddressSearchCopy
    private let initialQuery: String
    private let onPick: (AppSearchResult) -> Void
    private let onChooseOnMap: () -> Void

    @StateObject private var model = AppSearchModel()
    @FocusState private var isSearchFocused: Bool

    init(
        copy: HomeAddressSearchCopy,
        initialQuery: String = "",
        onPick: @escaping (AppSearchResult) -> Void,
        onChooseOnMap: @escaping () -> Void
    ) {
        self.copy = copy
        self.initialQuery = initialQuery
        self.onPick = onPick
        self.onChooseOnMap = onChooseOnMap
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            searchField
            chooseOnMapRow
            Divider()
                .overlay(AppGlassColor.strip)
                .padding(.top, AppSpacing.sm)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            if model.query.isEmpty, !initialQuery.isEmpty {
                model.query = initialQuery
            }
            isSearchFocused = true
        }
    }

    // MARK: 搜索框

    private var searchField: some View {
        AppTextField.bareInput(
            kind: .plain,
            text: $model.query,
            placeholder: copy.searchPlaceholder,
            isFocused: Binding(
                get: { isSearchFocused },
                set: { isSearchFocused = $0 }
            ),
            leadingIcon: AppIcon.Nav.search,
            showsClearButton: true,
            clearLabel: copy.clearLabel
        )
        .accessibilityLabel(copy.searchPlaceholder)
    }

    // MARK: Choose on map（支线）

    private var chooseOnMapRow: some View {
        AppPlainButton(action: onChooseOnMap) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                AppGlyphView(.pin, size: 18, weight: .medium)
                    .foregroundStyle(AppGlassColor.teal)
                    .accessibilityHidden(true)

                Text(copy.chooseOnMapTitle)
                    .appGlassType(.t15)
                    .fontWeight(.semibold)
                    .foregroundStyle(AppGlassColor.teal)
                    .lineLimit(1)

                Spacer(minLength: AppSpacing.sm)

                AppGlyphView(.forward, size: 13, weight: .semibold)
                    .foregroundStyle(AppGlassColor.ink3)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, AppSpacing.md)
            .frame(maxWidth: .infinity, minHeight: AppTouchTarget.minimum, alignment: .leading)
            .glassSurface(.glass, radius: AppGlassRadius.card)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(copy.chooseOnMapTitle)
        .padding(.top, AppSpacing.xs)
    }

    // MARK: 内容（四态）

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .idle:
            message(copy.emptyPrompt)

        case .searching:
            message(copy.loadingText)

        case .noResult:
            message(copy.noResultsText)

        case .failed:
            failureBlock

        case .results:
            suggestionList
        }
    }

    private func message(_ text: String, isError: Bool = false) -> some View {
        Text(text)
            .appGlassType(.t15)
            .foregroundStyle(isError ? AppGlassColor.danger : AppGlassColor.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, AppSpacing.md)
    }

    private var failureBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            message(copy.failedText, isError: true)

            AppButton(copy.retryText, style: .secondary, glass: true) {
                retry()
            }
        }
    }

    private var suggestionList: some View {
        LazyVStack(spacing: 0) {
                ForEach(Array(model.suggestions.enumerated()), id: \.offset) { index, suggestion in
                    AppPlainButton(action: { pick(suggestion) }) {
                        suggestionRow(suggestion)
                    }
                    .accessibilityLabel("\(suggestion.title), \(suggestion.subtitle)")

                    if index < model.suggestions.count - 1 {
                        Divider()
                            .overlay(AppGlassColor.strip)
                            .padding(.leading, AppSpacing.md)
                    }
                }
            }
            .padding(.top, AppSpacing.xs)
    }

    private func suggestionRow(_ suggestion: MKLocalSearchCompletion) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(suggestion.title)
                    .appGlassType(.t15)
                    .foregroundStyle(AppGlassColor.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text(suggestion.subtitle)
                    .appGlassType(.t13)
                    .foregroundStyle(AppGlassColor.ink2)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: AppSpacing.sm)

            AppGlyphView(.forward, size: 13, weight: .semibold)
                .foregroundStyle(AppGlassColor.ink3)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, AppSpacing.md)
        .frame(maxWidth: .infinity, minHeight: 64, maxHeight: 64)
        .contentShape(Rectangle())
    }

    // MARK: 行为

    private func pick(_ suggestion: MKLocalSearchCompletion) {
        model.resolve(suggestion) { result in
            isSearchFocused = false
            onPick(result)
        }
    }

    private func retry() {
        let text = model.query
        model.query = ""
        model.query = text
    }
}
