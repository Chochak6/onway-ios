import SwiftUI

// ═══════════════════════════════════════════════════════════════════════════
// DKBackdrop —— Liquid Glass 的可采样底
// ═══════════════════════════════════════════════════════════════════════════
//
// 为什么必须有这一层：
//
// iOS 26 的 `glassEffect` 是**折射**，不是半透明。它需要背后有可采样的
// 颜色差才显形。纯白底上放一块玻璃，渲染出来就是一个白色圆角矩形——
// 看起来和普通卡片一模一样，用户会说「这不是玻璃效果」。
//
// 之前是 3 个色斑（青 + 橙 + 蓝），那是错的：三个色相意味着背景自己在
// 抢戏，跟「颜色不承担区分职责」直接冲突。现在是 **1 个色相、2 个斑**：
//
//   · 单色相（青，与 accent 同源）
//   · 极低不透明度：亮色 7%，暗色 11%
//   · 大半径模糊 110，从左上到右下斜向排布
//
// 效果是「页面有一点温度，但你说不出它是什么颜色」。这正是 Grok 和
// Linear 那种背景的质感——它不参与信息表达。

struct DKBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            DK.Color2.canvas

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let strength: Double = scheme == .dark ? 0.16 : 0.12

                ZStack {
                    // 主斑：左上，最大
                    Circle()
                        .fill(DK.Color2.accent.opacity(strength))
                        .frame(width: w * 1.15)
                        .blur(radius: 110)
                        .offset(x: -w * 0.34, y: -h * 0.26)

                    // 副斑：右下，稍小，同色相
                    Circle()
                        .fill(DK.Color2.accent.opacity(strength * 0.8))
                        .frame(width: w * 0.95)
                        .blur(radius: 120)
                        .offset(x: w * 0.30, y: h * 0.30)
                }
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// 铺上可采样底。所有页面必须调用，否则玻璃会退化。
    func dkBackdrop() -> some View {
        self.background(DKBackdrop())
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// DKPage —— 页面骨架
// ═══════════════════════════════════════════════════════════════════════════
//
// 每一页都走这一层，不允许各页自己搭导航。理由：
//
//   · 25 个页面如果各写一遍导航栏，间距、标题字号、返回按钮位置必然不一致
//   · 大标题滚动变内联标题是 iOS 原生行为，手写会丢
//   · 页面左右边距统一在 DK.Space.page（20），改一处全站生效
//
// 用法：
//   DKPage(title: "Orders", subtitle: "3 active") {
//       DKCard { ... }
//   }

struct DKPage<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    /// 是否显示返回按钮（子页面用 true，Tab 根页用 false）
    var showsBack: Bool = false
    /// 导航栏右上角的操作按钮
    var trailing: [DKBarAction] = []
    @ViewBuilder var content: Content

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DK.Space.md) {
                // 大标题区（iOS 原生是导航栏的一部分，这里为了控制副标题
                // 的位置放在滚动内容顶部，配合 .navigationBarTitleDisplayMode(.inline)）
                if subtitle != nil {
                    Text(subtitle!)
                        .font(DK.Font2.meta)
                        .foregroundStyle(.secondary)
                        .padding(.top, -DK.Space.xs)
                }

                content
            }
            .padding(.horizontal, DK.Space.page)
            // 底部要留出 iOS 26 浮动 Tab Bar 的高度。
            // 之前只留 40，最后一句话被 Tab Bar 压住——滚动到底也露不出来。
            .padding(.bottom, 96)
        }
        .scrollIndicators(.hidden)
        // Form / List 的默认底色会盖住 backdrop，必须关掉
        .scrollContentBackground(.hidden)
        .background(DKBackdrop())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if showsBack {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: DKIcon.Nav.back)
                    }
                }
            }
            ForEach(trailing) { action in
                ToolbarItem(placement: .topBarTrailing) {
                    Button { } label: {
                        Image(systemName: action.icon)
                    }
                }
            }
        }
    }
}

struct DKBarAction: Identifiable {
    let id = UUID()
    let icon: String
}

// ═══════════════════════════════════════════════════════════════════════════
// DKCard —— 唯一的卡片容器
// ═══════════════════════════════════════════════════════════════════════════
//
// 全 App 只有一种卡片。不嵌套卡片（卡片里不再套卡片），层次靠间距和字号。

