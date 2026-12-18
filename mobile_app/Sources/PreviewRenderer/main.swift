// OnwayUIKit —— 组件画廊渲染器
//
// 用途：把全部组件 × 全部态渲染成 PNG，供设计评审看实物。
// 这不是设计稿，是真实 SwiftUI 代码的渲染结果——看到什么就是 App 里长什么样。
//
// 运行：swift run PreviewRenderer（在 mobile_app/ 下）

import SwiftUI
import AppKit
import OnwayUIKit
import OnwayDomain

// MARK: - 渲染工具

@MainActor
func render<V: View>(_ view: V, width: CGFloat, height: CGFloat, name: String) {
    let renderer = ImageRenderer(content:
        view.frame(width: width, height: height)
    )
    renderer.scale = 3.0

    guard let cg = renderer.cgImage else {
        print("✗ 渲染失败: \(name)")
        return
    }
    let rep = NSBitmapImageRep(cgImage: cg)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        print("✗ PNG 编码失败: \(name)")
        return
    }
    let dir = URL(fileURLWithPath: "../docs/design/preview")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent("\(name).png")
    try? data.write(to: url)
    print("✓ \(name).png  \(cg.width)×\(cg.height)")
}

/// 预览单元格：标签 + 内容
struct Cell<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(title)
                .font(AppFont.caption)
                .foregroundStyle(AppColor.textSecondary)
            content
        }
        .padding(AppSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
    }
}

/// 整页容器
struct Page<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            Text(title)
                .font(AppFont.titleLarge)
                .foregroundStyle(AppColor.textPrimary)
            content
        }
        .padding(AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.background)
    }
}

// MARK: - 主流程

