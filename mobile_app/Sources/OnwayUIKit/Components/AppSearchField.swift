//
//  AppSearchField.swift
//  OnwayUIKit
//
//  规格来源：T389（用户实测报的「地图输入框应该能直接输入」）
//
//  ═══════════════════════════════════════════════════════════════════════════
//  这个组件解决的是「长得像输入框但不是输入框」
//  ═══════════════════════════════════════════════════════════════════════════
//
//  地图页原来是一个 `Button` 画成输入框的样子（有圆角底、放大镜、灰色占位文字），
//  点下去却跳到另一个整页面板。用户的第一反应是「为什么不能打字」——
//  **视觉承诺了这里能输入，就必须真的能输入。**
//
//  为什么抽成独立组件（而不是留在 `MapPickerView` 里私有）：
//
//      `MapPickerView(` 有两处调用 —— 寄件侧（`SendPlaceView`）与承运侧
//      （`CarryRouteView`）。两个业务侧进的是同一个地图页，所以这段 UI 天然共用。
//      留在页面里私有，改一次样式要改两处，而且第二处很容易漏。
//
//  为什么它**不持有**搜索状态机：
//
//      搜索能力已经在 `AddressSearchModel`（`OnwayUI/Map/AddressSearchPanel.swift`）里，
//      那是个 `MKLocalSearchCompleter` 的封装，`query` 可写且 `didSet` 自动触发搜索。
//      本组件只做「把输入与建议画出来」，模型由页面持有 —— 这样本组件可以放在
//      `OnwayUIKit`（不依赖 `OnwayUI` 的搜索实现），页面也能自己决定搜索范围。
//

import SwiftUI

/// 搜索输入框各阶段的文案。
///
/// 由调用方注入，不写死：地图页与地址页的占位、引导句并不相同，
/// 组件替调用方决定文案会让它知道不该知道的业务。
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

    public init(
        placeholder: String,
        searching: String,
        noResult: String,
        failed: String,
        retry: String,
        clear: String
    ) {
        self.placeholder = placeholder
        self.searching = searching
        self.noResult = noResult
        self.failed = failed
        self.retry = retry
        self.clear = clear
    }
}

/// 建议列表的状态。与 `AddressSearchModel.Phase` 同构，但**不复用那个类型** ——
/// 那在 `OnwayUI`，本组件在 `OnwayUIKit`，反向依赖不成立。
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
///
/// ## 状态与显示
///
/// | 状态 | 输入框 | 建议列表 |
/// |---|---|---|
/// | 空 | 占位文字 + 清空按钮不显示 | 不展开 |
/// | 打字中 | 用户输入 + `✕` | **展开，覆盖在下方内容上** |
/// | 有结果 | 同上 | 列出建议，点一条交给 `onSelect` |
/// | 无结果 / 失败 | 同上 | 一行说明（失败时带重试） |
///
/// ## 为什么用 `overlay` 而不是让它参与布局
///
/// 调用方（地图页）把本组件压在 `ZStack(alignment: .top)` 的顶部。若建议列表
/// 参与垂直布局，展开时会把下面的地图顶下去 —— 用户会看到地图「跳一下」。
/// 展开时它必须**浮在**内容之上，收起时不该占任何高度。
public struct AppSearchField: View {

    /// 输入内容。双向绑定到调用方的搜索模型。
    @Binding private var text: String
    /// 建议的显示文本（主行）。
    private let results: [String]
    /// 建议的副行（地址详情）。与 `results` 等长，空串表示这一条没有副行。
    private let details: [String]
    /// 当前阶段。决定列表展开后显示什么。
    private let status: AppSearchStatus
    private let copy: AppSearchFieldCopy
    /// 点某条建议。参数是**下标**，调用方用它去拿自己那份原始对象
    /// （`MKLocalSearchCompletion` 或业务自己的候选类型）。
    private let onSelect: (Int) -> Void
    private let onClear: () -> Void
    private let onRetry: () -> Void

