// OnwayUIKit —— 业务组件：承运方候选卡
//
// 规格来源：docs/design/COMPONENTS.md §3.3（CandidateCard）
// 实拍依据：docs/product/assets/figures/p119.png（Fig 4.12c，右图完整 UI）
//
// ⚠️ 本组件最容易写歪的一条硬约束（规格 §3.3.4 与 W16 §4「三条最容易写歪」第 2 条）：
//    loading 只锁按钮，不锁卡片。
//    用户在这一屏是在「比价 + 比 match%」做决定，整卡糊掉就没法决策。
//    因此 isRequesting == true 时**只**把 AppButton 置为 loading+disabled，
//    卡片其余内容（姓名 / 车牌 / 价格 / ETA / match%）保持原样、不降透明、不降饱和。
//
// 五态（规格 §3.3.4）：
// - default  完整展示，Request 可点
// - loading  AppButton 进 loading 并 disabled，**卡片其余仍可读**（见上）
// - disabled 整卡降饱和 + Request 禁用 + **必须附文字理由**（§1.6：禁用不能只靠颜色）
// - error    请求失败：卡片下方行内错误 + Retry，**卡片数据保留**
// - empty    N/A —— 空列表由 EmptyStateView 承担，单卡不存在「空」
//
// 截图冲突处置（不许照抄，见 SCREENS.md §4.1 A-17 与 COMPONENTS.md §4）：
// - p119 是蓝/绿/橙三色头像。A-17 判定「引入 3 个语义外色」为违约，处置是
//   「纯文字缩写 + 单色底，一屏不出现 3 个不同底色」。故头像用 primaryContainer 底
//   + primary 字：单一色相、两个已有 token，不新增色。
// - p119 底部有大按钮 `Confirm carrier`：**不在本组件内**（分配权不在寄件方，IA §5.2 B6）。
//   本组件只有 Request（发起请求），没有选择/确认。
// - `96% match` 在图上是彩色徽章：按 A-17 同精神收敛为单色 info 文字胶囊，不引入第二个色相。

import SwiftUI
import OnwayDomain

// MARK: - 输入模型

/// 承运方候选。规格 §3.3.2 的 `CandidateSummary`。
///
/// 字段一律是值类型，**不收 `[String: Any]` / `Dictionary`**（§5.3 打回项 2）。
/// `initials` 由服务端或 Domain 派生，组件内**不拼接**（§3.3.2 注）。
///
/// 两处对规格的补充，都是「禁用/失败必须有非颜色提示」逼出来的（§1.6）：
/// - `disabledReason`：§3.3.4 要求 disabled 必须附文字理由
/// - `requestErrorMessage`：§3.3.4 的 error 态行内文案
public struct CandidateSummary: Equatable, Sendable {

    /// 承运方用户标识。只用于列表 id / 无障碍，不展示。
    public let userId: String
    public let displayName: String
    /// 姓名缩写，展示在头像圆内。组件内不做派生，最多取前 2 个字符防溢出。
    public let initials: String
    /// 车型，如 `Cold Van`
    public let vehicleModel: String
    /// 车牌，如 `WQK 8184`。线下交接认车牌，所以必须展示。
    public let plateNumber: String
    /// 0...100。服务端算好下发，客户端不重算（W15 §2.1）。
    public let matchPercent: Int
    /// 报价。用 `Money`（W7：以分为单位的整数）而不是 `Decimal`——
    /// 规格原文写 `priceRM: Decimal`，但项目已裁定金额一律走 `Money`，避免浮点误差。
    /// 字段名保留 `priceRM` 以便与规格逐字对齐。
    public let priceRM: Money
    /// 到取件点的预计分钟数，展示为 `18 min away`。
    public let etaMinutes: Int
    /// 该候选的请求是否进行中。**只影响按钮**，不影响卡片其余内容。
    public let isRequesting: Bool
    /// 不可选理由（如「时间窗不符」）。非空即进入 disabled 态。
    public let disabledReason: String?
    /// 请求失败的文案。非空即进入 error 态，卡片数据仍保留。
    public let requestErrorMessage: String?

