// OnwayUI —— B10 取消订单二次确认（M-05-05）
//
// 规格来源：
// - DesignPreview/DesignPreview/Screens/B10CancelScreen.swift（95 行）
// - docs/product/MODULES/M-05-管理我的寄件.md §M-05-05
// - docs/api/BACKEND-SPEC.md §7.9（取消接口：`reason` 可选、≤200 字符）
//
// ─────────────────────────────────────────────────────────────────
// 为什么必须二次确认，而不是「点了就取消」
// ─────────────────────────────────────────────────────────────────
//
// 取消是**不可撤销**的：订单进 CANCELLED 之后没有回头路，用户只能重新发布一条。
// M-05-05 明确要求确认弹窗。详情页那个 `Cancel order` 按钮只负责把这张抽屉拉起来，
// 真正的取消动作发生在这里 —— 中间多一次点击，是给「手滑」留的止损位。
//
// ─────────────────────────────────────────────────────────────────
// 入口条件不在这里判
// ─────────────────────────────────────────────────────────────────
//
// 「能不能取消」由 `OrderDetail.canCancel` 决定（详情页只在那为 true 时才显示入口）。
// 本文件不去猜状态机 —— 否则改规则时要改两处，漏掉的那处不报错。
// 这里唯一用到状态的地方是**说哪句话**：已接单时多一句
// 「承运方已经在去取件的路上」，未接单时不该说这句（那是假的）。
//
// ─────────────────────────────────────────────────────────────────
// 原因为什么默认选中一项
// ─────────────────────────────────────────────────────────────────
//
// 权威 §7.9 里 `reason` 是**可选**（≤200 字符）。而设计稿画了原因选择。
// 两者不冲突的做法：默认选中 `Changed my mind`，用户可以直接提交。
// 强制必选会把一个可选字段变成拦路石 —— 用户只是想取消，不想先做选择题。

import SwiftUI
import OnwayDomain
import OnwayUIKit

// MARK: - 取消原因

/// 取消原因。预设选项，不是自由文本。
///
/// 为什么用枚举而不是让调用方传 String：
///   · 文案要进 L10n，自由文本就绕过了本地化；
///   · 后端 `reason` 虽是可选的自由串，但产品要统计「为什么取消」，
///     固定枚举才能在报表里分组；「其它」留一个兜底就够。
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
    ///
    /// 用位置参数 `%1$@`/`%2$@` 而不是字符串拼接：不同语言里
    /// 「单号 · 货物」的顺序可能反过来，拼接会把语序写死在代码里。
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
///
/// 注意：**标题不在这里**。「Cancel this order?」由 `AppSheetConfig.title` 渲染
/// （`AppSheet` 的头部），内容层再画一遍就会在同一屏出现两次同一句话。
/// 所以这里的起点是订单摘要那一行。
public struct CancelOrderContent: View {

    private let orderId: String
    private let cargoName: String
    private let status: OrderStatus
    /// 选中项。用 `Binding` 而不是「值 + 回调」：`AppPicker` 的 API 就是
    /// `selection: Binding<Value>`，再包一层回调等于替组件改壳。
    /// 无状态性不受影响 —— 值由外壳持有，快照传 `.constant(...)` 即可。
    @Binding private var reason: CancelOrderReason
    /// 确认回调带**用户所选原因**（T538，见下方 init 注释）：宿主只应消费
    /// 这一份；内容层自己的 `$reason` 是选中态的真源，不许宿主再持一份平行的。
    private let onConfirm: (CancelOrderReason) -> Void
    private let onKeep: () -> Void

