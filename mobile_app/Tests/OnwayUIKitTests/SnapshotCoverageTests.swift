import XCTest
import SwiftUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// OnwayUIKit 里**此前没有任何快照基线**的组件的覆盖率补充。
///
/// 背景：门禁 G-16 要求「每个 View 至少 2 张基线（默认态 + 深色态）」。
/// 本文件覆盖任务清单里的 13 个组件，每个组件按 COMPONENTS.md 的基线清单给足张数。
///
/// 这个文件只做快照，不重复写逻辑断言——逻辑断言在各自的
/// `*LogicTests` 里（如 `ComplexBusinessCardTests.swift`）。
/// 快照测的是「渲染出来的像素对不对」，逻辑测试测的是「映射算得对不对」，两者不互相替代。
///
/// 尺寸约定：画布宽取 iPhone 内容区 358（390 减两侧 16pt 页边距），
/// 高度按内容给足并留余量——**高度不足会把内容裁掉，然后被误读成布局回归**。
final class SnapshotCoverageTests: XCTestCase {

    // MARK: - 共用脚手架

    private let width: CGFloat = 358

    /// 给被测视图套上页面底色与间距。
    ///
    /// 为什么要套 `AppColor.background`：不套的话画布是透明的，
    /// 深色基线在透明底上肉眼分不出深色到底生效没有。
    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    // MARK: - AppButton
    //
    // 四种 style 各一张 + dark + disabled。AppButton 是自绘的（不用系统 Button），
    // 所以 ImageRenderer 能完整渲染——这是它当初改成自绘的理由之一。

    @MainActor
    func testAppButtonPrimary() throws {
        try SnapshotHarness.assert(
            stage(AppButton("Confirm request") {}),
            name: "AppButton_primary",
            size: CGSize(width: width, height: 90)
        )
    }

    @MainActor
    func testAppButtonSecondary() throws {
        try SnapshotHarness.assert(
            stage(AppButton("Maybe later", style: .secondary) {}),
            name: "AppButton_secondary",
            size: CGSize(width: width, height: 90)
        )
    }

    @MainActor
    func testAppButtonText() throws {
        try SnapshotHarness.assert(
            stage(AppButton("Skip", style: .text) {}),
            name: "AppButton_text",
            size: CGSize(width: width, height: 90)
        )
    }

    @MainActor
    func testAppButtonDanger() throws {
        try SnapshotHarness.assert(
            stage(AppButton("Cancel order", style: .danger) {}),
            name: "AppButton_danger",
            size: CGSize(width: width, height: 90)
        )
    }

    @MainActor
    func testAppButtonDark() throws {
        // 四种 style 一起拍：深色下最该验的是主按钮的 onPrimary 是否转成深色字
        // （DESIGN-SYSTEM §1.3：白字对 #2DD4BF 只有 1.86:1，直接不可读）
        try SnapshotHarness.assert(
            stage(VStack(spacing: AppSpacing.md) {
                AppButton("Confirm request") {}
                AppButton("Maybe later", style: .secondary) {}
                AppButton("Skip", style: .text) {}
                AppButton("Cancel order", style: .danger) {}
            }),
            name: "AppButton_all_dark",
            size: CGSize(width: width, height: 290),
            scheme: .dark
        )
    }

    /// 淡底强调样式（2026-12-11 新增，对应设计图的 tinted 按钮）。
    @MainActor
    func testAppButtonTinted() throws {
        try SnapshotHarness.assert(
            stage(AppButton("I have delivered it", style: .tinted) {}),
            name: "AppButton_tinted",
            size: CGSize(width: width, height: 80),
            tolerance: 0.02
        )
    }