    public init(
        userId: String,
        displayName: String,
        initials: String,
        vehicleModel: String,
        plateNumber: String,
        matchPercent: Int,
        priceRM: Money,
        etaMinutes: Int,
        isRequesting: Bool = false,
        disabledReason: String? = nil,
        requestErrorMessage: String? = nil
    ) {
        self.userId = userId
        self.displayName = displayName
        self.initials = initials
        self.vehicleModel = vehicleModel
        self.plateNumber = plateNumber
        // 越界不崩溃也不放任：夹到 0...100，避免出现 9600% 这种脏数据上屏。
        self.matchPercent = min(max(matchPercent, 0), 100)
        self.priceRM = priceRM
        self.etaMinutes = etaMinutes
        self.isRequesting = isRequesting
        self.disabledReason = disabledReason
        self.requestErrorMessage = requestErrorMessage
    }
}

// MARK: - 展示文案（纯函数，可单测）

extension CandidateSummary {

    /// `96% match`
    public var matchText: String {
        "\(matchPercent)% match"
    }

    /// `18 min away`。eta 非正时不编造时间，直接说明未知。
    public var etaText: String {
        etaMinutes > 0 ? "\(etaMinutes) min away" : "ETA unavailable"
    }

    /// `RM 189` / `RM 189.90`
    ///
    /// 与 OrderCard 的金额不同：候选卡比价场景要短，整数金额省掉 `.00`（p119 实拍就是 `RM 189`）；
    /// 订单卡是账目，必须两位小数（p122 的 `RM 194.90`）。两处需求不同，故不共用同一个格式化函数。
    public var priceText: String {
        priceRM.cents % 100 == 0 ? "RM \(priceRM.cents / 100)" : priceRM.displayString
    }

    /// `Cold Van · WQK 8184`
    public var vehicleLineText: String {
        "\(vehicleModel) · \(plateNumber)"
    }

    /// 头像内文字。最多 2 个字符，避免 3 字缩写把圆撑破。
    public var avatarText: String {
        String(initials.prefix(2)).uppercased()
    }

