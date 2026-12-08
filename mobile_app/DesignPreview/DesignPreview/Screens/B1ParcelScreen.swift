import SwiftUI

// B1 包裹信息 —— `/send/parcel`
// 层次：进度条 → 货物类型（横向图标选择）→ 名称/重量/尺寸 → 下一步
// 关键：货物类型用**图标 + 文字**，不用彩色 chip

struct B1ParcelScreen: View {
    @State private var kind = 1
    @State private var name = "Birthday gift"
    @State private var weight = "2.0"
    @State private var size = "Medium"

    // 符号名统一走 DKIcon —— 写死在这里的字符串不会有任何检查，
    // 写错编译通过、运行时渲染成空白（"documents" 就踩过这个坑）。
    private let kinds: [(String, String)] = [
        (DKIcon.Cargo.documents, "Documents"),
        (DKIcon.Cargo.parcel, "Parcel"),
        (DKIcon.Cargo.box, "Box"),
        (DKIcon.Cargo.fragile, "Fragile"),
    ]

    private func fieldRow<C: View>(icon: String, label: String,
                                   @ViewBuilder value: () -> C) -> some View {
        HStack(spacing: DK.Space.xs) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.tertiary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(DK.Font2.meta).foregroundStyle(.secondary)
                value()
            }
        }
        .padding(.vertical, 2)
    }

    var body: some View {
        DKPage(title: "Parcel details", subtitle: "Step 1 of 4", showsBack: true) {
            DKStepBar(current: 1)

            // —— 货物类型：4 格等宽图标选择 ——
            //
            // 用 LazyVGrid 的 4 个等分列，不用 HStack。HStack 会按内容宽度分配，
            // 长标签（Documents）会把那一格撑窄、其余挤开，四格宽度不一致。
            // 等宽只能靠显式列定义保证。
            VStack(alignment: .leading, spacing: DK.Space.xs) {
                Text("What are you sending?")
                    .font(DK.Font2.section)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DK.Space.xs),
                                         count: 4),
                          spacing: DK.Space.xs) {
                    ForEach(0..<kinds.count, id: \.self) { i in
                        Button { kind = i } label: {
                            VStack(spacing: 6) {
                                Image(systemName: kinds[i].0)
                                    .font(.system(size: 19, weight: .light))
                                    .frame(height: 24)
                                Text(kinds[i].1)
                                    .font(DK.Font2.tag)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, DK.Space.sm)
                            .padding(.horizontal, 2)
                            .foregroundStyle(kind == i ? DK.Color2.accent : Color.secondary)
                            .background {
                                RoundedRectangle(cornerRadius: DK.Radius.control, style: .continuous)
                                    .fill(kind == i ? DK.Color2.accentSoft : DK.Color2.tileFill)
                            }
                            .overlay {
                                RoundedRectangle(cornerRadius: DK.Radius.control, style: .continuous)
                                    .strokeBorder(kind == i ? DK.Color2.accent.opacity(0.35) : .clear,
                                                  lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // 三行统一成同一种行式：左侧小图标（无底托）+ 标签在上、值在下。
            // 之前 Size 一行用了 DKRow（带方形底托），另外两行是自己搭的（无底托），
            // 同一张卡里出现两种图标处理，看着像两套组件拼的。
            DKCard {
                fieldRow(icon: "square.and.pencil", label: "Item name") {
                    TextField("", text: $name).font(DK.Font2.body)
                }
                Divider().overlay(DK.Color2.hairline).padding(.leading, 26)
                fieldRow(icon: DKIcon.Field.weight, label: "Weight") {
                    HStack(spacing: 4) {
                        TextField("", text: $weight)
                            .font(DK.Font2.body).monospacedDigit()
                            .keyboardType(.decimalPad)
                        Text("kg").font(DK.Font2.sub).foregroundStyle(.secondary)
                    }
                }
                Divider().overlay(DK.Color2.hairline).padding(.leading, 26)
                fieldRow(icon: DKIcon.Field.size, label: "Size") {
                    HStack(spacing: 4) {
                        Text(size).font(DK.Font2.body)
                        Image(systemName: DKIcon.Nav.forward)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            // 容量提示：超过承运方能带的上限时提前说，不留到最后才失败
            HStack(spacing: 6) {
                Image(systemName: DKIcon.Field.info).font(.system(size: 11))
                Text("Fits in most cars. Over 10 kg needs a larger vehicle.")
                    .font(DK.Font2.meta)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, DK.Space.xxs)

            DKPrimaryButton(title: "Continue", style: .filled)
                .padding(.top, DK.Space.xs)
        }
    }
}

/// 四步进度条。全流程共用，不做成 Tab。
struct DKStepBar: View {
    let current: Int
    var total: Int = 4

    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...total, id: \.self) { i in
                Capsule()
                    .fill(i <= current ? DK.Color2.accent : DK.Color2.tileFill)
                    .frame(height: 3)
            }
        }
        .padding(.vertical, DK.Space.xxs)
    }
}