    /// 无底红字样式（2026-12-11 新增，T181：Me 页 Sign out 用）。
    ///
    /// 为什么要单独一张、而不是并进 `testAppButtonDark` 那张「四态一起拍」：
    /// 本档与 `.text` 的差别**只有文字颜色**（一个品牌青、一个危险红）。
    /// 并进多态图里时，同一张图上五种颜色并存，人眼很难断言
    /// 「这一行的红是不是故意的」，机器也只能整体比差异比例。
    /// 单独一张单独一个词，红没红一眼就能判。
    ///
    /// 深浅两张都拍：`AppColor.danger` 是 dynamic token
    /// （light #B91C1C / dark #F87171），深色下换的是另一支值 ——
    /// 只拍浅色等于只验了一半。
    @MainActor
    func testAppButtonDestructive() throws {
        try SnapshotHarness.assert(
            stage(AppButton("Sign out", style: .destructive) {}),
            name: "AppButton_destructive",
            size: CGSize(width: width, height: 80)
        )
    }

    @MainActor
    func testAppButtonDestructiveDark() throws {
        try SnapshotHarness.assert(
            stage(AppButton("Sign out", style: .destructive) {}),
            name: "AppButton_destructive_dark",
            size: CGSize(width: width, height: 80),
            scheme: .dark
        )
    }

    @MainActor
    func testAppButtonDisabled() throws {
        // 禁用态必须与常态可区分（不只是降透明度，还要有非颜色提示）
        try SnapshotHarness.assert(
            stage(VStack(spacing: AppSpacing.md) {
                AppButton("Confirm request", isEnabled: false) {}
                AppButton("Maybe later", style: .secondary, isEnabled: false) {}
                AppButton("Cancel order", style: .danger, isEnabled: false) {}
            }),
            name: "AppButton_disabled",
            size: CGSize(width: width, height: 230)
        )
    }

    // MARK: - AppTextField
    //
    // ✅ 输入框现在**真渲染**了（PR #88）。
    //
    // 此前 `AppTextField` 内部直接用系统 `TextField`，在无 GUI 会话下 `ImageRenderer`
    // 把它画成一块亮黄条 + 红色禁止符，导致 placeholder / 输入文字 / 光标 / 错误态 /
    // 禁用态**全部不参与像素比对** —— 含它的基线恒绿，改坏任何可见行为都不会变红。
    //
    // 当时的注释写着「这一点无法在现有宿主上补」，那句是错的。实测：
    //
    //   | 写法                              | 黄色像素 |
    //   |-----------------------------------|---------|
    //   | TextField（各种配置）              | 7022    |
    //   | NSViewRepresentable 嵌 NSTextField | 7022    |  ← 换包装也没用
    //   | ZStack + Text + 自绘               | 0       |  ← 只有纯 SwiftUI 能过
    //
    // 退化的是**整个 AppKit 文本控件层**，所以修法是可见层改纯 SwiftUI 绘制、
    // 原生控件只留作透明交互层（`ObservableField`）。
    //
    // 所以现在这几张基线钉住的是：label 排版、默认/错误/禁用描边与底色切换、
    // 错误文案、深色 token，**以及输入框里的文字本身**。
    // **仍钉不住**的是真实光标与选区（那由系统在聚焦时绘制）。

    @MainActor
    func testAppTextFieldDefault() throws {
        try SnapshotHarness.assert(
            stage(AppTextField(label: "Receiver name", text: .constant("Arif Rahman"))),
            name: "AppTextField_default",
            size: CGSize(width: width, height: 120)
        )
    }

    @MainActor
    func testAppTextFieldError() throws {
        // 错误态必须有红描边 + 具体错误文案，不能只变色
        try SnapshotHarness.assert(
            stage(AppTextField(
                label: "Receiver phone",
                text: .constant("012"),
                errorMessage: "Phone number must be 10-11 digits"
            )),
            name: "AppTextField_error",
            size: CGSize(width: width, height: 140)
        )
    }

    @MainActor
    func testAppTextFieldDark() throws {
        try SnapshotHarness.assert(
            stage(AppTextField(label: "Receiver name", text: .constant("Arif Rahman"))),
            name: "AppTextField_default_dark",
            size: CGSize(width: width, height: 120),
            scheme: .dark
        )
    }