    /// - Parameters:
    ///   - orderId: 订单号，显示在摘要行
    ///   - cargoName: 货物摘要
    ///   - status: **只用来决定说哪句后果说明**（已接单时多一句），不参与能否取消的判定
    ///   - reason: 当前选中的原因（由外壳持有）
    ///   - onConfirm: 「Cancel order」——真正的取消动作。参数是**抽屉内所选
    ///     原因**（T538）：此前是 `() -> Void`，所选理由传不出来，宿主只能
    ///     用自己另一份 `$cancelReason` 发请求——两份可能不一致，这正是
    ///     T509「选了 Incorrect details、时间线却显示 Plans have changed」
    ///     的结构性来源。现在所选值随确认一起交回，宿主只用这一份。
    ///   - onKeep: 「Keep order」——关闭抽屉，什么都不做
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
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            // 标题区只留一行摘要（单号 · 货物）。标题「Cancel this order?」由抽屉头渲染，
            // 这里不再堆说明——后果说明收成下方一行弱提示（T452 重做）。
            Text(CancelOrderCopy.summary(orderId: orderId, cargo: cargoName))
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)
                .lineLimit(1)

            consequenceSection
            reasonSection
            actionSection
        }
    }

    // MARK: 后果说明

    /// 一行弱提示（T452）：不可逆 + 已接单提醒 + 评分警告并成一行 caption 弱色。
    /// ACCEPTED 时把「承运方已在路上」放在最前（与本单关系最直接），
    /// 判定仍只看 `status == .accepted`，PENDING 不显那句（假话）。
    private var consequenceSection: some View {
        Text(consequenceText)
            .font(AppFont.caption)
            .foregroundStyle(AppColor.textSecondary)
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

    /// 原因四选一：行内单选列表（T452），默认选中 `.planChanged` 可直接提交。
    /// 用库内行组件 `AppListRow` 包 Button 渲染：标题 = 原因文案，
    /// 选中行右侧出 checkmark（`AppIcon.Confirm`），字号/底托/行高全走组件。
    /// 无「未选」态——默认项就是可提交项，不必再点开 Picker 二次选择。
    private var reasonSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(CancelOrderCopy.reasonLabel)
                .font(AppFont.subheadline)
                .foregroundStyle(AppColor.textSecondary)

            ForEach(CancelOrderReason.allCases, id: \.self) { option in
                reasonRow(option)
            }
        }
    }

    private func reasonRow(_ option: CancelOrderReason) -> some View {
        let isSelected = reason == option
        return Button {
            reason = option
        } label: {
            AppListRow(
                // 左槽图标四行统一 info（底托对齐文字列）；选中态由右侧 confirm 对勾
                // 表达（value 须非 nil 勾才渲染，见 AppListRow 实现），不靠颜色单独编码。
                symbol: AppIcon.Field.info,
                title: option.title,
                value: isSelected ? "" : nil,
                valueSymbol: isSelected ? AppIcon.Field.confirm : nil,
                tint: isSelected ? AppColor.primary : AppColor.textSecondary,
                announcesAsButton: true
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: 操作

    private var actionSection: some View {
        VStack(spacing: AppSpacing.sm) {
            // 破坏性主操作：实心 danger 底。
            // 用 `.danger` 而不是 `.secondary`，是因为 `AppButton.Style` 的注释里
            // 明确定义 `.danger` = 「立即执行且不可撤销的主操作（取消订单）」。
            AppButton(CancelOrderCopy.confirm, style: .danger) {
                // 所选原因随确认一起交回（T538）：宿主只用这一个值发请求，
                // 不再另持 `$cancelReason` 平行状态——两份状态就是 T509
                // 「界面选了 Incorrect details、仓储/时间线却是另一条」的来源。
                onConfirm(reason)
            }

            // 退出路径必须显眼且是文字形态：用户改主意时不该再面对一个红块。
            AppButton(CancelOrderCopy.keep, style: .text) {
                onKeep()
            }
        }
    }
}

// MARK: - 外壳（挂在调用方视图上的抽屉）

/// B10 抽屉的修饰器。
///
/// **为什么是 `ViewModifier` 而不是一个 `XxxSheet: View`**：
///
///   1. `AppSheet` 本身就是一个 `.sheet` 修饰器（`View.appSheet(...)`），
///      包成一个 View 只能得到一个「零尺寸宿主 + 弹层」的空壳 —— 那个
///      View 自己画不出任何东西。
///   2. 门禁 G-16 要求「每个 View 至少 2 张像素基线」。这样的宿主拍出来
///      永远是纯背景（`ImageRenderer` 渲染不出 `.sheet` 内容），
///      挂基线等于挂一个永远绿的假测试 —— 那比没有测试更糟。
///   3. 真正的视觉全部在 `CancelOrderContent` 里，它已经有基线看守。
///
/// 用法（在详情页里）：
///
/// ```swift
/// @State private var showsCancelSheet = false
///
/// OrderDetailContent(detail: detail, onCancel: { showsCancelSheet = true })
///     .cancelOrderSheet(
///         isPresented: $showsCancelSheet,
///         orderId: detail.orderId,
///         cargoName: detail.cargoName,
///         status: detail.status,
///         onConfirm: { /* 调仓储取消 */ },
///         onKeep: {}
///     )
/// ```
private struct CancelOrderSheetModifier: ViewModifier {

    @Binding var isPresented: Bool

    let orderId: String
    let cargoName: String
    let status: OrderStatus
    /// 带所选原因（T538）：修饰器把内部 `@State reason` 的当前值传出，
    /// 宿主据此发请求并记时间线——全链只有这一份原因取值。
    let onConfirm: (CancelOrderReason) -> Void
    let onKeep: () -> Void

    /// 选中项由修饰器持有，**每次重新打开都回到默认值** ——
    /// 用户这一单可能因为 A 取消、下一单因为 B，不该继承上一次的选择。
    @State private var reason: CancelOrderReason = .default

    func body(content: Content) -> some View {
        content.appSheet(
            isPresented: $isPresented,
            config: AppSheetConfig(
                title: CancelOrderCopy.title,
                // 内容量固定（2–3 条说明 + 一个选择器 + 两个按钮），
                // `.medium` 一屏放得下；AX 大字号时 AppSheet 自己会切 `.large`。
                detents: [.medium, .large]
            ),
            onClose: {
                // 下拉关闭等同于「保留订单」：什么都没发生，通知调用方即可。
                onKeep()
            }
        ) {
            CancelOrderContent(
                orderId: orderId,
                cargoName: cargoName,
                status: status,
                reason: $reason,
                onConfirm: { selected in
                    // selected 就是上面的 $reason 当前值（同一份绑定），原样透传。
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
    ///
    /// - Parameters:
    ///   - isPresented: 显隐。由详情页在 `canCancel` 为 true 时才可能置 true ——
    ///     「能不能取消」不在这个文件里判（唯一真源是 `OrderDetail.canCancel`）
    ///   - orderId / cargoName: 摘要行 `GP-2614 · Small parcel`
    ///   - status: **只用来决定说哪句后果说明**（已接单多一句），不参与能否取消的判定
    ///   - onConfirm: 用户点了「Cancel order」，参数是抽屉内所选原因
    ///     （T538）。真正的取消请求由调用方发，且只能用这一个值——调用方
    ///     不要再持一份平行的 `cancelReason` 状态（两份可能不一致）。
    ///   - onKeep: 用户点了「Keep order」或下拉关掉抽屉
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