    /// 是否不可选。请求中不算不可选——那是 loading 不是 disabled，两者视觉必须能分开。
    ///
    /// 判空而不是判 nil：空字符串作为理由会渲染出一行**空白**说明，
    /// 视觉上只剩「降饱和」这一个信号——而 §1.6 明确禁止禁用只靠颜色表达。
    /// 没有可用文案就等于没有理由，按可选处理。
    public var isDisabled: Bool {
        guard let disabledReason else { return false }
        return !disabledReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - 组件

public struct CandidateCard: View {

    private let candidate: CandidateSummary
    private let onRequest: () -> Void
    private let onRetry: () -> Void

    /// T862 玻璃重设计（additive）：`true` 时走 `AppGlass*` 玻璃外观
    /// （玻璃卡 + 玻璃字阶/色 + 软玻璃 match 胶囊）；默认 `false` 保持旧外观逐像素不变。
    private let glass: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 头像基础 48pt（AppTouchTarget.standard），用 @ScaledMetric 随字号放大（§3.3.7 第 3 条）。
    @ScaledMetric(relativeTo: .body) private var avatarSize: CGFloat = AppTouchTarget.standard

    /// - Parameters:
    ///   - candidate: 候选数据
    ///   - glass: T862。默认 `false` = 旧外观（旧基线零漂移）；`true` = 玻璃档。
    ///   - onRequest: 点整卡进只读详情（MatchesView 接线到 candidateDetail）
    ///   - onRetry: error 态点 Retry。默认什么都不做（调用方不需要重试时可省略）。
    public init(
        candidate: CandidateSummary,
        glass: Bool = false,
        onRequest: @escaping () -> Void,
        onRetry: @escaping () -> Void = {}
    ) {
        self.candidate = candidate
        self.glass = glass
        self.onRequest = onRequest
        self.onRetry = onRetry
    }

    // MARK: - T862 玻璃档外观（additive；glass == false 时全部回到旧 token）

    private var ink: Color { glass ? AppGlassColor.ink : AppColor.textPrimary }
    private var ink2: Color { glass ? AppGlassColor.ink2 : AppColor.textSecondary }

    /// 头像：玻璃档为 teal 实底 + 高对比字（设计页 10 的 A/S 圆头像）。
    private var avatarFill: Color { glass ? AppGlassColor.teal : AppColor.tileFill }
    private var avatarInk: Color { glass ? AppGlassColor.btnInk : AppColor.textPrimary }
    private var avatarFont: Font { glass ? AppGlassType.t17.font : AppFont.callout }

    private var nameFont: Font { glass ? AppGlassType.t22.font : AppFont.headline }
    private var vehicleFont: Font { glass ? AppGlassType.t13.font : AppFont.caption }
    private var priceFont: Font { glass ? AppGlassType.t22.font : AppFont.headline }
    private var etaFont: Font { glass ? AppGlassType.t13.font : AppFont.caption }
    private var hintFont: Font { glass ? AppGlassType.t13.font : AppFont.caption }

    /// AX3 及以上的降级开关（§1.5 / §3.3.7）。
    private var isAccessibilitySize: Bool {
        dynamicTypeSize >= .accessibility1
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            CardContainer(glass: glass ? .glass : nil) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    header
                    bottomRow
                }
            }
            // V10（T422）：整卡可点进只读详情——热区即 onRequest 回调（MatchesView
            // 已把该回调接线到 candidateDetail），删每卡 Request 按钮不删回调。
            // loading/disabled/error 时不当作可进详情：loading 锁整卡点击，
            // disabled 不响应，error 由 Retry 行单独处理。
            .contentShape(Rectangle())
            .onTapGesture {
                guard !candidate.isRequesting, !candidate.isDisabled,
                      candidate.requestErrorMessage == nil else { return }
                onRequest()
            }
            .accessibilityAddTraits(
                (!candidate.isRequesting && !candidate.isDisabled && candidate.requestErrorMessage == nil)
                    ? .isButton : []
            )
            // 禁用态：降饱和。不降透明度——降透明度会连带把文字对比度拉到 AA 以下。
            .saturation(candidate.isDisabled ? Self.disabledSaturation : 1)

            // disabled 的理由必须真的显示出来。空字符串已在 isDisabled 里被判成「无理由」，
            // 这里同步用 isDisabled 把关，避免渲染出一行空白说明。
            if candidate.isDisabled, let reason = candidate.disabledReason {
                Text(reason)
                    .font(glass ? AppGlassType.t13.font : AppFont.caption)
                    .foregroundStyle(ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // error 态：行内错误放在**卡片下方**（§3.3.4），卡片数据保持原样
            if let message = candidate.requestErrorMessage {
                inlineError(message)
            }
        }
    }

    // MARK: 头部（头像 + 身份 + 价格）

    private var header: some View {
        Group {
            if isAccessibilitySize {
                // AX3：价格块从右上移到姓名下方，独立一行左对齐（§3.3.7 第 1 条）
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    HStack(alignment: .top, spacing: AppSpacing.md) {
                        avatar
                        identity
                        Spacer(minLength: AppSpacing.sm)
                    }
                    priceBlock(alignment: .leading)
                }
            } else {
                HStack(alignment: .top, spacing: AppSpacing.md) {
                    avatar
                    identity
                    Spacer(minLength: AppSpacing.sm)
                    priceBlock(alignment: .trailing)
                }
            }
        }
    }

