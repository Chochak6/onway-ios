//
//  HomeAddressSearchSheet.swift
//  OnwayUI
//
//  T842 · 首页地址详情「Address >」上叠的**纯内容层**搜索（T796 方案 B）。
//
//  T893 复审：弹窗 chrome（grabber / 标题 / 关闭 / 圆角 / 玻璃底）一律交给 `AppSheet`：
//  调用方用 `.appSheet(isPresented:config: AppSheetConfig(title:, detents:[.large],
//  showsCloseButton: true, glass: true))` 承载 —— 标题与关闭走原生 toolbar、抓手走系统
//  `.presentationDragIndicator(.visible)`。本文件只画 searchField / Choose on map / 四态内容。
//
//  `AppSearchPanel` 缺 `Choose on map` 一行且形态不同；本项目只复用它的搜索状态机
//  `AppSearchModel`（`MKLocalSearchCompleter` + `MKLocalSearch` 的封装），不重写搜索。
//  点候选 → `model.resolve` → `onPick(result)`；调用方用 `applyAddressSelection`
//  只写地址三字段（楼层/姓名/电话不动）。不做 Confirm 二次确认（1 步回填）。
//  文案由调用方注入（`HomeAddressSearchCopy`），本文件不认页面 key。
//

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

    /// 复用 UIKit 原语里的搜索状态机（`AddressSearchModel` 是同一个类型）。
    @StateObject private var model = AppSearchModel()
    /// 进来自动聚焦搜索框（T793 B1）。选中候选后置 false 收键盘。
    @FocusState private var isSearchFocused: Bool

    /// - Parameters:
    ///   - copy: 全部可见文案（调用方注入）。`title` 同时喂给 `AppSheetConfig.title`。
    ///   - initialQuery: 预填词（打开时带当前地址，让建议立刻出来）。
    ///   - onPick: 选中一条并解析完成后回调（调用方关抽屉并回填 Address）。
    ///   - onChooseOnMap: 点 `Choose on map` → 调用方关抽屉并转单点 `MapPickerView`。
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

    /// 原生输入基座（`AppTextField.bareInput`）+ 放大镜 + 清空 ×。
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

    /// 失败态：错误说明 + 重试（**不提供**「照手打的用」——地址回填必须先解析出真实地点）。
    private var failureBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            message(copy.failedText, isError: true)

            AppButton(copy.retryText, style: .secondary, glass: true) {
                retry()
            }
        }
    }

    private var suggestionList: some View {
        // 外层 `AppSheet` 已是 ScrollView：这里只排列表，不再套第二层滚动。
        LazyVStack(spacing: 0) {
                ForEach(Array(model.suggestions.enumerated()), id: \.offset) { index, suggestion in
                    AppPlainButton(action: { pick(suggestion) }) {
                        suggestionRow(suggestion)
                    }
                    // 读屏要把地名与详细地址一起念（同 AppSearchPanel 口径）。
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

    /// T792 候选行规格：固定 64pt、主行 17/400 一行尾截断、副行 12/400 一行尾截断、右箭头。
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

    /// 点候选：解析坐标 → 1 步回调 `onPick`（由调用方关抽屉并回填 Address）。
    private func pick(_ suggestion: MKLocalSearchCompletion) {
        model.resolve(suggestion) { result in
            isSearchFocused = false
            onPick(result)
        }
    }

    /// 失败后重试：清空片段再写回，确保 completer 重发同一片段。
    private func retry() {
        let text = model.query
        model.query = ""
        model.query = text
    }
}