    /// 禁用态：三处 `isEnabled` 三元（label 色 / 输入文字色 / 底色）此前一次都没被拍过。
    ///
    /// 卡面原话：注释声称「禁用与深色 token」被钉住，但当时三个场景全用默认
    /// `isEnabled: true`，整个 disabled 分支是**零覆盖**。
    /// 过头的注释比门禁漏洞更隐蔽 —— 门禁漏洞至少会红。
    @MainActor
    func testAppTextFieldDisabled() throws {
        try SnapshotHarness.assert(
            stage(AppTextField(
                label: "Receiver name",
                text: .constant("Arif Rahman"),
                isEnabled: false
            )),
            name: "AppTextField_disabled",
            size: CGSize(width: width, height: 120)
        )
    }

    @MainActor
    func testAppTextFieldDisabledDark() throws {
        try SnapshotHarness.assert(
            stage(AppTextField(
                label: "Receiver name",
                text: .constant("Arif Rahman"),
                isEnabled: false
            )),
            name: "AppTextField_disabled_dark",
            size: CGSize(width: width, height: 120),
            scheme: .dark
        )
    }

    // MARK: - AppToggle
    //
    // ⚠️ 同上：label 是纯 SwiftUI，真渲染；右侧系统 `Toggle` 开关画不出来，是占位符。
    // 这三张基线钉住 label 文案、开/关两种数据态下的布局与深色 token，
    // 但**钉不住开关本身的视觉**。要覆盖开关需要换渲染宿主。

    @MainActor
    func testAppToggleOn() throws {
        try SnapshotHarness.assert(
            stage(AppToggle(label: "Receive push notifications", isOn: .constant(true))),
            name: "AppToggle_on",
            size: CGSize(width: width, height: 90)
        )
    }

    @MainActor
    func testAppToggleOff() throws {
        try SnapshotHarness.assert(
            stage(AppToggle(label: "Receive push notifications", isOn: .constant(false))),
            name: "AppToggle_off",
            size: CGSize(width: width, height: 90)
        )
    }

    @MainActor
    func testAppToggleDark() throws {
        try SnapshotHarness.assert(
            stage(VStack(spacing: AppSpacing.sm) {
                AppToggle(label: "Receive push notifications", isOn: .constant(true))
                AppToggle(label: "Share trip status", isOn: .constant(false))
            }),
            name: "AppToggle_default_dark",
            size: CGSize(width: width, height: 130),
            scheme: .dark
        )
    }

    // MARK: - AppPicker

    private var pickerOptions: [AppPicker<String>.Option] {
        [
            .init("small", label: "Small Cargo"),
            .init("medium", label: "Medium Cargo"),
            .init("large", label: "Large Cargo"),
        ]
    }

    @MainActor
    func testAppPickerDefault() throws {
        try SnapshotHarness.assert(
            stage(AppPicker(
                label: "Cargo type",
                selection: .constant("small"),
                options: pickerOptions
            )),
            name: "AppPicker_default",
            size: CGSize(width: width, height: 120)
        )
    }

    @MainActor
    func testAppPickerError() throws {
        try SnapshotHarness.assert(
            stage(AppPicker(
                label: "Cargo type",
                selection: .constant("small"),
                options: pickerOptions,
                errorMessage: "Select a cargo type to continue"
            )),
            name: "AppPicker_error",
            size: CGSize(width: width, height: 140)
        )
    }

    @MainActor
    func testAppPickerDark() throws {
        try SnapshotHarness.assert(
            stage(AppPicker(
                label: "Cargo type",
                selection: .constant("small"),
                options: pickerOptions
            )),
            name: "AppPicker_default_dark",
            size: CGSize(width: width, height: 120),
            scheme: .dark
        )
    }