    /// 头像（T422 V10）：中性 tileFill 底 + textPrimary 字，去薄荷底。
    /// 仍用圆形（规格 A-17 单色相收敛不变），只换既有中性 token，不新增色值。
    private var avatar: some View {
        Text(candidate.avatarText)
            .font(avatarFont)
            .foregroundStyle(avatarInk)
            .frame(width: avatarSize, height: avatarSize)
            .background(avatarFill)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            // 主标题**绝不截断**（§1.2）
            Text(candidate.displayName)
                .font(nameFont)
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)

            // 卡片副标题：允许折行到 2 行，不做截断（AX3 下 `Cold Van · WQK 8184` 会很长）
            Text(candidate.vehicleLineText)
                .font(vehicleFont)
                .foregroundStyle(ink2)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func priceBlock(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: AppSpacing.xs) {
            // V10：价格层级收敛（title → headline），ETA 保持 caption。
            Text(candidate.priceText)
                .font(priceFont.monospacedDigit())
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)

            Text(candidate.etaText)
                .font(etaFont)
                .foregroundStyle(ink2)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.text("a11y.candidate.priceEta", [candidate.priceText, candidate.etaText]))
    }

    // MARK: 底部（match% 纯文字；Request 按钮已删，整卡点击接线见 body）

    @ViewBuilder
    private var bottomRow: some View {
        if isAccessibilitySize {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                matchText
                waitingHintText
            }
        } else {
            HStack(spacing: AppSpacing.sm) {
                matchText
                Spacer(minLength: AppSpacing.sm)
                waitingHintText
            }
        }
    }

    /// 只读等待提示（T661）：点卡看详情、接单由承运方完成。
    /// 纯文字不加按钮，整卡点击回调与命中区不变。
    private var waitingHintText: some View {
        Text(L10n.text("matches.card.waitingHint"))
            .font(hintFont)
            .foregroundStyle(ink2)
            .multilineTextAlignment(.trailing)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// `96% match` 纯文字（T422 V10）：去胶囊底色，只留百分比字重区分层级。
    /// 颜色不表意——百分比本身就是信息，VoiceOver 经整卡朗读带出。
    private var matchText: some View {
        Text(candidate.matchText)
            .font(glass ? AppGlassType.t13.font.weight(.semibold) : AppFont.caption.weight(.semibold))
            .foregroundStyle(glass ? AppGlassColor.teal : AppColor.textSecondary)
            .padding(.horizontal, glass ? AppSpacing.sm + 2 : 0)
            .padding(.vertical, glass ? AppSpacing.xs : 0)
            .background {
                if glass {
                    // 复用已下沉的玻璃 chip 底（AppGlassControls，选中态 teal 柔底 + 1.5pt 描边）。
                    AppGlassChipBackground(isSelected: true)
                }
            }
    }

    // MARK: 行内错误

    private func inlineError(_ message: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
            Group {
                if glass {
                    // T862 玻璃档：图标走 AppGlyphView（将来换图标只改一处）。
                    AppGlyphView(.warning, size: 13, weight: .regular)
                        .foregroundStyle(AppGlassColor.danger)
                } else {
                    Image(systemName: "exclamationmark.triangle")
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                }
            }
            .accessibilityHidden(true)

            Text(message)
                .font(glass ? AppGlassType.t13.font : AppFont.caption)
                .foregroundStyle(glass ? AppGlassColor.danger : AppColor.danger)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: AppSpacing.xs)

            AppButton("Retry", style: .text, glass: glass, action: onRetry)
                .fixedSize(horizontal: true, vertical: false)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.text("a11y.candidate.requestFailed", [message]))
    }

    // MARK: 视觉参数

    /// 禁用态饱和度。不给 0：全灰会让车牌这类识别信息变难认。
    /// 取 0.45 与 VehicleSpecCard 一致——两张卡都在同一列表里出现，禁用观感要统一。
    /// 不用 0.4 的原因见 VehicleSpecCard：会撞门禁 G-04 的权重检测。
    private static let disabledSaturation: Double = 0.45
}

// MARK: - Previews（规格 §3.3.8 基线清单，每态一个）
//
// 预览里的数据是构造出来的展示样例，不参与业务判断。

