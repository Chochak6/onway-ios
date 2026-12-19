// OnwayUIKit —— 业务组件：状态胶囊
//
// 规格来源：COMPONENTS.md §3.1（StatusChip）
// 色值权威：DESIGN-SYSTEM.md §6.1（六状态胶囊规格）/ §6.3（hasCandidates 标记）
//
// ─────────────────────────────────────────────────────────────────────────
// 为什么 status 必须是 OrderStatus 枚举，而不是 String
// ─────────────────────────────────────────────────────────────────────────
// 截图里出现过 `Completed`（p122、p133）与 `In Service`（p122、p133）两个词。
// 它们**不是**状态：`Completed` 已被 W4 裁定改名为 `DELIVERED`，`In Service` 对应
// `IN_TRANSIT`。如果这个参数是 String，任何页面都可以把废弃词传进来，编译期无法
// 阻止，只能靠人眼审查与正则门禁去抓——历史上已经漏过多次。
//
// 收成 `OrderStatus` 之后，`Completed` / `In Service` / `Matched` 在**类型层面
// 就构造不出来**：它们不是枚举 case。这是防废弃状态词的最终防线。
//
// 全 5 态里 4 个 N/A（纯展示组件）：
// - default   按 6 值取文字与底色
// - loading   N/A —— 状态是已提交事实，不存在「加载中的状态」
// - disabled  N/A —— 纯展示，不可交互
// - error     N/A —— 状态本身不是错误
// - empty     N/A —— 状态必有值

import SwiftUI
import OnwayDomain

public struct StatusChip: View {

    // MARK: - 输入

    /// 六值状态枚举。**不接受 String**，也不接受 `Matched`。
    private let status: OrderStatus

    /// 是否有候选。默认 false。
    ///
    /// 只对 `PENDING` 生效——订单仍是 PENDING，系统已算出候选时附加的旁挂提示。
    /// 它不是第 7 个状态，**不代表任何流转**，也不参与筛选（DESIGN-SYSTEM §6.3）。
    private let hasCandidates: Bool
    /// T858 玻璃重设计：L4 软玻璃胶囊 + AppGlyphView 状态图标；默认 `false` 旧外观不变。
    private let glass: Bool

    // MARK: - 尺寸（跟随 Dynamic Type）

    /// 候选圆点基准 12pt。必须 `@ScaledMetric`——写死会让大字号下圆点与
    /// 放大后的 `New matches` 文字不成比例（DESIGN-SYSTEM §6.2.1）。
    @ScaledMetric(relativeTo: .caption) private var dotSize: CGFloat = 12

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // MARK: - 初始化

    public init(status: OrderStatus, hasCandidates: Bool = false, glass: Bool = false) {
        self.status = status
        self.hasCandidates = hasCandidates
        self.glass = glass
    }

    // MARK: - 视图

    public var body: some View {
        Group {
            if isAccessibilitySize {
                // AX3：标记换行到胶囊下方，不横向挤压胶囊（§3.1.7）
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    pill
                    candidateMarkIfNeeded
                }
            } else {
                HStack(spacing: AppSpacing.xs) {
                    pill
                    candidateMarkIfNeeded
                }
            }
        }
        // 胶囊与标记合成一个朗读单元，VoiceOver 不会把「Picked up」和
        // 「New matches」念成两段互不相关的信息
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    // MARK: - 胶囊本体

    @ViewBuilder
    private var pill: some View {
        if glass {
            glassPill
        } else {
            classicPill
        }
    }

    /// 旧外观（与加 `glass` 参数前逐字一致）。
    private var classicPill: some View {
        HStack(spacing: 5) {
            // 状态的区分交给**图标形状**，不交给颜色。
            // 六个符号轮廓完全不同（钟 / 勾 / 箱 / 车 / 印章 / 八角），
            // 色觉障碍用户也能分——原来 PICKED_UP 与 IN_TRANSIT 只靠琥珀色
            // 深浅区分，那是分辨不出来的。
            Image(systemName: icon)
                .font(.system(size: 11, weight: AppIcon.weightSmall))
                .accessibilityHidden(true)
            // HTML v3：12pt Semibold（caption2 11pt → caption 12pt + semibold）。
            Text(label)
                .font(AppFont.caption.weight(.semibold))
        }
        .foregroundStyle(palette.foreground)
        // HTML v3：`padding: 4×10pt · radius: .capsule`，高度由内容撑开。
        // **禁止固定高度**——AX 大字号会把文字裁掉（§6.2）。
        .padding(.vertical, AppSpacing.xs)
        .padding(.horizontal, 10)
        .background(Capsule(style: .continuous).fill(palette.background))
    }

