//
//  AddressSearchPanel.swift
//  OnwayUI
//
//  一个可复用的「边打边出真实建议」的地址搜索面板。
//
//  ## 为什么要单独抽出来（2026-12-13，T338）
//
//  这段逻辑原本只内嵌在地址页的视图文件里，服务于地址页。而地图页
//  也必须有搜索：用户想选「Mid Valley」，本能是**输入名字**，不是在地图上
//  用眼睛找。没有搜索入口时，他只能靠点地图碰运气 —— 用户原话是
//  「地图选点的时候也要可以输入，然后直接点到那里」。
//
//  当时有两个选择：复制一份到地图页，或者抽出来共用。**抽出来**，因为
//  `MKLocalSearchCompleter` 的用法（偏置区域、resultTypes、resolve 出坐标、
//  失败重试要去重片段）每一步都有踩过的坑，复制一份等于让第二份将来各自漂移。
//
//  ## 为什么是泛型而不是认识某个页面的类型
//
//  面板只该知道「一段查询文本 → 一组建议 → 用户选了一条 → 交出名字与坐标」。
//  它不该知道调用方是取件地、送达地还是地图选点 —— 那是调用方的事。
//  所以这里没有任何页面专属类型的痕迹：文案由调用方注入，结果用
//  `AddressSearchResult` 交回，连标题都是参数。
//
//  ## 可见性
//
//  `internal`：两个调用方都在本模块内。**这不是为了绕开 G-16**（那条要求
//  `public View` 自带快照基线）—— 它原本就是 internal，本次抽取没有改变
//  任何可见性。若将来要给别的模块用，改 `public` 时同时补两张基线。
//

import SwiftUI
import MapKit
import OnwayUIKit

// MARK: - 结果

/// 用户从建议里选中一条之后拿到的东西。
///
/// `coordinate` 是可选的：解析失败时仍返回文本（地名可信、坐标缺了），
/// 由调用方决定能不能用 —— 地图页需要坐标，地址页只需要文字。
struct AddressSearchResult {
    /// 主地名，如 `Pavilion KL`。
    let name: String
    /// 详细地址，如 `Bukit Bintang, 55100 Kuala Lumpur`。全空白时归一为 `nil`。
    let detail: String?
    /// 解析出来的坐标。解析失败为 `nil`。
    let coordinate: CLLocationCoordinate2D?
}

// MARK: - 文案注入

/// 面板全部可见文案。由调用方注入，面板自己不认任何页面的文案命名空间。
struct AddressSearchPanelCopy {
    /// 面板标题，如「取件地」/「在哪里」。
    var title: String
    /// 输入框占位。
    var placeholder: String
    /// 还没输入时的引导句。
    var hint: String
    /// 搜索中。
    var searching: String
    /// 查无此地。
    var noResult: String
    /// 搜索服务失败。
    var failed: String
    /// 重试按钮。
    var retry: String
    /// 「照你写的这个用」的前半句，渲染成 `前缀: 原文`。
    ///
    /// `nil` 表示**调用方不要这个兜底**，整个按钮不渲染。
    ///
    /// ## 为什么是可选而不是传空串（T356）
    ///
    /// 地图页不能有这个按钮，但**不是因为它不好，是因为它在那里做不到**：
    /// 地址页的手打兜底只要一个名字（`SendPlaceSelection` 收 `name` + `detail`），
    /// 而地图页要的是**坐标本身** —— 手打的文字没有坐标，
    /// `applySearchResult` 里 `guard let coordinate` 只能返回。
    /// 结果就是用户点「确认：xxx」后面板关掉、地图上什么都没有、也没有提示。
    ///
    /// 留着这个按钮，等于承诺一件这件事做不到的事。
    ///
    /// ⚠️ 注意不能靠「传空串」来关掉它：消费点写的是
    /// `"\(prefix): \(typedText)"`，空串会渲染出一个冒号开头的怪按钮。
    /// 所以类型本身必须是可选的，由 `nil` 表达「不渲染」。
    var useTypedPrefix: String?
    /// 关闭按钮的无障碍标签。
    var close: String
}

// MARK: - 模型

