//
//  HomeAddressSearchSheet.swift
//  OnwayUI
//
//  T842 · 首页地址详情「Address >」上叠的纯搜索抽屉（T796 方案 B 的 Round 2 落地）。
//
//  ## 为什么在这里新建一个轻量 View，而不是直接拿 AppSearchPanel 摆进去
//
//  `AppSearchPanel`（OnwayUIKit，原 AddressSearchPanel）是「输入 → 建议 → 选一条」
//  的通用面板，已有 SendPlaceView / MapPickerView 在用。但方案 B 的定稿（T793 B1）要求
//  搜索框和候选之间多一行 **`Choose on map >`**（去单点地图的支线），并且：
//    · 抽屉自己带 grabber（36×5）+ 标题 `Edit pickup/dropoff address` + 右上 32pt 圆形 ×；
//    · 路径是 `Edit`（不在抽屉里手打兜底：地址必须先解析到真实地点）；
//    · 候选行按 T792 的 **64pt 两行**规格（17/400 + 12/400，各 1 行尾部截断）。
//  这些是地址编辑专属的形态；直接改通用 AppSearchPanel 会影响它的既有调用方与基线。
//  但**搜索状态机 / 建议 / 坐标解析完全复用** `AppSearchModel`（即 `AddressSearchModel`，
//  底层还是 `MKLocalSearchCompleter` + `MKLocalSearch`），不另写一个搜索。
//
//  ## 1 步回填 + 不碰其他字段
//
//  点任一候选 → `model.resolve` 解析出坐标 → 调 `onPick(result)`，由调用方关抽屉并用
//  `HomeAddressDetailDraft.applyAddressSelection` **只写地址三字段**（楼层/姓名/电话不动）。
//  这里不做 Confirm 二次确认 —— 那是 T793 选方案 B 的核心理由（1 步）。
//
//  ## 文案注入
//
//  与 T796 的 `HomeAddressDetailCopy` 同一口径：文案由 `HomeView` 用 L10n 取好后注入，
//  本文件不认页面文案 key、不硬编码文案。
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

// MARK: - 搜索抽屉

struct HomeAddressSearchSheet: View {

    private let copy: HomeAddressSearchCopy
    private let initialQuery: String
    private let onPick: (AppSearchResult) -> Void
    private let onChooseOnMap: () -> Void
    private let onCancel: () -> Void

    /// 复用 UIKit 原语里的搜索状态机（`AddressSearchModel` 是同一个类型）。
    @StateObject private var model = AppSearchModel()
    /// 进来自动聚焦搜索框（T793 B1）。选中候选后置 false 收键盘。
    @FocusState private var isSearchFocused: Bool

    /// - Parameters:
    ///   - copy: 全部可见文案（调用方注入）。
    ///   - initialQuery: 预填词。默认空；打开时带当前地址（让建议立刻出来，不用用户先删字）。
    ///   - onPick: 选中一条并解析完成后回调（调用方关抽屉并回填 Address）。
    ///   - onChooseOnMap: 点 `Choose on map` → 调用方关抽屉并转单点 `MapPickerView`。
    ///   - onCancel: 点右上角 ×。
    init(
        copy: HomeAddressSearchCopy,
        initialQuery: String = "",
        onPick: @escaping (AppSearchResult) -> Void,
        onChooseOnMap: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.copy = copy
        self.initialQuery = initialQuery
        self.onPick = onPick
        self.onChooseOnMap = onChooseOnMap
        self.onCancel = onCancel
    }

    var body: some View {
        // T860（玻璃重设计 ④）：搜索抽屉底铺 `AppGlassCanvas`，控件全走 AppGlass* token。
        ZStack {
            AppGlassCanvas()
            VStack(alignment: .leading, spacing: 0) {
                grabber
                header
                searchField
                chooseOnMapRow
                Divider()
                    .overlay(AppGlassColor.strip)
                    .padding(.top, AppSpacing.sm)
                content
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onAppear {
            if model.query.isEmpty, !initialQuery.isEmpty {
                model.query = initialQuery
            }
            isSearchFocused = true
        }
    }

    // MARK: 顶部 grabber / 标题

    /// 自绘 grabber（36×5 胶囊）：原生 sheet 的 drag indicator 由调用方隐藏，
    /// 这样深色/浅色与 T793 B1 的规格一致。
    private var grabber: some View {
        Capsule(style: .continuous)
            .fill(AppGlassColor.ink3.opacity(0.35))
            .frame(width: 36, height: 5)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, AppSpacing.sm)
            .accessibilityHidden(true)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Text(copy.title)
                .appGlassType(.t22)
                .foregroundStyle(AppGlassColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: AppSpacing.sm)

            AppPlainButton(action: onCancel) {
                AppGlyphView(.close, size: 16, weight: .semibold)
                    .foregroundStyle(AppGlassColor.ink)
                    .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                    .glassSurface(.glassStrong, radius: AppRadius.capsule)
                    .contentShape(Circle())
            }
            .accessibilityLabel(copy.closeLabel)
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.md)
        .padding(.bottom, AppSpacing.sm)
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
        .padding(.horizontal, AppSpacing.pageHorizontal)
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
        .padding(.horizontal, AppSpacing.pageHorizontal)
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
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
    }

    /// 失败态：错误说明 + 重试（**不提供**「照手打的用」——地址回填必须先解析出真实地点）。
    private var failureBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            message(copy.failedText, isError: true)

            AppButton(copy.retryText, style: .secondary, glass: true) {
                retry()
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
        }
    }

    private var suggestionList: some View {
        ScrollView {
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
        // 键盘弹起时拖动候选列表即收键盘（标准搜索页手势）。
        .scrollDismissesKeyboard(.immediately)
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
