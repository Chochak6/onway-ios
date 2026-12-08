import SwiftUI

// B10 取消确认 —— `/orders/:orderId` 上的模态
// 层次：标题 → 后果说明（不可逆 / 谁受影响）→ 两个按钮
// 关键：这是破坏性操作，主按钮**不能**用品牌色，要用危险色且文案说清后果

struct B10CancelScreen: View {
    var body: some View {
        ZStack {
            DKBackdrop()
            // 压暗底层，模拟模态
            Color.black.opacity(0.28).ignoresSafeArea()

            VStack {
                Spacer()
                VStack(alignment: .leading, spacing: DK.Space.md) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Cancel this order?")
                            .font(DK.Font2.title)
                        Text("GP-2614 · Small parcel")
                            .font(DK.Font2.sub)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: DK.Space.xs) {
                        bullet("The carrier is already on the way to pick up.",
                               icon: DKIcon.Field.info)
                        bullet("This cannot be undone. You would need to publish a new request.",
                               icon: "arrow.counterclockwise")
                        bullet("Repeated cancellations can affect your rating.",
                               icon: "star.fill")
                    }

                    // 取消原因：不给原因就不让取消，这是产品规则
                    VStack(alignment: .leading, spacing: DK.Space.xxs) {
                        Text("Reason").font(DK.Font2.meta).foregroundStyle(.secondary)
                        HStack {
                            Text("Changed my mind").font(DK.Font2.body)
                            Spacer()
                            Image(systemName: DKIcon.Nav.forward)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, DK.Space.sm)
                        .padding(.vertical, 11)
                        .background(DK.Color2.tileFill,
                                    in: RoundedRectangle(cornerRadius: DK.Radius.control,
                                                         style: .continuous))
                    }

                    VStack(spacing: DK.Space.xs) {
                        // 危险动作：填充用危险色，不是品牌色
                        Text("Cancel order")
                            .font(DK.Font2.body.weight(.semibold))
                            .foregroundStyle(Color(.systemBackground))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(DK.Color2.danger, in: Capsule(style: .continuous))

                        Text("Keep order")
                            .font(DK.Font2.body.weight(.semibold))
                            .foregroundStyle(DK.Color2.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                    }
                }
                .padding(DK.Space.lg)
                .background {
                    RoundedRectangle(cornerRadius: DK.Radius.sheet, style: .continuous)
                        .fill(.clear)
                        .glassEffect(
                            .regular.tint(Color(.systemBackground).opacity(0.9)),
                            in: .rect(cornerRadius: DK.Radius.sheet)
                        )
                }
                .padding(.horizontal, DK.Space.sm)
                .padding(.bottom, DK.Space.lg)
            }
        }
    }

    private func bullet(_ text: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: DK.Space.xs) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.tertiary)
                .frame(width: 16)
                .padding(.top, 2)
            Text(text)
                .font(DK.Font2.sub)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