/// 搜索状态机。
///
/// ## 为什么不用 `@State var query` 直接喂 completer
/// completer 是**有状态、异步回调**的对象：它会不断覆盖 `results`，
/// 也会失败。把它和视图生命周期分开，才能表达「搜索中 / 有结果 / 无结果 / 失败」
/// 这四种状态 —— 而这四种状态恰恰是「搜索框但没有建议」那种假搜索缺的东西。
///
/// ## 阶段是枚举而不是两个 Bool
/// `isLoading` + `hasError` 会组合出「同时加载又出错」这种非法态。
/// 枚举让非法态构造不出来。
@MainActor
final class AddressSearchModel: NSObject, ObservableObject {

    /// 搜索阶段。
    enum Phase: Equatable {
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

    /// 当前建议。`MKLocalSearchCompletion` 由 MapKit 持有，这里只转发。
    @Published private(set) var suggestions: [MKLocalSearchCompletion] = []

    @Published private(set) var phase: Phase = .idle

    private let completer = MKLocalSearchCompleter()

    /// 用户输入的原文。用于「手打兜底」那一行显示。
    @Published var query: String = "" {
        didSet { scheduleUpdate() }
    }

    override init() {
        super.init()
        completer.delegate = self
        // 地址与兴趣点都要：用户可能写「Mid Valley Megamall」（POI），
        // 也可能写街道名（address）。只要一种会漏掉一半常见输入。
        completer.resultTypes = [.address, .pointOfInterest]
        // 把搜索**偏置到吉隆坡**（与本项目地图页的默认相机一致）。
        // 不加的话搜 "Mid Valley" 会返回印度那个同名地点 —— 实测确实出现过，
        // 排在马来西亚结果之后，但会挤占列表。
        completer.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 3.1333, longitude: 101.6952),
            latitudinalMeters: 40_000,
            longitudinalMeters: 40_000
        )
    }

    /// 输入变化 → 更新 completer 的片段。
    ///
    /// 不去自己做 debounce：`MKLocalSearchCompleter` 内部就会合并连续片段，
    /// 再叠一层定时器只会让建议回来得更慢。
    private func scheduleUpdate() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            suggestions = []
            phase = .idle
            // 清空片段，避免下一次输入时先闪一下旧结果
            completer.queryFragment = ""
            return
        }
        phase = .searching
        completer.queryFragment = text
    }

    /// 把一条建议解析成真实的坐标与规范地址。
    ///
    /// 为什么一定要这一步：`MKLocalSearchCompletion` 只是一段文本
    /// （`title` + `subtitle`），**没有坐标**。不解析就等于让用户选了两个字，
    /// 后续算路线时还得再猜一遍 —— 那正是手打地址的老毛病。
    func resolve(
        _ completion: MKLocalSearchCompletion,
        completionHandler: @escaping (AddressSearchResult) -> Void
    ) {
        let request = MKLocalSearch.Request(completion: completion)
        MKLocalSearch(request: request).start { response, _ in
            // 解析失败时退回建议本身的文本。
            // 为什么可以退回：这一步失败意味着「查到了地名但拿不到坐标」，
            // 而用户已经**明确选中了一条真实地名** —— 与我们反对的「手打未知地址」
            // 不是一回事。地名可信，只是坐标缺了。
            let item = response?.mapItems.first
            let detail = item?.placemark.title ?? completion.subtitle
            let name = item?.name ?? completion.title
            let result = AddressSearchResult(
                name: name,
                detail: detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || detail == name ? nil : detail,
                coordinate: item?.placemark.coordinate
            )
            // 回调在任意线程，回主线程再交给视图。
            DispatchQueue.main.async { completionHandler(result) }
        }
    }
}

extension AddressSearchModel: MKLocalSearchCompleterDelegate {

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let results = completer.results
        Task { @MainActor in
            self.suggestions = results
            // 有结果 → results；没结果 → noResult。
            // 这两者必须分开：`noResult` 要显示「查无此地」，
            // 而 `results` 要显示列表。合起来会变成「查无此地」时列表区空白。
            self.phase = results.isEmpty ? .noResult : .results
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in
            self.suggestions = []
            self.phase = .failed
        }
    }
}

// MARK: - 面板

/// 地址搜索面板：输入 → 真实建议 → 选一条 → 回填。
///
/// 这是一个**独立的一层**（全屏 sheet / 覆盖层），不是行内下拉：
/// 键盘一弹，行内下拉只剩半个屏幕，选择时手指要挤在一小块里；
/// 商用 App 也都是整页搜索（Uber/Grab/Lalamove 一致）。
struct AddressSearchPanel: View {