    /// 键盘是否弹着。用来决定「点一下输入框」之后要不要真的聚焦。
    @FocusState private var isFocused: Bool

    public init(
        text: Binding<String>,
        results: [String] = [],
        details: [String] = [],
        status: AppSearchStatus = .idle,
        copy: AppSearchFieldCopy,
        onSelect: @escaping (Int) -> Void = { _ in },
        onClear: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {}
    ) {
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
        VStack(alignment: .leading, spacing: 0) {
            field

            if showsList {
                list
                    // 列表浮在下方内容之上，不把内容顶下去。
                    .background(AppColor.background)
                    .clipShape(RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous)
                            .stroke(AppColor.border, lineWidth: 1)
                    }
                    .padding(.top, AppSpacing.xs)
                    // 建议多时自己滚，但最多占屏幕一半 —— 再高就把
                    // 「选中后地图回到眼前」这件事也变得看不清了。
                    .frame(maxHeight: 280)
                    .transition(.opacity)
            }
        }
    }

    /// 列表要不要展开。
    ///
    /// 输入为空时**永远不展开**（T389 续跑时真机发现的）：清空后 `query` 变空，
    /// completer 会收到空查询并失败，`phase` 进入 `.failed`，
    /// 若此时展开就会在清空的瞬间冒出一条 `Couldn't load` —— 用户刚点了 ✕，
    /// 看到的是错误提示而不是「清干净了」。
    ///
    /// 其余情况：`results` 非空时一定展开；`.noResult` / `.failed` 也要展开
    /// （要显示那一行说明），否则用户会以为「打了字但没反应」。
    /// `.idle` / `.searching` 不展开。
    private var showsList: Bool {
        // 空输入是第一优先级 —— 清空后不该出现任何列表状态行。
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        if !results.isEmpty { return true }
        switch status {
        case .noResult, .failed: return true
        case .idle, .searching, .results: return false
        }
    }

    // MARK: - 输入框

    private var field: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: AppIcon.Nav.search)
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)
                .accessibilityHidden(true)

            TextField("", text: $text, prompt: prompt)
                .font(AppFont.body)
                .foregroundStyle(AppColor.textPrimary)
                .focused($isFocused)
                .submitLabel(.search)
                // 输入框本身就是可点的 —— 点它出键盘，不跳走。
                .accessibilityLabel(copy.placeholder)

            if !text.isEmpty {
                Button {
                    text = ""
                    isFocused = false
                    onClear()
                } label: {
                    Image(systemName: AppIcon.Nav.close)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .padding(AppSpacing.xs)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copy.clear)
            }
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .background {
            RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous)
                .fill(AppColor.background)
                .shadow(color: AppColor.border, radius: AppSpacing.xs, y: 1)
        }
        // 整条都能点进输入状态：用户点放大镜或空白处也应该是「开始打字」，
        // 而不是什么都没发生。
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
    }

    private var prompt: Text {
        Text(copy.placeholder).foregroundStyle(AppColor.textDisabled)
    }

    // MARK: - 建议列表

    @ViewBuilder
    private var list: some View {
        if !results.isEmpty {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(results.enumerated()), id: \.offset) { index, title in
                        row(index: index, title: title, detail: detail(at: index))
                        if index < results.count - 1 {
                            Divider().background(AppColor.border)
                        }
                    }
                }
            }
        } else {
            // 空列表但展开着 —— 只有 .noResult / .failed 会走到这里。
            statusLine
        }
    }

    private func detail(at index: Int) -> String {
        guard index < details.count else { return "" }
        return details[index]
    }

    private func row(index: Int, title: String, detail: String) -> some View {
        Button {
            isFocused = false
            onSelect(index)
        } label: {
            HStack(spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(AppFont.body)
                        .foregroundStyle(AppColor.textPrimary)
                        .lineLimit(1)
                    // 没有副行就整行不渲染 —— 不显示半句。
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
