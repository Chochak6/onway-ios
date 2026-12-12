// OnwayUIKit —— 基础原语：表单行（卡内行式）
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么要有这个组件（2026-12-11）
// ═══════════════════════════════════════════════════════════════════════════
//
// 设计图（DesignPreview A2/A3/B1）的输入区是**一张卡片里的多行**：
//
//   ┌─────────────────────────────┐
//   │ ✉  Email                    │
//   │    meng@example.com         │
//   ├─────────────────────────────┤   ← 细分割线（左侧缩进对齐文字）
//   │ 🔒 Password                 │
//   │    ••••••••                 │
//   └─────────────────────────────┘
//
// 而生产代码此前是「标签在上、值在下、外面再套一个 1pt 描边白框」，
// 并且每一页自己拼这段布局。结果：
//   · 登录页与注册页的输入框长得不一样
//   · 卡片里出现「卡片套白框」，层次比设计图多一层
//   · 间距、图标尺寸、标签字号逐页漂移
//
// Owner 的原话是「输入账号密码不协调」。根因不是调色，是**没有收口**。
//
// 所以这一层只做一件事：把「一行表单」长什么样固定下来。
// 页面不得再自己拼 HStack(icon + VStack(label + field))。

import SwiftUI

// MARK: - 一行表单

/// 卡内的一行输入：图标 + 标签 + 控件值。
///
/// 视觉契约（与设计图一致）：
///   · **无描边**。卡片本身就是容器，行不套第二个框
///   · 图标 20pt 槽位，与标签左边缘对齐
///   · 标签在上、值在下，纵向间距 2pt（设计图实测）
///   · 行内上下留白走 `AppSpacing.xs`，行间靠 `AppFormDivider` 分隔
///
/// 为什么标签不是 placeholder：HIG 要求标签始终可见。用户输入完之后
/// placeholder 就消失了，只留下一串数字，他再也想不起来这栏是什么。
public struct AppFormRow<Field: View>: View {

    private let icon: String
    private let label: String
    private let field: Field
    /// 行内错误。`nil` 时不占位。
    private let errorMessage: String?

    /// - Parameters:
    ///   - icon: SF Symbol 名。**必须来自 `AppIcon`**，不写裸字符串
    ///     （写错的符号名编译通过、运行空白，本项目已踩过两次）
    ///   - label: 字段名，始终可见
    ///   - errorMessage: 行内错误文案，紧贴这一行下方
    ///   - field: 真正的输入控件（`AppTextField` 的内部形态或自定义展示）
    public init(
        icon: String,
        label: String,
        errorMessage: String? = nil,
        @ViewBuilder field: () -> Field
    ) {
        self.icon = icon
        self.label = label
        self.errorMessage = errorMessage
        self.field = field()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                Image(systemName: icon)
                    .font(AppFont.subheadline.weight(AppIcon.weightSmall))
                    .foregroundStyle(AppColor.textSecondary)
                    .frame(width: 20, alignment: .leading)
                    // 图标纯装饰：标签已经把这一行说清楚了，
                    // 不隐藏的话 VoiceOver 会多念一个符号名
                    .accessibilityHidden(true)

                // 标签与内容 2pt → 4pt（v2.0 §3.1）：2pt 时两行字几乎粘在一起，
                // 这是「间隔太小」最直接的来源。
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(label)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.textSecondary)

                    field
                        .font(AppFont.body)
                        .foregroundStyle(AppColor.textPrimary)
                }

                Spacer(minLength: 0)
            }
            // 行上下各 4pt → 10pt（v2.0 §3.1）：目标行高 ≥ 56pt。
            // 10 不在 4pt 网格上，但它不是间距节奏而是「行内留白」——
            // 与 AppRadius.md = 10 同源（44pt 触控目标的半圆角），规格 §2/§7 已说明。
            .padding(.vertical, 10)

            if let errorMessage {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Image(systemName: AppIcon.Field.warning)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        .accessibilityHidden(true)
                    Text(errorMessage)
                        .font(AppFont.caption)
                        .foregroundStyle(AppColor.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // 错误文案对齐到文字列，不顶到图标下面
                .padding(.leading, 20 + AppSpacing.sm)
            }
        }
    }
}

// MARK: - 行间分割线

/// 卡片内的行间分割线。
///
/// 为什么单独一个类型而不是写 `Divider()`：
///   · 系统 `Divider` 的颜色与卡片底色对比过强，一行一条横杠很吵
///   · 需要**左侧缩进**对齐文字列（跳过 20pt 图标槽 + 8pt 间距），
///     不缩进的话线条会从图标底下穿过，看起来像表格而不是表单
///   · 缩进值必须与 `AppFormRow` 的图标槽同源，写死两处必然漂移
public struct AppFormDivider: View {

    public init() {}

    public var body: some View {
        Rectangle()
            .fill(AppColor.border)
            .frame(height: 0.5)
            // 与 AppFormRow 的图标槽（20）+ 间距（AppSpacing.sm）对齐
            .padding(.leading, 20 + AppSpacing.sm)
    }
}

// MARK: - Previews

#Preview("Login form · 设计图形态") {
    CardContainer {
        VStack(spacing: 0) {
            AppFormRow(icon: AppIcon.Field.email, label: "Email") {
                Text("meng@example.com")
            }
            AppFormDivider()
            AppFormRow(icon: AppIcon.Field.lock, label: "Password") {
                Text("••••••••")
            }
        }
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}

#Preview("With error") {
    CardContainer {
        AppFormRow(
            icon: AppIcon.Field.email,
            label: "Email",
            errorMessage: "Enter a valid email address."
        ) {
            Text("not-an-email")
        }
    }
    .padding(AppSpacing.pageHorizontal)
    .background(AppColor.background)
}