    /// T858 玻璃状态胶囊：L4 软玻璃底 + 1pt 玻璃描边；语义色沿用旧三档（delivered=ok、
    /// cancelled=ink3、其余 ink2），图标走 AppGlyphView（无对应语义的旧符号回退原 SF Symbol）。
    private var glassPill: some View {
        HStack(spacing: 5) {
            AppGlassGlyph(symbol: icon, size: 11, weight: AppIcon.weightSmall)
                .accessibilityHidden(true)
            Text(label)
                .appGlassType(.t13)
                .fontWeight(.semibold)
        }
        .foregroundStyle(glassForeground)
        .padding(.vertical, AppSpacing.xs)
        .padding(.horizontal, 10)
        .glassSurface(.soft, radius: AppRadius.capsule)
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(AppGlassColor.glassBorder,
                              lineWidth: AppGlassControlMetrics.hairline)
        }
    }

    private var glassForeground: Color {
        switch status {
        case .delivered:
            return AppGlassColor.ok
        case .cancelled:
            return AppGlassColor.ink3
        case .pending, .accepted, .pickedUp, .inTransit:
            return AppGlassColor.ink2
        }
    }

    // MARK: - 候选标记

    @ViewBuilder
    private var candidateMarkIfNeeded: some View {
        if showsCandidateMark {
            HStack(spacing: AppSpacing.xs) {
                Circle()
                    .fill(AppColor.info)
                    .frame(width: dotSize, height: dotSize)
                    .accessibilityHidden(true)
                Text(L10n.text("common.newMatches"))
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.info)
            }
        }
    }

    /// 只有 `PENDING` 才可能带候选：订单被接受之后 is 由 carrier 接手，
    /// 候选列表随之消失。其它状态即便上游传了 true 也不显示。
    private var showsCandidateMark: Bool {
        StatusChip.showsCandidateMark(status: status, hasCandidates: hasCandidates)
    }

    // MARK: - 六值文字
    //
    // `PICKED_UP` 与 `IN_TRANSIT` 同属琥珀色系，**必须靠文字区分，不能靠颜色深浅**
    // ——色觉障碍用户完全分不出两种琥珀。所以这里写全 `Picked up` / `In transit`，
    // 不缩写、不做大小写变体（DESIGN-SYSTEM §6.4）。

    private var label: String {
        StatusChip.label(for: status)
    }

    private var accessibilityLabel: String {
        StatusChip.accessibilityLabel(status: status, hasCandidates: hasCandidates)
    }

    // MARK: - 可单测的纯逻辑
    //
    // 为什么抽成 `static func` 而不是留在 `private var`：
    // 这 3 条规则是**整组组件里最容易被改回去的地方**——
    // ① `Picked up` 被缩成 `Picked`、② `hasCandidates` 被放开到所有状态、
    // ③ 无障碍标签丢掉 `New matches available`。
    // 留成 private var 的话，只能靠看快照图发现，而快照要等 Tests/ 有了归属才能跑。
    // 抽成 static 纯函数后，用一行 `#expect(StatusChip.label(for: .pickedUp) == "Picked up")`
    // 就能钉死，且不需要渲染、毫秒级完成。

    /// 六值 → UI 文字。与 DESIGN-SYSTEM §6.1 的表格逐行对应。
    static func label(for status: OrderStatus) -> String {
        switch status {
        case .pending:   return "Pending"
        case .accepted:  return "Accepted"
        case .pickedUp:  return "Picked up"
        case .inTransit: return "In transit"
        case .delivered: return "Delivered"
        case .cancelled: return "Cancelled"
        }
    }

    /// 只有 `PENDING` 才显示候选标记；其它状态上游传 true 也不显示（§6.3）。
    static func showsCandidateMark(status: OrderStatus, hasCandidates: Bool) -> Bool {
        hasCandidates && status == .pending
    }

    /// VoiceOver 文案。状态词必须念出来；带候选时附加提示（§6.3 无障碍）。
    static func accessibilityLabel(status: OrderStatus, hasCandidates: Bool) -> String {
        var text = "Status: \(label(for: status))"
        if showsCandidateMark(status: status, hasCandidates: hasCandidates) {
            text += ", New matches available"
        }
        return text
    }

    // MARK: - 取色
    //
    // ⚠️ 已知 token 缺口（已提 req 给 Lead，Tokens/ 不在本任务 allowed_files）：
    //
    // DESIGN-SYSTEM §6.1 给了 6 组**成对的胶囊底色 + 文字色**（如 ACCEPTED
    // `#DBEAFE`/`#1D4ED8`、DELIVERED `#DCFCE7`/`#15803D`），但 §1 的 13 个色彩 token
    // 里没有这 6 个胶囊底色，AppColor 也没有。组件不允许写 hex（§5.3 打回项 1）。
    //
    // **已定稿**：底色统一走 AppColor.tileFill，语义只由图标形状 + 三档前景色承载。
    // §6.1 那张六色胶囊表已作废（T31 七产品调研推翻了它）。
    //
    // 文字色逐值核对过 §6.1：ACCEPTED = `info`、DELIVERED = `success`、
    // PENDING/CANCELLED = `textSecondary`，与规格给的值相同。
    // PICKED_UP / IN_TRANSIT 同取 `progress`（琥珀）——这正是 §6.4 的映射，
    // 两者靠文字区分。

    /// 前景色只有**三档**，不是六档。
    ///
    /// 绝大多数状态是中性灰，只有「完成」带绿、「作废」更弱。
    /// 理由见 AppColor 顶部：颜色不承担区分职责，区分交给图标形状。
    private var palette: Palette {
        // 巡检裁定（PDF 为准）：六态统一中性底 tileFill，靠图标+文字区分，
        // HTML §20「语义分色」判为文档错误——不按六色胶囊改（T520 此前已试，
        // 现回退）。前景仍三档：delivered=success，其余 textSecondary，cancelled=textDisabled。
        switch status {
        case .delivered:
            return Palette(foreground: AppColor.success, background: AppColor.tileFill)
        case .cancelled:
            return Palette(foreground: AppColor.textDisabled, background: AppColor.tileFill)
        case .pending, .accepted, .pickedUp, .inTransit:
            return Palette(foreground: AppColor.textSecondary, background: AppColor.tileFill)
        }
    }

    private struct Palette {
        let foreground: Color
        let background: Color
    }

    /// 六值 → 图标名。与 AppIcon.symbol(for:) 同源，抽一层只是为了可单测。
    private var icon: String {
        StatusChip.icon(for: status)
    }

    static func icon(for status: OrderStatus) -> String {
        AppIcon.symbol(for: status)
    }

    private var isAccessibilitySize: Bool {
        dynamicTypeSize >= .accessibility1
    }
}