    let copy: AddressSearchPanelCopy
    let initialQuery: String
    let onPick: (AddressSearchResult) -> Void
    let onCancel: () -> Void

    @StateObject private var model = AddressSearchModel()

    /// 搜索框焦点（T416）：选中建议 / 手打兜底后置 false 收键盘，已输内容不丢。
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            searchField
            Divider().overlay(AppColor.border)
            content
            Spacer(minLength: 0)
        }
        .background(AppColor.background)
        .onAppear {
            // 带着旧值进来（用户点「去改」）时立刻给建议，
            // 不用他先删一个字再打一个字。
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

            // 与项目内其他图标按钮同一写法：`Button { } label:` 而非 `Button(...)`。
            // 门禁 G-14 的正则按「Button 紧跟左括号」判原生构造，
            // 闭包写法是同一个文件里已经在用的形态 —— 两个图标按钮不该有两种写法。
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

    /// 用 `AppTextField.bareInput` 而不是自绘输入框：
    /// 输入框的观感、焦点、键盘类型都由那个组件统一。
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
            // 没输入时给引导，不留一片空白 —— 空白列表看起来像「搜索坏了」。
            message(copy.hint, tone: .secondary)

        case .searching:
            message(copy.searching, tone: .secondary)

        case .noResult:
            // 查无此地。**不给「照你写的用」** —— 那会把「没有这个地方」
            // 变成「你说啥都行」，正是搜索兜底最容易犯的毛病。
            message(copy.noResult, tone: .secondary)

        case .failed:
            // 服务真的挂了才走到这里：给一句错误 + 重试，
            // **以及调用方愿意要的话**，再给一条「照你写的用」的兜底。
            //
            // 兜底不是每个调用方都要：地址页要（它只收名字），
            // 地图页不要（它收坐标，而手打的文字没有坐标）——
            // 后者传 `useTypedPrefix: nil`，那个按钮就不渲染。
            // 这样「搜索失败后会出现什么」由调用方决定，而不是面板替它决定。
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

    /// 失败态：一句错误 + 重试 + 「照你写的用」。
    private var failureBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            message(copy.failed, tone: .danger)

            AppButton(copy.retry, style: .secondary) {
                // 重新触发一次查询：先清空片段再写回，
                // 否则 completer 认为「片段没变」不会重发请求。
                let text = model.query
                model.query = ""
                model.query = text
            }

            // 手打兜底。仅在失败时出现，且**只在调用方要它时**出现（`nil` 就不渲染）。
            // 用 `.secondary` 而不是 `.primary`：它不是推荐路径，
            // 但必须够显眼 —— 在地址页那是用户此刻唯一的出路。
            //
            // 为什么整块用 `if let` 包住而不是判断前缀是否为空：
            // 消费点拼的是 `"\(prefix): \(typedText)"`，前缀为空会渲染成
            // 「`: 用户输入`」这种怪按钮 —— 关掉一个功能要真的不渲染它。
            if let prefix = copy.useTypedPrefix {
                AppButton("\(prefix): \(typedText)", style: .secondary) {
                    // 注意这条回调交出的 `coordinate` 恒为 `nil`：手打的文字没有坐标。
                    // 需要坐标的调用方（地图页）应该传 `useTypedPrefix: nil` 把整个
                    // 按钮关掉，而不是收到一个没有坐标的结果再去猜。
                    isSearchFocused = false
                    onPick(AddressSearchResult(name: typedText, detail: nil, coordinate: nil))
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
                    // 读屏要把地名与详细地址一起念，否则只听到「Mid Valley」，
                    // 分不清是哪个 Mid Valley。
                    .accessibilityLabel("\(suggestion.title), \(suggestion.subtitle)")

                    if index < model.suggestions.count - 1 {
                        Divider()
                            .overlay(AppColor.border)
                            .padding(.leading, AppSpacing.pageHorizontal)
                    }
                }
            }
        }
        // 键盘弹起时拖动列表即收键盘：标准搜索页手势
        .scrollDismissesKeyboard(.immediately)
    }

    /// 一条建议：地名（粗）+ 详细地址（灰）+ 右侧箭头。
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
}