@MainActor
func renderAll() {
    print("=== Onway 组件画廊渲染 ===")

    let money = Money(cents: 18900)!

    // ─────────────────────────────────────────────
    // 01 基础原语
    // ─────────────────────────────────────────────
    let primitives = Page("基础原语") {
        VStack(spacing: AppSpacing.md) {
            Cell("AppButton · primary") {
                AppButton("确认下单") {}
            }
            Cell("AppButton · secondary") {
                AppButton("再想想", style: .secondary) {}
            }
            Cell("AppButton · danger") {
                AppButton("取消订单", style: .danger) {}
            }
            Cell("AppButton · loading（自动禁用，防重复提交）") {
                AppButton("提交中", isLoading: true) {}
            }
            Cell("AppButton · disabled") {
                AppButton("已禁用", isEnabled: false) {}
            }
            Cell("AppTextField") {
                AppTextField(label: "邮箱地址", text: .constant("name@example.com"))
            }
            // T758：`errorMessage` 参数已删 —— 错误态由调用处 `Text` 承担，
            // 预览里直接画「字段 + 下方红字」这一真实形态，不再依赖组件内建展示。
            Cell("AppTextField · 错误态（行内错误贴字段下方）") {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    AppTextField(label: "邮箱地址", text: .constant("abc@"))
                    Text("邮箱格式不正确")
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                }
            }
            Cell("AppToggle") {
                AppToggle(label: "接收推送通知", isOn: .constant(true))
            }
            Cell("LoadingIndicator") {
                LoadingIndicator(style: .centered, label: "加载中")
            }
        }
    }
    render(primitives, width: 390, height: 1180, name: "01-primitives")

    // ─────────────────────────────────────────────
    // 02 状态胶囊（6 值全覆盖）
    // ─────────────────────────────────────────────
    let chips = Page("状态胶囊 · 六值") {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            ForEach(OrderStatus.allCases, id: \.self) { status in
                HStack {
                    StatusChip(status: status)
                    Spacer()
                    Text(status.rawValue)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)
                }
            }
            Divider()
            Cell("hasCandidates（不是第 7 个状态，是派生标记）") {
                StatusChip(status: .pending, hasCandidates: true)
            }
        }
    }
    render(chips, width: 390, height: 560, name: "02-status-chips")

    // ─────────────────────────────────────────────
    // 03 服务类型徽章
    // ─────────────────────────────────────────────
    let badges = Page("服务类型 · 五种") {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            ForEach(ServiceType.allCases, id: \.self) { type in
                HStack {
                    ServiceTypeBadge(type)
                    Spacer()
                }
            }
        }
    }
    render(badges, width: 390, height: 340, name: "03-service-badges")

    // ─────────────────────────────────────────────
    // 04 候选卡片（匹配结果页）
    // ─────────────────────────────────────────────
    let candidates = Page("候选卡片 · CandidateCard") {
        VStack(spacing: AppSpacing.md) {
            Cell("正常（96% match，可点 Request）") {
                CandidateCard(
                    candidate: CandidateSummary(
                        userId: "U-0002",
                        displayName: "Arif Rahman",
                        initials: "AR",
                        vehicleModel: "Cold Van",
                        plateNumber: "WQK 8184",
                        matchPercent: 96,
                        priceRM: Money(cents: 18900)!,
                        etaMinutes: 18,
                        isRequesting: false,
                        disabledReason: nil,
                        requestErrorMessage: nil
                    )
                ) {}
            }
            Cell("requesting（只锁按钮，卡片仍可看价格）") {
                CandidateCard(
                    candidate: CandidateSummary(
                        userId: "U-0003",
                        displayName: "Daniel Lee",
                        initials: "DL",
                        vehicleModel: "Mini Van",
                        plateNumber: "VBL 2031",
                        matchPercent: 82,
                        priceRM: Money(cents: 16800)!,
                        etaMinutes: 26,
                        isRequesting: true,
                        disabledReason: nil,
                        requestErrorMessage: nil
                    )
                ) {}
            }
            Cell("误差态（行内提示，不是 Toast）") {
                CandidateCard(
                    candidate: CandidateSummary(
                        userId: "U-0004",
                        displayName: "Mira Tan",
                        initials: "MT",
                        vehicleModel: "Medium Cargo",
                        plateNumber: "BKD 7120",
                        matchPercent: 78,
                        priceRM: Money(cents: 20500)!,
                        etaMinutes: 35,
                        isRequesting: false,
                        disabledReason: "已有其他承运方接受",
                        requestErrorMessage: "该订单已被接走"
                    )
                ) {}
            }
        }
    }
    render(candidates, width: 390, height: 640, name: "04-candidate-cards")

    // ─────────────────────────────────────────────
    // 05 订单卡片
    // ─────────────────────────────────────────────
    let orders = Page("订单卡片 · OrderCard") {
        VStack(spacing: AppSpacing.md) {
            Cell("寄件方视角") {
                OrderCard(
                    model: OrderCardModel(
                        orderId: "ORD-001",
                        cargoType: "Small Cargo",
                        serviceType: .express,
                        status: .delivered,
                        hasCandidates: false,
                        subtitle: "Delivered on Jun 27, 2026 16:22",
                        addressTitle: "Drop-off: Pavilion KL",
                        addressDetail: "Kuala Lumpur",
                        amountRM: Money(cents: 19490)!
                    )
                ) {}
            }
            Cell("承运方视角（金额带 + 号）") {
                OrderCard(
                    model: OrderCardModel(
                        orderId: "ORD-002",
                        cargoType: "Cold Van 4.2m",
                        serviceType: .express,
                        status: .inTransit,
                        hasCandidates: false,
                        subtitle: "Driver en route · ETA 24 min",
                        addressTitle: "Drop-off: Setia Alam",
                        addressDetail: "Selangor",
                        amountRM: Money(cents: 13860)!
                    ),
                    role: .carrier
                ) {}
            }
            Cell("PENDING + 有候选") {
                OrderCard(
                    model: OrderCardModel(
                        orderId: "ORD-003",
                        cargoType: "Mini Van",
                        serviceType: .sameDay,
                        status: .pending,
                        hasCandidates: true,
                        subtitle: "Waiting for carrier confirmation",
                        addressTitle: "Drop-off: Taman Mount Austin",
                        addressDetail: "Johor Bahru",
                        amountRM: Money(cents: 8640)!
                    )
                ) {}
            }
        }
    }
    render(orders, width: 390, height: 600, name: "05-order-cards")

    // ─────────────────────────────────────────────
    // 06 车辆规格卡
    // ─────────────────────────────────────────────
    let vehicle = Page("车辆规格 · VehicleSpecCard") {
        VStack(spacing: AppSpacing.md) {
            Cell("Cold Van 4.2m（三维区间容量）") {
                VehicleSpecCard(
                    selection: .constant(
                        VehicleSelection(
                            bodyClass: "Small",
                            lengthMeters: "4.2m",
                            modelName: "Cold Van 4.2m",
                            access: .side,
                            temperature: .cold
                        )
                    ),
                    state: .ready(
                        VehicleSpecCatalog(
                            bodyClasses: ["Motorcycle","Car","Small","4-Wheel","Mini Van","Van","Medium","Large","Iveco","Micro Cargo"],
                            lengthOptions: ["3.8m","5.2m","6.2m","6.8m"],
                            lengthRange: "3.8-4.3m",
                            loadRange: "1.5-2.0t",
                            volumeRange: "12.3-19.8m³",
                            modelNames: ["Cold Van 4.2m","Cold Van 5.2m"]
                        )
                    )
                )
            }
        }
    }
    render(vehicle, width: 390, height: 400, name: "06-vehicle-spec")

    // ─────────────────────────────────────────────
    // 07 地址输入行
    // ─────────────────────────────────────────────
    let addresses = Page("地址输入 · AddressInputRow") {
        VStack(spacing: AppSpacing.md) {
            Cell("取件点 P") {
                AddressInputRow(kind: .pickup, title: "Subang Jaya", subtitle: "Tap to edit pickup")
            }
            Cell("卸货点 D") {
                AddressInputRow(kind: .dropoff, title: "Kuala Lumpur", subtitle: "Drop-off area")
            }
        }
    }
    render(addresses, width: 390, height: 300, name: "07-address-rows")

    // ─────────────────────────────────────────────
    // 08 空态（两种必须区分）
    // ─────────────────────────────────────────────
    let empty = Page("空态 · 无匹配 vs 路线失败") {
        VStack(spacing: AppSpacing.md) {
            Cell("noMatch —— 业务结果为空，不可重试") {
                EmptyStateView(
                    variant: .noMatch,
                    title: "没有顺路的承运方",
                    message: "试试放宽时间或地点范围",
                    primaryAction: EmptyAction(title: "放宽条件") {}
                )
            }
            Cell("routeFailure —— 算不出来，可重试") {
                EmptyStateView(
                    variant: .routeFailure,
                    title: "路线服务暂时不可用",
                    message: "网络或服务异常，请稍后重试",
                    primaryAction: EmptyAction(title: "重试") {}
                )
            }
        }
    }
    render(empty, width: 390, height: 560, name: "08-empty-states")

    // ─────────────────────────────────────────────
    // 09 字体与色彩
    // ─────────────────────────────────────────────
    let typography = Page("字体层级 · 9 档全系统语义字号") {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("Display · largeTitle 34").font(AppFont.display)
            Text("Title Large · title2 22").font(AppFont.titleLarge)
            Text("Title · title3 20").font(AppFont.title)
            Text("Headline · headline 17 semibold").font(AppFont.headline)
            Text("Body · body 17 —— 正文基准").font(AppFont.body)
            Text("Callout · callout 16").font(AppFont.callout)
            Text("Subheadline · subheadline 15").font(AppFont.subheadline)
            Text("Caption · caption1 12").font(AppFont.caption)
            Text("Caption Small · caption2 11").font(AppFont.captionSmall)
        }
        .foregroundStyle(AppColor.textPrimary)
    }
    render(typography, width: 390, height: 460, name: "09-typography")

    let colors = Page("色彩 Token") {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(spacing: AppSpacing.sm) {
                Swatch("primary", AppColor.primary)
                Swatch("onPrimary", AppColor.onPrimary)
                Swatch("surface", AppColor.surface)
            }
            HStack(spacing: AppSpacing.sm) {
                Swatch("textPrimary", AppColor.textPrimary)
                Swatch("textSecondary", AppColor.textSecondary)
                Swatch("border", AppColor.border)
            }
            HStack(spacing: AppSpacing.sm) {
                Swatch("danger", AppColor.danger)
                Swatch("success", AppColor.success)
                Swatch("tileFill", AppColor.tileFill)
            }
            HStack(spacing: AppSpacing.sm) {
                Swatch("canvas", AppColor.canvas)
                Swatch("background", AppColor.background)
                Swatch("primary", AppColor.primary)
            }
        }
    }
    render(colors, width: 390, height: 480, name: "10-colors")

    print("=== 完成 ===")
}

struct Swatch: View {
    let name: String
    let color: Color

    init(_ name: String, _ color: Color) {
        self.name = name
        self.color = color
    }

    var body: some View {
        VStack(spacing: AppSpacing.xs) {
            RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous)
                .fill(color)
                .frame(height: 52)
                .overlay(
                    RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous)
                        .strokeBorder(AppColor.border, lineWidth: 1)
                )
            Text(name)
                .font(AppFont.captionSmall)
                .foregroundStyle(AppColor.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

@main
struct PreviewMain {
    static func main() async {
        await MainActor.run { renderAll() }
    }
}