// MARK: - Previews
//
// 基线清单（§3.1.8）：六值各一张 + pending_hasCandidates + all_dark + pending_ax3。
// Preview 只能肉眼验，**不等于** snapshot 基线；自动基线待 Tests/OnwayUIKitTests
// 有了归属后补（已提 req）。

#Preview("Pending") {
    StatusChip(status: .pending)
        .padding()
        .background(AppColor.background)
}

#Preview("Accepted") {
    StatusChip(status: .accepted)
        .padding()
        .background(AppColor.background)
}

#Preview("Picked up") {
    StatusChip(status: .pickedUp)
        .padding()
        .background(AppColor.background)
}

#Preview("In transit") {
    StatusChip(status: .inTransit)
        .padding()
        .background(AppColor.background)
}

#Preview("Delivered") {
    StatusChip(status: .delivered)
        .padding()
        .background(AppColor.background)
}

#Preview("Cancelled") {
    StatusChip(status: .cancelled)
        .padding()
        .background(AppColor.background)
}

#Preview("Pending + hasCandidates") {
    StatusChip(status: .pending, hasCandidates: true)
        .padding()
        .background(AppColor.background)
}

#Preview("All six · dark") {
    VStack(alignment: .leading, spacing: AppSpacing.sm) {
        StatusChip(status: .pending)
        StatusChip(status: .accepted)
        StatusChip(status: .pickedUp)
        StatusChip(status: .inTransit)
        StatusChip(status: .delivered)
        StatusChip(status: .cancelled)
    }
    .padding()
    .background(AppColor.background)
    .preferredColorScheme(.dark)
}

#Preview("AX3 + hasCandidates") {
    // AX3 下标记换行到胶囊下方，不横向挤压胶囊
    StatusChip(status: .pending, hasCandidates: true)
        .padding()
        .background(AppColor.background)
        .environment(\.dynamicTypeSize, .accessibility3)
}