struct DKCard<Content: View>: View {
    var padding: CGFloat = DK.Space.md
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DK.Space.sm) {
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Liquid Glass 卡片：这是 iOS 26 的原生材质，不是半透明白底。
        // 玻璃需要背后有可采样色差才显形（见 DKBackdrop），所以页面底色
        // 必须铺 DKBackdrop，不能是纯白。
        //
        // 只作用在背景层：直接对整块内容用 .glassEffect 会把卡内的高对比填充
        // （主按钮、深色胶囊）一起冲淡，看起来像全部禁用。
        .background {
            RoundedRectangle(cornerRadius: DK.Radius.card, style: .continuous)
                .fill(.clear)
                .glassEffect(.regular, in: .rect(cornerRadius: DK.Radius.card))
        }
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// 共用行组件
// ═══════════════════════════════════════════════════════════════════════════

/// 图标 + 标题/副标题 + 右侧值的标准行。列表页全用它。
struct DKRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    var valueIcon: String? = nil
    var tint: Color = .primary
    var chevron: Bool = false

    var body: some View {
        HStack(spacing: DK.Space.sm) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(DK.Color2.tileFill, in: RoundedRectangle(cornerRadius: DK.Radius.tile, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(DK.Font2.body)
                    .foregroundStyle(.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(DK.Font2.meta)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: DK.Space.xs)

            if let value {
                HStack(spacing: 4) {
                    if let valueIcon {
                        Image(systemName: valueIcon)
                            .font(.system(size: 12, weight: .medium))
                    }
                    Text(value)
                        .font(DK.Font2.sub)
                }
                .foregroundStyle(.secondary)
            }

            if chevron {
                Image(systemName: DKIcon.Nav.forward)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
    }
}

/// 状态胶囊：图标 + 文字，中性底。区分靠图标形状。
struct DKStatusPill: View {
    let status: DKStatus
    var hasCandidates: Bool = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: DKIcon.status(status))
                .font(.system(size: 11, weight: .semibold))
            Text(status.label)
                .font(DK.Font2.tag)
        }
        .foregroundStyle(DKIcon.statusTint(status))
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(DK.Color2.tileFill, in: Capsule(style: .continuous))
    }
}

/// 服务类型标识：小图标 + 文字，弱化处理，不做胶囊。
struct DKServiceTag: View {
    let service: DKService

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: DKIcon.service(service))
                .font(.system(size: 10, weight: .semibold))
            Text(service.label)
                .font(DK.Font2.meta)
        }
        .foregroundStyle(.secondary)
    }
}

/// 主按钮。文字色（不是品牌色）——这是 Grok 的做法，也是调研里最省色的方案。
struct DKPrimaryButton: View {
    let title: String
    var icon: String? = nil
    var style: Style = .filled

    enum Style { case filled, tinted, plain }

    var body: some View {
        HStack(spacing: DK.Space.xs) {
            if let icon {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold))
            }
            Text(title).font(DK.Font2.body.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 15)
        .foregroundStyle(style == .filled ? Color(.systemBackground) : DK.Color2.accent)
        .background {
            switch style {
            case .filled:
                Capsule(style: .continuous).fill(Color.primary)
            case .tinted:
                Capsule(style: .continuous).fill(DK.Color2.accentSoft)
            case .plain:
                Capsule(style: .continuous).strokeBorder(DK.Color2.hairline, lineWidth: 1)
            }
        }
        .contentShape(Capsule(style: .continuous))
    }
}

/// 区块标题。比正文大一号、加粗，上下留白。
struct DKSectionHeader: View {
    let title: String
    var action: String? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(DK.Font2.section)
            Spacer()
            if let action {
                Text(action)
                    .font(DK.Font2.sub)
                    .foregroundStyle(DK.Color2.accent)
            }
        }
        .padding(.top, DK.Space.xs)
    }
}

/// 空态 / 错误态 / 加载态的统一外壳。
struct DKStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var tint: Color = .secondary

    var body: some View {
        VStack(spacing: DK.Space.sm) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(tint)
            Text(title)
                .font(DK.Font2.section)
                .multilineTextAlignment(.center)
            Text(message)
                .font(DK.Font2.sub)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let actionTitle {
                Text(actionTitle)
                    .font(DK.Font2.body.weight(.medium))
                    .foregroundStyle(DK.Color2.accent)
                    .padding(.top, DK.Space.xxs)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DK.Space.xxl)
        .padding(.horizontal, DK.Space.md)
    }
}

/// 键值对行（详情页用）。
struct DKKeyValue: View {
    let label: String
    let value: String
    var icon: String? = nil
    var valueTint: Color = .primary

    var body: some View {
        HStack {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                Text(label)
                    .font(DK.Font2.sub)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(value)
                .font(DK.Font2.sub.weight(.medium))
                .foregroundStyle(valueTint)
                .multilineTextAlignment(.trailing)
        }
    }
}