private enum CandidateCardPreviewData {

    static let money = Money(cents: 18_900) ?? Money(cents: 0)!

    static let high = CandidateSummary(
        userId: "u-ar",
        displayName: "Arif Rahman",
        initials: "AR",
        vehicleModel: "Cold Van",
        plateNumber: "WQK 8184",
        matchPercent: 96,
        priceRM: money,
        etaMinutes: 18
    )

    static let low = CandidateSummary(
        userId: "u-mt",
        displayName: "Mira Tan",
        initials: "MT",
        vehicleModel: "Medium Cargo",
        plateNumber: "BKD 7120",
        matchPercent: 78,
        priceRM: Money(cents: 20_500) ?? money,
        etaMinutes: 35
    )

    static let requesting = CandidateSummary(
        userId: "u-dl",
        displayName: "Daniel Lee",
        initials: "DL",
        vehicleModel: "Mini Van",
        plateNumber: "VBL 2031",
        matchPercent: 82,
        priceRM: Money(cents: 16_800) ?? money,
        etaMinutes: 26,
        isRequesting: true
    )

    static let disabled = CandidateSummary(
        userId: "u-dl",
        displayName: "Daniel Lee",
        initials: "DL",
        vehicleModel: "Mini Van",
        plateNumber: "VBL 2031",
        matchPercent: 82,
        priceRM: Money(cents: 16_800) ?? money,
        etaMinutes: 26,
        disabledReason: "Time window does not match"
    )

    static let failed = CandidateSummary(
        userId: "u-ar",
        displayName: "Arif Rahman",
        initials: "AR",
        vehicleModel: "Cold Van",
        plateNumber: "WQK 8184",
        matchPercent: 96,
        priceRM: money,
        etaMinutes: 18,
        requestErrorMessage: "Could not send request. Check your connection."
    )
}

private struct CandidateCardPreviewStage<Content: View>: View {
    let content: Content
    var colorScheme: ColorScheme = .light
    var typeSize: DynamicTypeSize = .large

    init(
        colorScheme: ColorScheme = .light,
        typeSize: DynamicTypeSize = .large,
        @ViewBuilder content: () -> Content
    ) {
        self.content = content()
        self.colorScheme = colorScheme
        self.typeSize = typeSize
    }

    var body: some View {
        content
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
            .preferredColorScheme(colorScheme)
            .environment(\.dynamicTypeSize, typeSize)
    }
}

#Preview("Default 96%") {
    CandidateCardPreviewStage {
        CandidateCard(candidate: CandidateCardPreviewData.high) {}
    }
}

#Preview("Low match 78%") {
    CandidateCardPreviewStage {
        CandidateCard(candidate: CandidateCardPreviewData.low) {}
    }
}

#Preview("Loading（只锁按钮，卡片仍可读）") {
    CandidateCardPreviewStage {
        CandidateCard(candidate: CandidateCardPreviewData.requesting) {}
    }
}

#Preview("Disabled（附文字理由）") {
    CandidateCardPreviewStage {
        CandidateCard(candidate: CandidateCardPreviewData.disabled) {}
    }
}

#Preview("Error（卡片下方行内错误 + Retry）") {
    CandidateCardPreviewStage {
        CandidateCard(
            candidate: CandidateCardPreviewData.failed,
            onRequest: {},
            onRetry: {}
        )
    }
}

#Preview("Dark") {
    CandidateCardPreviewStage(colorScheme: .dark) {
        VStack(spacing: AppSpacing.sm) {
            CandidateCard(candidate: CandidateCardPreviewData.high) {}
            CandidateCard(candidate: CandidateCardPreviewData.low) {}
            CandidateCard(candidate: CandidateCardPreviewData.requesting) {}
        }
    }
}

#Preview("AX3（价格下移 / 按钮换行）") {
    CandidateCardPreviewStage(typeSize: .accessibility3) {
        CandidateCard(candidate: CandidateCardPreviewData.high) {}
    }
}