    // MARK: - AppDatePicker
    //
    // ⚠️ 这个组件内部是系统 `DatePicker`，`ImageRenderer` 在无 GUI 会话下
    // 未必画得出系统控件。基线已生成，但如果生成的图是空白/占位符，
    // 说明它属于「渲染不出来」那一类，应当删除这两张基线并在汇报里说明，
    // 不要留一张假基线充数。

    private var fixedDate: Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 12
        components.hour = 14
        components.minute = 30
        return Calendar(identifier: .gregorian).date(from: components) ?? Date(timeIntervalSince1970: 0)
    }

    @MainActor
    func testAppDatePickerDefault() throws {
        try SnapshotHarness.assert(
            stage(AppDatePicker(label: "Pickup time", selection: .constant(fixedDate))),
            name: "AppDatePicker_default",
            size: CGSize(width: width, height: 130)
        )
    }

    @MainActor
    func testAppDatePickerDark() throws {
        try SnapshotHarness.assert(
            stage(AppDatePicker(label: "Pickup time", selection: .constant(fixedDate))),
            name: "AppDatePicker_default_dark",
            size: CGSize(width: width, height: 130),
            scheme: .dark
        )
    }

    // MARK: - AppToast

    @MainActor
    func testAppToastSuccess() throws {
        try SnapshotHarness.assert(
            stage(AppToast(message: "Request sent to carrier", tone: .success)),
            name: "AppToast_success",
            size: CGSize(width: width, height: 110)
        )
    }

    @MainActor
    func testAppToastInfo() throws {
        try SnapshotHarness.assert(
            stage(AppToast(message: "Price updated by carrier", tone: .info)),
            name: "AppToast_info",
            size: CGSize(width: width, height: 110)
        )
    }

    @MainActor
    func testAppToastDark() throws {
        try SnapshotHarness.assert(
            stage(VStack(spacing: AppSpacing.sm) {
                AppToast(message: "Request sent to carrier", tone: .success)
                AppToast(message: "Price updated by carrier", tone: .info)
            }),
            name: "AppToast_all_dark",
            size: CGSize(width: width, height: 170),
            scheme: .dark
        )
    }

    // MARK: - AppList
    //
    // ⚠️ 这个组件**没有**纳入本文件的快照覆盖，原因是它在当前宿主上根本渲染不出来：
    //
    // 1. `.default` 分支内部是 SwiftUI `List`（AppKit 支撑的 NSTableView）。
    //    在无窗口的 `swift test` 进程里走 `ImageRenderer`，进程直接
    //    **SIGSEGV（signal code 11）崩溃**——不是断言失败，是整个测试 target 挂掉，
    //    连带同批次后面所有测试都跑不到。这一点已实测：
    //    `--filter SnapshotCoverageTests.testAppListDefault` 单跑同样崩。
    // 2. `.empty` / `.loading` 分支包在 `ScrollView` 里。`ImageRenderer` 没有滚动宿主，
    //    这两种态渲染出来是**纯白空图**（基线 380 字节、肉眼全白），
    //    留这样的基线等于「假基线」：像素永远不会变，视觉回归完全测不到。
    //
    // 所以按任务约定跳过 AppList，并在汇报里写明。要覆盖它需要换渲染宿主
    // （例如 `NSHostingView` + 真实窗口，或改到 iOS 模拟器跑），
    // 那属于快照基础设施的改动，不在本任务「只新建一个测试文件」的边界内。

    // MARK: - LoadingIndicator
    //
    // 覆盖 `.centered` 与 `.skeleton` + 一张深色。
    //
    // `.inline` **没有覆盖**：它的整个视觉就是一颗系统 `ProgressView`，
    // 在无 GUI 会话下 `ImageRenderer` 把它画成黄红占位符，整张基线里没有任何
    // 真实像素（已实测：358×90 的图只有一个黄色禁止符）。留这种基线等于假测试。
    // `.centered` 虽然转圈画不出来，但文案、间距、对齐是真的，
    // 布局回归仍可测，所以保留——只是**转圈本身**不在基线断言范围内。
    // `.skeleton` 是纯 SwiftUI 自绘，100% 可渲染，是本组件最值得守的形态。

    @MainActor
    func testLoadingIndicatorCentered() throws {
        try SnapshotHarness.assert(
            stage(LoadingIndicator(style: .centered, label: "Loading orders…")),
            name: "LoadingIndicator_centered",
            size: CGSize(width: width, height: 180)
        )
    }

    @MainActor
    func testLoadingIndicatorSkeleton() throws {
        try SnapshotHarness.assert(
            stage(LoadingIndicator(style: .skeleton, skeletonRows: 4)),
            name: "LoadingIndicator_skeleton",
            size: CGSize(width: width, height: 340)
        )
    }

    @MainActor
    func testLoadingIndicatorDark() throws {
        // 深色基线用 `.skeleton`：它是这个组件里唯一 100% 自绘、能完整出图的形态。
        // `.inline` 只有一颗系统 ProgressView，在本宿主上渲染成纯占位符（无任何真实像素），
        // 已从覆盖里剔除，见上方说明。
        try SnapshotHarness.assert(
            stage(VStack(spacing: AppSpacing.lg) {
                LoadingIndicator(style: .skeleton, skeletonRows: 2)
                LoadingIndicator(style: .centered, label: "Loading orders…")
            }),
            name: "LoadingIndicator_all_dark",
            size: CGSize(width: width, height: 320),
            scheme: .dark
        )
    }

    // MARK: - EmptyStateView

    @MainActor
    func testEmptyStateViewDefault() throws {
        try SnapshotHarness.assert(
            stage(EmptyStateView(
                variant: .noMatch,
                message: "No carrier is heading that way in your time window.",
                primaryAction: EmptyAction(title: "Widen conditions") {},
                secondaryAction: EmptyAction(title: "Later") {}
            )),
            name: "EmptyStateView_default",
            size: CGSize(width: width, height: 400)
        )
    }

    @MainActor
    func testEmptyStateViewDark() throws {
        try SnapshotHarness.assert(
            stage(EmptyStateView(
                variant: .noMatch,
                message: "No carrier is heading that way in your time window.",
                primaryAction: EmptyAction(title: "Widen conditions") {}
            )),
            name: "EmptyStateView_default_dark",
            size: CGSize(width: width, height: 400),
            scheme: .dark
        )
    }

    // MARK: - SectionHeader

    @MainActor
    func testSectionHeaderDefault() throws {
        try SnapshotHarness.assert(
            stage(SectionHeader("Order information")),
            name: "SectionHeader_default",
            size: CGSize(width: width, height: 80)
        )
    }

    @MainActor
    func testSectionHeaderWithTrailing() throws {
        try SnapshotHarness.assert(
            stage(SectionHeader("Order information", trailingText: "MY-2026-0627-1842")),
            name: "SectionHeader_withTrailing",
            size: CGSize(width: width, height: 80)
        )
    }

    @MainActor
    func testSectionHeaderDark() throws {
        try SnapshotHarness.assert(
            stage(SectionHeader("Order information", trailingText: "MY-2026-0627-1842")),
            name: "SectionHeader_withTrailing_dark",
            size: CGSize(width: width, height: 80),
            scheme: .dark
        )
    }

    // MARK: - AddressInputRow

    @MainActor
    func testAddressInputRowPickupFilled() throws {
        try SnapshotHarness.assert(
            stage(AddressInputRow(
                kind: .pickup,
                title: "Subang Jaya",
                subtitle: "Pickup · Today 15:30",
                onTap: {}
            )),
            name: "AddressInputRow_pickup_filled",
            size: CGSize(width: width, height: 100)
        )
    }

    @MainActor
    func testAddressInputRowDropoffPlaceholder() throws {
        try SnapshotHarness.assert(
            stage(AddressInputRow(
                kind: .dropoff,
                title: "Enter unloading address",
                subtitle: "Paste recognition supported",
                state: .placeholder,
                onTap: {}
            )),
            name: "AddressInputRow_dropoff_placeholder",
            size: CGSize(width: width, height: 100)
        )
    }

    @MainActor
    func testAddressInputRowDropoffError() throws {
        // p113 实物：未填写的送达地址是红框
        try SnapshotHarness.assert(
            stage(AddressInputRow(
                kind: .dropoff,
                title: "Enter unloading address",
                subtitle: "Required",
                state: .error,
                onTap: {}
            )),
            name: "AddressInputRow_dropoff_error",
            size: CGSize(width: width, height: 100)
        )
    }

    @MainActor
    func testAddressInputRowDark() throws {
        try SnapshotHarness.assert(
            stage(VStack(spacing: AppSpacing.sm) {
                AddressInputRow(
                    kind: .pickup,
                    title: "Subang Jaya",
                    subtitle: "Pickup · Today 15:30",
                    onTap: {}
                )
                AddressInputRow(
                    kind: .dropoff,
                    title: "Enter unloading address",
                    subtitle: "Required",
                    state: .error,
                    onTap: {}
                )
            }),
            name: "AddressInputRow_all_dark",
            size: CGSize(width: width, height: 210),
            scheme: .dark
        )
    }

    // MARK: - AppScreen
    //
    // ⚠️ 未纳入快照覆盖，原因：`AppScreen` 的 body 是 `ScrollView`，
    // 内容全部长在滚动容器里。`ImageRenderer` 没有滚动宿主，不会对 scroll content
    // 做布局——实测基线 358×400 只有 904 字节，是一张只剩 `AppBackdrop()` 的近乎空白图，
    // 标题、副标题、内容一样都没有。留这种基线等于给这个组件挂一个永远绿的假测试。
    //
    // 想覆盖它需要换渲染宿主（`NSHostingView` + 真实窗口，或跑 iOS 模拟器）。
    // 这属于快照基础设施改动，超出本任务「只新建一个测试文件」的边界。

    // MARK: - AppFooterBar
    //
    // 这个是**能**拍的：它自己不是滚动容器，是一段固定高度的栏。
    //
    // 为什么必须拍它（2026-12-11）：
    //   它是「登录按钮随键盘上推」那个缺陷的修复位置。修复的做法是把主按钮
    //   从内容流里移出来、放进 `safeAreaInset(edge: .bottom)` 的底栏。
    //   底栏一旦被改坏（材质丢失、分隔线没了、边距写错），
    //   整页的主操作区就会重新变得不可辨——而整页基线拍不出来，
    //   所以这条看守只能落在底栏自己身上。
    //
    // 守三件事：
    //   1. 上分隔线存在（内容滚到底时靠它分层，否则白卡与底栏连成一片）
    //   2. 材质底存在（内容不能从按钮两侧穿出来）
    //   3. 左右边距与上下间距走 token（AppSpacing.pageHorizontal / .md）

    @MainActor
    func testAppFooterBarDefault() throws {
        try SnapshotHarness.assert(
            stage(AppFooterBar {
                AppButton("Continue") {}
            }),
            name: "AppFooterBar_default",
            size: CGSize(width: width, height: 120),
            tolerance: 0.02
        )
    }

    @MainActor
    func testAppFooterBarDark() throws {
        try SnapshotHarness.assert(
            stage(AppFooterBar {
                AppButton("Continue") {}
            }),
            name: "AppFooterBar_default_dark",
            size: CGSize(width: width, height: 120),
            scheme: .dark,
            tolerance: 0.02
        )
    }

    /// 底栏里放两个按钮（主 + 次）时的排布。
    ///
    /// 为什么单独一张：`safeAreaInset` 的底栏高度不是固定的，
    /// 内容变高时它自己会长。放两行时若把内边距写死，第二个按钮会被裁掉。
    @MainActor
    func testAppFooterBarWithSecondaryAction() throws {
        try SnapshotHarness.assert(
            stage(AppFooterBar {
                VStack(spacing: AppSpacing.sm) {
                    AppButton("Confirm") {}
                    AppButton("Cancel", style: .text) {}
                }
            }),
            name: "AppFooterBar_twoActions",
            size: CGSize(width: width, height: 170),
            tolerance: 0.02
        )
    }

    // MARK: - AppFormRow / AppFormDivider
    //
    // 这两个是「输入框形态收口」的载体（2026-12-11）。
    // 设计图的输入区是「一张卡片里的多行 + 细分割线」，
    // 此前每页自己拼「标签在上 + 描边白框」，形态漂移。
    //
    // 守三件事：
    //   1. 无描边 —— 卡片已经是容器，行里不该出现第二个框
    //   2. 图标槽与文字列的相对位置（图标 20pt，标签左边缘对齐）
    //   3. 分割线的左侧缩进 —— 不缩进会从图标底下穿过，看起来像表格

    @MainActor
    func testAppFormRowDefault() throws {
        try SnapshotHarness.assert(
            stage(CardContainer {
                VStack(spacing: 0) {
                    AppFormRow(icon: AppIcon.Field.email, label: "Email") {
                        Text("meng@example.com")
                    }
                    AppFormDivider()
                    AppFormRow(icon: AppIcon.Field.lock, label: "Password") {
                        Text("••••••••")
                    }
                }
            }),
            name: "AppFormRow_default",
            size: CGSize(width: width, height: 150),
            tolerance: 0.02
        )
    }

    @MainActor
    func testAppFormRowDark() throws {
        try SnapshotHarness.assert(
            stage(CardContainer {
                VStack(spacing: 0) {
                    AppFormRow(icon: AppIcon.Field.email, label: "Email") {
                        Text("meng@example.com")
                    }
                    AppFormDivider()
                    AppFormRow(icon: AppIcon.Field.lock, label: "Password") {
                        Text("••••••••")
                    }
                }
            }),
            name: "AppFormRow_default_dark",
            size: CGSize(width: width, height: 150),
            scheme: .dark,
            tolerance: 0.02
        )
    }

    /// 行内错误态：错误文案必须对齐到**文字列**，不顶到图标下面。
    ///
    /// 这张基线守的是对齐。缩进写错的话错误提示会跑到图标底下，
    /// 看起来像图标自己的说明，用户读不出「这一栏错了」。
    @MainActor
    func testAppFormRowWithError() throws {
        try SnapshotHarness.assert(
            stage(CardContainer {
                AppFormRow(
                    icon: AppIcon.Field.email,
                    label: "Email",
                    errorMessage: "Enter a valid email address."
                ) {
                    Text("not-an-email")
                }
            }),
            name: "AppFormRow_error",
            size: CGSize(width: width, height: 110),
            tolerance: 0.02
        )
    }

    // MARK: - AppFormDivider（不拍像素基线，理由见下）
    //
    // ⚠️ 这个组件**刻意没有像素基线**，不是漏了。
    //
    // 它是一条 0.5pt 的发丝线。`SnapshotHarness` 以 scale=1 渲染，
    // 0.5pt 落在亚像素上 —— 实测两张基线各 142 字节，是纯背景，
    // 肉眼与机器都看不出线在不在。给这种图挂基线，等于给组件配一个
    // 「改了也绿」的假测试，比没有更糟（它让人以为被看守着）。
    //
    // 它真正要守的是三个 token 值，用结构断言更准：
    //   1. 高度 0.5（不是 1，那是系统 Divider 的粗细）
    //   2. 颜色取 AppColor.border（不是写死 hex）
    //   3. 左侧缩进 = 图标槽 20 + AppSpacing.sm，与 AppFormRow 同源
    //
    // 第 3 条尤其重要：缩进若与 AppFormRow 分叉，线会从图标底下穿过去，
    // 而那种偏差在 0.5pt 的像素图里根本看不出来 —— 只能靠数值断言。
}
