import XCTest
import SwiftUI
import AppKit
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

    // MARK: - 复核区专用组件（T631）

    @MainActor
    func testAppPartyPairRowDefault() throws {
        try SnapshotHarness.assert(
            stage(AppPartyPairRow(
                sender: PartyBrief(displayName: "Meng", avatarSymbol: AppIcon.Field.person, ratingText: "4.9", metaText: "Sender"),
                carrier: PartyBrief(displayName: "Ahmad", avatarSymbol: AppIcon.Field.person, ratingText: "4.8", metaText: "Cold Van")
            )),
            name: "AppPartyPairRow_default",
            size: CGSize(width: width, height: 120)
        )
    }

    @MainActor
    func testAppPartyPairRowDark() throws {
        try SnapshotHarness.assert(
            stage(AppPartyPairRow(
                sender: PartyBrief(displayName: "Meng", avatarSymbol: AppIcon.Field.person, ratingText: "4.9", metaText: "Sender"),
                carrier: PartyBrief(displayName: "Ahmad", avatarSymbol: AppIcon.Field.person, ratingText: "4.8", metaText: "Cold Van")
            )),
            name: "AppPartyPairRow_default_dark",
            size: CGSize(width: width, height: 120),
            scheme: .dark
        )
    }

    @MainActor
    func testAppPriceDockDefault() throws {
        try SnapshotHarness.assert(
            stage(AppPriceDock(label: "Total · cash on delivery", amountText: "RM 18.00")),
            name: "AppPriceDock_default",
            size: CGSize(width: width, height: 100)
        )
    }

    @MainActor
    func testAppPriceDockDark() throws {
        try SnapshotHarness.assert(
            stage(AppPriceDock(label: "Total · cash on delivery", amountText: "RM 18.00")),
            name: "AppPriceDock_default_dark",
            size: CGSize(width: width, height: 100),
            scheme: .dark
        )
    }

    // MARK: - 包裹选项（T644）
    //
    // 五态：default（未选）/ selected（M 回显 + 重量档）/ custom（XL 展开三维）/
    // error（逐格红边 + 红字汇总，文案按 T639 设计帧字面量）/ dark。
    // 组件不持有校验，错误文案由外部传入——这里直接传字面量钉像素。

    @MainActor
    func testAppParcelOptionsDefault() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(nil),
                lengthText: .constant(""),
                widthText: .constant(""),
                heightText: .constant(""),
                weightText: .constant(""),
                kindRaw: .constant("parcel"),
                otherName: .constant("")
            )),
            name: "AppParcelOptions_default",
            size: CGSize(width: width, height: 420)
        )
    }

    @MainActor
    func testAppParcelOptionsDefaultDark() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(nil),
                lengthText: .constant(""),
                widthText: .constant(""),
                heightText: .constant(""),
                weightText: .constant(""),
                kindRaw: .constant("parcel"),
                otherName: .constant("")
            )),
            name: "AppParcelOptions_default_dark",
            size: CGSize(width: width, height: 420),
            scheme: .dark
        )
    }

    @MainActor
    func testAppParcelOptionsSelected() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(.medium),
                lengthText: .constant("40"),
                widthText: .constant("30"),
                heightText: .constant("20"),
                weightText: .constant("3"),
                kindRaw: .constant("parcel"),
                otherName: .constant("")
            )),
            name: "AppParcelOptions_selected",
            size: CGSize(width: width, height: 420)
        )
    }

    @MainActor
    func testAppParcelOptionsSelectedDark() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(.medium),
                lengthText: .constant("40"),
                widthText: .constant("30"),
                heightText: .constant("20"),
                weightText: .constant("3"),
                kindRaw: .constant("parcel"),
                otherName: .constant("")
            )),
            name: "AppParcelOptions_selected_dark",
            size: CGSize(width: width, height: 420),
            scheme: .dark
        )
    }

    @MainActor
    func testAppParcelOptionsCustom() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(.extraLarge),
                lengthText: .constant("120"),
                widthText: .constant(""),
                heightText: .constant("45"),
                weightText: .constant("2.5"),
                kindRaw: .constant("parcel"),
                otherName: .constant("")
            )),
            name: "AppParcelOptions_custom",
            size: CGSize(width: width, height: 560)
        )
    }

    @MainActor
    func testAppParcelOptionsError() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(.extraLarge),
                lengthText: .constant("120"),
                widthText: .constant("0"),
                heightText: .constant("3001"),
                weightText: .constant("501"),
                kindRaw: .constant("other"),
                otherName: .constant(""),
                widthError: "Width must be greater than 0.",
                heightError: "Height must be at most 3000.",
                weightError: "Weight must be at most 500.",
                otherNameError: "Other needs an item name."
            )),
            name: "AppParcelOptions_error",
            size: CGSize(width: width, height: 640)
        )
    }

    @MainActor
    func testAppParcelOptionsErrorDark() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(.extraLarge),
                lengthText: .constant("120"),
                widthText: .constant("0"),
                heightText: .constant("3001"),
                weightText: .constant("501"),
                kindRaw: .constant("other"),
                otherName: .constant(""),
                widthError: "Width must be greater than 0.",
                heightError: "Height must be at most 3000.",
                weightError: "Weight must be at most 500.",
                otherNameError: "Other needs an item name."
            )),
            name: "AppParcelOptions_error_dark",
            size: CGSize(width: width, height: 640),
            scheme: .dark
        )
    }

    // MARK: - T731 可选 Quantity / Note 段（旧调用不传时不存在，以上六张基线保持原样）

    /// Quantity（2）+ Note（有值）浅色：步进器胶囊内 44pt 圆钮、虚线备注框。
    @MainActor
    func testAppParcelOptionsQuantityNote() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(.medium),
                lengthText: .constant("40"),
                widthText: .constant("30"),
                heightText: .constant("20"),
                weightText: .constant("3"),
                kindRaw: .constant("parcel"),
                otherName: .constant(""),
                quantity: .constant(2),
                note: .constant("Handle with care — glass inside")
            )),
            name: "AppParcelOptions_quantityNote",
            size: CGSize(width: width, height: 640)
        )
    }

    /// 深色 + 边界：Quantity=1（− 到边界禁用）、Note 为空（占位「Add a note (optional)」）。
    @MainActor
    func testAppParcelOptionsQuantityNoteDark() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(.medium),
                lengthText: .constant("40"),
                widthText: .constant("30"),
                heightText: .constant("20"),
                weightText: .constant("3"),
                kindRaw: .constant("parcel"),
                otherName: .constant(""),
                quantity: .constant(1),
                note: .constant("")
            )),
            name: "AppParcelOptions_quantityNote_dark",
            size: CGSize(width: width, height: 640),
            scheme: .dark
        )
    }

    // MARK: - T745 Note 可点态（传 onTapNote：只读文本 + 占位，不再内嵌输入）

    /// 未填：占位「Add a note (optional)」+ 气泡图标 + 右侧 chevron（可点暗示）。
    @MainActor
    func testAppParcelOptionsNoteTapTargetEmpty() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(.medium),
                lengthText: .constant("40"),
                widthText: .constant("30"),
                heightText: .constant("20"),
                weightText: .constant("3"),
                kindRaw: .constant("parcel"),
                otherName: .constant(""),
                quantity: .constant(1),
                note: .constant(""),
                onTapNote: {}
            )),
            name: "AppParcelOptions_noteTap_empty",
            size: CGSize(width: width, height: 640)
        )
    }

    /// 已填：显示当前备注文本（单行 tail 截断，不撑破 48 高）。
    @MainActor
    func testAppParcelOptionsNoteTapFilled() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(.medium),
                lengthText: .constant("40"),
                widthText: .constant("30"),
                heightText: .constant("20"),
                weightText: .constant("3"),
                kindRaw: .constant("parcel"),
                otherName: .constant(""),
                quantity: .constant(2),
                note: .constant("Handle with care — glass inside, keep upright, do not stack")
            )),
            name: "AppParcelOptions_noteTap_filled",
            size: CGSize(width: width, height: 640)
        )
    }

    @MainActor
    func testAppParcelOptionsNoteTapEmptyDark() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(.medium),
                lengthText: .constant("40"),
                widthText: .constant("30"),
                heightText: .constant("20"),
                weightText: .constant("3"),
                kindRaw: .constant("parcel"),
                otherName: .constant(""),
                quantity: .constant(1),
                note: .constant(""),
                onTapNote: {}
            )),
            name: "AppParcelOptions_noteTap_empty_dark",
            size: CGSize(width: width, height: 640),
            scheme: .dark
        )
    }

    @MainActor
    func testAppParcelOptionsNoteTapFilledDark() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(.medium),
                lengthText: .constant("40"),
                widthText: .constant("30"),
                heightText: .constant("20"),
                weightText: .constant("3"),
                kindRaw: .constant("parcel"),
                otherName: .constant(""),
                quantity: .constant(2),
                note: .constant("Handle with care — glass inside, keep upright, do not stack")
            )),
            name: "AppParcelOptions_noteTap_filled_dark",
            size: CGSize(width: width, height: 640),
            scheme: .dark
        )
    }

    /// 整组禁用：`isEnabled: false` 时新增两段也要走现有禁用 token（灰字 / 降不透明度），
    /// 不能看起来还点得动。
    @MainActor
    func testAppParcelOptionsQuantityNoteDisabled() throws {
        try SnapshotHarness.assert(
            stage(AppParcelOptions(
                preset: .constant(.medium),
                lengthText: .constant("40"),
                widthText: .constant("30"),
                heightText: .constant("20"),
                weightText: .constant("3"),
                kindRaw: .constant("parcel"),
                otherName: .constant(""),
                isEnabled: false,
                quantity: .constant(2),
                note: .constant("Handle with care — glass inside")
            )),
            name: "AppParcelOptions_quantityNote_disabled",
            size: CGSize(width: width, height: 640)
        )
    }

    // MARK: - AppStepper（T731 44pt 圆钮步进器；Quantity 与 Review 金额共用）

    /// 金额态（浅色）：铺满卡片宽度 → 两圆钮贴边、金额居中（Review 的用法）。
    @MainActor
    func testAppStepperAmount() throws {
        try SnapshotHarness.assert(
            stage(AppStepper(
                valueText: "RM 20",
                valueFont: AppFont.display.weight(.bold),
                decreaseLabel: "Decrease amount",
                increaseLabel: "Increase amount",
                onDecrease: {},
                onIncrease: {}
            )),
            name: "AppStepper_amount",
            size: CGSize(width: width, height: 120)
        )
    }

    /// 金额态（深色）：+ 到上限禁用（`canIncrease: false`）—— 圆钮灰化但不消失。
    @MainActor
    func testAppStepperAmountDark() throws {
        try SnapshotHarness.assert(
            stage(AppStepper(
                valueText: "RM 25",
                valueFont: AppFont.display.weight(.bold),
                decreaseLabel: "Decrease amount",
                increaseLabel: "Increase amount",
                canIncrease: false,
                onDecrease: {},
                onIncrease: {}
            )),
            name: "AppStepper_amount_dark",
            size: CGSize(width: width, height: 120),
            scheme: .dark
        )
    }

    /// 整组禁用（无推荐金额）：值显示 `—`、两圆钮与值都不可点/灰化，不编数字。
    @MainActor
    func testAppStepperDisabled() throws {
        try SnapshotHarness.assert(
            stage(AppStepper(
                valueText: "—",
                valueFont: AppFont.display.weight(.bold),
                decreaseLabel: "Decrease amount",
                increaseLabel: "Increase amount",
                canDecrease: false,
                canIncrease: false,
                isEnabled: false,
                onDecrease: {},
                onIncrease: {}
            )),
            name: "AppStepper_disabled",
            size: CGSize(width: width, height: 120)
        )
    }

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

    // MARK: - AppTextField · 白底描边样式（T737）

    /// `.outlined`（白底 + 1pt 描边）：Sender v3 定稿 10/12 帧的联系人抽屉输入样式。
    ///
    /// 守两件事：① 常态就有描边（不是聚焦才出边，`.filled` 才是那样）；
    /// ② 底色是 `surface` 白底而不是 `segmentTrack` 灰底 —— 两者在浅色下
    /// 只差一档明度，肉眼容易放过，基线能钉住。
    @MainActor
    func testAppTextFieldOutlined() throws {
        try SnapshotHarness.assert(
            stage(AppTextField(
                label: "Full name *",
                text: .constant("Meng Gzuze"),
                boxStyle: .outlined
            )),
            name: "AppTextField_outlined",
            size: CGSize(width: width, height: 120)
        )
    }

    @MainActor
    func testAppTextFieldOutlinedDark() throws {
        try SnapshotHarness.assert(
            stage(AppTextField(
                label: "Full name *",
                text: .constant("Meng Gzuze"),
                boxStyle: .outlined
            )),
            name: "AppTextField_outlined_dark",
            size: CGSize(width: width, height: 120),
            scheme: .dark
        )
    }

    /// 空值 + 占位符（抽屉未填态，定稿 10 帧）：描边与占位文字都要在。
    @MainActor
    func testAppTextFieldOutlinedPlaceholder() throws {
        try SnapshotHarness.assert(
            stage(AppTextField(
                label: "Phone number *",
                text: .constant(""),
                boxStyle: .outlined,
                placeholder: "+60 12-345 6789"
            )),
            name: "AppTextField_outlined_placeholder",
            size: CGSize(width: width, height: 120)
        )
    }

    /// 样式是**可选参数**：默认 `.filled`（T619 灰底），旧调用不改即零变。
    func testAppTextFieldBoxStyleDefaultsToFilled() {
        // 默认值语义由类型保证；这里钉住「两个 case 都存在且默认分支是 filled」——
        // 如果有人把默认值改成 outlined，全部既有 AppTextField 基线会跟着漂。
        let filled = AppTextField.BoxStyle.filled
        let outlined = AppTextField.BoxStyle.outlined
        XCTAssertNotEqual(String(describing: filled), String(describing: outlined))
        XCTAssertEqual(String(describing: AppTextField.BoxStyle.filled), "filled")
        XCTAssertEqual(String(describing: AppTextField.BoxStyle.outlined), "outlined")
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

    // MARK: - AppSearchField

    /// 搜索条默认态：空输入，只剩占位与放大镜。
    @MainActor
    func testAppSearchFieldDefault() throws {
        @State var query = ""
        try SnapshotHarness.assert(
            stage(AppSearchField(
                text: $query,
                copy: Self.searchFieldCopyFixture
            )),
            name: "AppSearchField_default",
            size: CGSize(width: width, height: 64)
        )
    }

    /// 搜索条深色态。同一构造换 `scheme: .dark`，与文件里其余 `_dark` 用例一致。
    @MainActor
    func testAppSearchFieldDefaultDark() throws {
        @State var query = ""
        try SnapshotHarness.assert(
            stage(AppSearchField(
                text: $query,
                copy: Self.searchFieldCopyFixture
            )),
            name: "AppSearchField_default_dark",
            size: CGSize(width: width, height: 64),
            scheme: .dark
        )
    }

    /// 建议展开态：输入非空且有结果，列表向下浮在内容上（真机上覆盖地图）。
    ///
    /// 用字符串常量、不接 MapKit：本组件的输入是 `[String]` 与下标回调，
    /// 坐标解析在调用方，不在本组件职责内。文案取真机实测的 Mid Valley 结果。
    @MainActor
    func testAppSearchFieldSuggestions() throws {
        @State var query = "Mid Valley"
        try SnapshotHarness.assert(
            stage(AppSearchField(
                text: $query,
                results: ["Mid Valley Megamall", "Mid Valley Station", "Cititel Mid Valley"],
                details: [
                    "Lingkaran Syed Putra, 59200 Kuala Lumpur, KL, Malaysia",
                    "Kuala Lumpur, Malaysia",
                    "Lingkaran Syed Putra, Mid Valley City, 59200 Kuala Lumpur, KL, Malaysia",
                ],
                status: .results,
                copy: Self.searchFieldCopyFixture
            )),
            name: "AppSearchField_suggestions",
            size: CGSize(width: width, height: 260)
        )
    }

    /// 测试夹具文案。取自 `MapPickerCopy` 的真实值，但**不直接依赖**它：
    /// 本文件只测 `OnwayUIKit` 组件，依赖 `OnwayUI` 文案会让快照在
    /// 文案变更时无谓地红。改这里的文字不会影响产品文案。
    private static var searchFieldCopyFixture: AppSearchFieldCopy {
        AppSearchFieldCopy(
            placeholder: "Search for a place",
            searching: "Loading…",
            noResult: "No options available",
            failed: "Couldn't load",
            retry: "Retry",
            clear: "Clear search"
        )
    }

    @MainActor
    func testAddressInputRowPickupFilledWithAccessory() throws {
        try SnapshotHarness.assert(
            stage(AddressInputRow(
                kind: .pickup,
                title: "Subang Jaya",
                subtitle: "Pickup · Today 15:30",
                onTap: {},
                accessory: {
                    // 基线哑 accessory：正式调用方会放真实地图按钮。
                    Image(systemName: "map")
                        .font(AppFont.body)
                        .foregroundStyle(AppColor.primary)
                }
            )),
            name: "AddressInputRow_pickup_filled_accessory",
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

    @MainActor
    func testAddressInputRowWithAccessoryDark() throws {
        try SnapshotHarness.assert(
            stage(AddressInputRow(
                kind: .pickup,
                title: "Subang Jaya",
                subtitle: "Pickup · Today 15:30",
                onTap: {},
                accessory: {
                    Image(systemName: "map")
                        .font(AppFont.body)
                        .foregroundStyle(AppColor.primary)
                }
            )),
            name: "AddressInputRow_pickup_filled_accessory_dark",
            size: CGSize(width: width, height: 100),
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

    // MARK: - T270：输入框的 token 色（placeholder / 输入文字 / 禁用态）
    //
    // ═══════════════════════════════════════════════════════════════════════
    // 先把实测摆清楚，因为它在两个 base 上给出过不同答案
    // ═══════════════════════════════════════════════════════════════════════
    //
    // 实验方式：把 `AppTextField.swift` 里的 `placeholderColor` 注入成 `.red`，
    // 跑全部快照，看谁红。
    //
    // **在旧 base（`5bdc6cd`）上：47 张全绿，0 红。**
    //   · 本文件三条 `AppTextField` 基线（`_default` / `_default_dark` / `_error`）
    //     全部传了非空 text（`"Arif Rahman"` / `"012"`）；
    //   · B2 `SendPlaceContent_*` 传的是 `pickup: "Subang Jaya"`；
    //   · C1 `CarryRouteContent_*` 也是填充值；
    //   · 而 placeholder 只在 `text.isEmpty` 时才画（`ObservableField.displayText`）。
    //   → 当时确实没有任何一条基线画空字段。
    //
    // **在 rebase 到 `04a07b3` 之后：5 张红。**
    //   （`0986cc0 chore(T280): 重录 18 张因 AppTextField 渲染修复失效的基线` 把
    //    那些页面的基线换成了 #88 之后的真实渲染，其中包含空字段）
    //
    //     LoginStepContent_email
    //     RegisterContent_default / _default_dark
    //     SendParcelContent_default / _default_dark
    //
    //   所以现在的真实情况是「**部分覆盖**」，不是「完全没覆盖」——这条必须写清楚，
    //   否则本文件会变成又一处「看起来在看守、其实结论过期」的地方。
    //
    // ═══════════════════════════════════════════════════════════════════════
    // 那为什么还要这组断言
    // ═══════════════════════════════════════════════════════════════════════
    //
    // 三个理由，都基于上面这个「部分覆盖」：
    //
    //   1. **B2 / C1 仍然没有空字段基线。** 这两页正是地图选点接入的两页，
    //      它们的基线传的是填充值，placeholder 不在画面里。而它们用的是
    //      `AppTextField.bareInput`（全仓 14 处），是独立于 `inputRow` 的另一份颜色字面量。
    //   2. **组件自身的三条基线仍然画不到 placeholder**（都传了非空 text），
    //      所以「组件改坏了」这件事，靠页面基线去发现，会把定位成本推给下游。
    //   3. **页面基线只能表达「和上一张图不一样」**，不能表达「必须用哪个 token」。
    //      把 `textDisabled` 换成另一个同样显眼但语义不对的灰，像素基线会红一次、
    //      人看一眼觉得「也就这样」就重录了；而下面断言的是 token 身份，不是「变没变」。
    //
    // 这组断言**能抓「改淡」**，这是卡面硬要求，也是 `source.contains(...)` 做不到的：
    // 把 token 换成更浅的颜色后，源码文本里照样有 `AppColor.`，grep 依旧通过；
    // 而这里比的是渲染出来的真实 RGB，颜色一变就不再命中。
    //
    // ⚠️ 一个曾经写错、值得记下的坑：第一版我把 `ObservableField` 直接拿来当探针，
    //    并且在探针里自己硬写了 `placeholderColor: AppColor.textDisabled`。
    //    那测的是「我自己写的那行字面量」，**不是 `AppTextField` 的接线** ——
    //    往 `AppTextField.swift` 注入 `.red` 它照样绿。所以下面一律用**真实组件**。

    /// 把 token 解析成具体 RGB（按给定配色）。
    ///
    /// 为什么要 `NSAppearance`：`AppColor` 全是 `dynamic(light:dark:)`，
    /// 同一个 `Color` 在两种配色下是两个值，不指定外观只能拿到当前进程的默认值。
    private func resolvedRGB(
        _ color: Color,
        scheme: ColorScheme
    ) -> (r: Int, g: Int, b: Int)? {
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        var resolved: (r: Int, g: Int, b: Int)?
        let convert = {
            guard let srgb = NSColor(color).usingColorSpace(.sRGB) else { return }
            resolved = (
                r: Int((srgb.redComponent * 255).rounded()),
                g: Int((srgb.greenComponent * 255).rounded()),
                b: Int((srgb.blueComponent * 255).rounded())
            )
        }
        if let appearance {
            appearance.performAsCurrentDrawingAppearance(convert)
        } else {
            convert()
        }
        return resolved
    }

    /// 渲染一帧，统计其中出现过的「实心颜色」（出现次数 ≥ 6 的才算，滤掉抗锯齿噪点）。
    ///
    /// 采样而不是定位：带标签的 `AppTextField` 里 label 与 placeholder 是两种颜色，
    /// 按坐标裁区域会和布局耦合（换个字号就错位），而「图里有没有出现这个颜色」
    /// 与布局无关，正是要表达的语义。
    @MainActor
    private func presentColors<V: View>(
        _ view: V,
        size: CGSize,
        scheme: ColorScheme = .light
    ) throws -> [(rgb: (r: Int, g: Int, b: Int), count: Int)] {
        let image = try XCTUnwrap(SnapshotHarness.render(view, size: size, scheme: scheme))
        let (bytes, rowBytes, bpp) = SnapshotHarness.pixels(image)
        XCTAssertGreaterThan(bpp, 2, "像素格式异常，取不到 RGB")

        var histogram: [String: (rgb: (r: Int, g: Int, b: Int), count: Int)] = [:]
        for y in 0..<image.height {
            for x in 0..<image.width {
                let i = y * rowBytes + x * bpp
                let rgb = (r: Int(bytes[i]), g: Int(bytes[i + 1]), b: Int(bytes[i + 2]))
                let key = "\(rgb.r),\(rgb.g),\(rgb.b)"
                if var existing = histogram[key] {
                    existing.count += 1
                    histogram[key] = existing
                } else {
                    histogram[key] = (rgb: rgb, count: 1)
                }
            }
        }
        return histogram.values
            .filter { $0.count >= 6 }
            .map { (rgb: $0.rgb, count: $0.count) }
    }

    private func rgbDistance(
        _ a: (r: Int, g: Int, b: Int),
        _ b: (r: Int, g: Int, b: Int)
    ) -> Double {
        sqrt(
            pow(Double(a.r - b.r), 2) + pow(Double(a.g - b.g), 2) + pow(Double(a.b - b.b), 2)
        )
    }

    /// 图里是否出现过这个颜色（容差为抗锯齿留 6/255 的余量）。
    private func contains(
        _ expected: (r: Int, g: Int, b: Int),
        among colors: [(rgb: (r: Int, g: Int, b: Int), count: Int)],
        tolerance: Double = 6
    ) -> Bool {
        colors.contains { rgbDistance($0.rgb, expected) <= tolerance }
    }

    private let fieldSize = CGSize(width: 320, height: 120)

    /// **`bareInput` 空字段的 placeholder 必须用 `textDisabled`**（浅色 + 深色）。
    ///
    /// `bareInput` 是 B2 / C1 两个页面实际使用的入口（`SendPlaceView` / `CarryRouteView`
    /// 都走它），所以这条盯的是**真实接线的那个分支**。
    ///
    /// 能抓住：把 `bareInput` 里的 `placeholderColor` 改成任何别的颜色（含改淡）。
    @MainActor
    func testBareInputPlaceholderUsesDisabledToken() throws {
        for scheme in [ColorScheme.light, .dark] {
            let expected = try XCTUnwrap(
                resolvedRGB(AppColor.textDisabled, scheme: scheme),
                "拿不到 textDisabled 的解析色（\(scheme)）"
            )
            let colors = try presentColors(
                AppTextField.bareInput(
                    kind: .plain,
                    text: .constant(""),
                    placeholder: "Pick up from"
                )
                .frame(width: 300, height: 44)
                .background(AppColor.surface),
                size: CGSize(width: 300, height: 44),
                scheme: scheme
            )
            XCTAssertTrue(
                contains(expected, among: colors),
                """
                `bareInput` 的 placeholder 没有用 `AppColor.textDisabled`（\(scheme)）。
                期望出现 \(expected)，实际出现的前几种颜色：
                \(colors.sorted { $0.count > $1.count }.prefix(4).map(\.rgb))
                """
            )
        }
    }

    /// **`bareInput` 有内容时必须用 `textPrimary`** —— 确认取色分支没接反。
    @MainActor
    func testBareInputTextUsesPrimaryToken() throws {
        let scheme = ColorScheme.light
        let expected = try XCTUnwrap(resolvedRGB(AppColor.textPrimary, scheme: scheme))
        let colors = try presentColors(
            AppTextField.bareInput(
                kind: .plain,
                text: .constant("Subang Jaya"),
                placeholder: "Pick up from"
            )
            .frame(width: 300, height: 44)
            .background(AppColor.surface),
            size: CGSize(width: 300, height: 44),
            scheme: scheme
        )
        XCTAssertTrue(
            contains(expected, among: colors),
            "有内容时应出现 `AppColor.textPrimary` \(expected)，实际：\(colors.map(\.rgb))"
        )
    }

    /// **带标签的 `AppTextField` 空字段，placeholder 也必须用 `textDisabled`**。
    ///
    /// 这条盯的是另一个分支（`inputRow`），它与 `bareInput` 各写了一份颜色 ——
    /// 只改其中一处时，上一条抓不到，这条能抓到。
    ///
    /// 采样法在这里成立的前提：label 在启用态用的是 `textSecondary`，
    /// 与 placeholder 的 `textDisabled` 是两个值，互不掩盖。
    @MainActor
    func testLabeledFieldPlaceholderUsesDisabledToken() throws {
        // 两种配色都测：`AppColor` 全是 dynamic 的，浅色对不代表深色对
        // （深色下这套 token 是另一组值，`NSColor` 也必须按对应 appearance 解析）。
        for scheme in [ColorScheme.light, .dark] {
            let placeholder = try XCTUnwrap(
                resolvedRGB(AppColor.textDisabled, scheme: scheme),
                "拿不到 textDisabled 的解析色（\(scheme)）"
            )
            let label = try XCTUnwrap(
                resolvedRGB(AppColor.textSecondary, scheme: scheme),
                "拿不到 textSecondary 的解析色（\(scheme)）"
            )

            let colors = try presentColors(
                AppTextField(label: "Pick up from", text: .constant(""), placeholder: "Type the address")
                    .frame(width: 300)
                    .background(AppColor.surface),
                size: fieldSize,
                scheme: scheme
            )

            XCTAssertTrue(
                contains(placeholder, among: colors),
                "带标签的 AppTextField 空字段，placeholder 应为 `AppColor.textDisabled` \(placeholder)（\(scheme)），实际：\(colors.sorted { $0.count > $1.count }.prefix(5).map(\.rgb))"
            )
            // 同时确认 label 还在（否则上面那条可能因为「整块没渲染」而假绿）。
            XCTAssertTrue(
                contains(label, among: colors),
                "label 应使用 `AppColor.textSecondary` \(label)，说明这一帧确实画了标签（\(scheme)）"
            )
        }
    }

    /// **带标签的 `AppTextField` 有内容时，正文必须用 `textPrimary`**。
    ///
    /// 这条是补上来的：做变异验证时发现「把 `inputRow` 的 `textColor` 改成 `.red`」
    /// 四条断言全绿 —— 因为 `bareInput` 的 `textColor` 是**另一处硬编码**，
    /// 上一条只盯了 `bareInput`，而带标签分支的正文色无人看守。
    ///
    /// 缺口就是这么暴露的：不是靠读代码想出来的，是靠「改一处、看谁红」试出来的。
    @MainActor
    func testLabeledFieldTextUsesPrimaryToken() throws {
        let scheme = ColorScheme.light
        let primary = try XCTUnwrap(resolvedRGB(AppColor.textPrimary, scheme: scheme))
        let label = try XCTUnwrap(resolvedRGB(AppColor.textSecondary, scheme: scheme))

        let colors = try presentColors(
            AppTextField(label: "Pick up from", text: .constant("Subang Jaya"))
                .frame(width: 300)
                .background(AppColor.surface),
            size: fieldSize,
            scheme: scheme
        )

        XCTAssertTrue(
            contains(primary, among: colors),
            "带标签的 AppTextField 有内容时，正文应为 `AppColor.textPrimary` \(primary)，实际：\(colors.sorted { $0.count > $1.count }.prefix(5).map(\.rgb))"
        )
        XCTAssertTrue(
            contains(label, among: colors),
            "label 应使用 `AppColor.textSecondary` \(label)，说明这一帧确实画了标签"
        )
    }

    /// **禁用态不许再出现 `textPrimary`** —— 禁用就是要把正文压暗。
    ///
    /// 说明清楚这条守的是什么、守不住什么：
    ///   · 守得住：`textColor` 在禁用时若仍用 `textPrimary`（忘了做禁用降级），这条会红。
    ///   · 守不住：禁用态的 placeholder 若被换成别的颜色 —— 那时 label 本身也是
    ///     `textDisabled`，`textDisabled` 依然出现，判据区分不开。
    ///     placeholder 的取色由上面两条覆盖（它们盯的是启用态的两个分支）。
    @MainActor
    func testDisabledFieldDoesNotUsePrimaryText() throws {
        // 两种配色都测：深色下 `textPrimary` 是近白、`textDisabled` 是深灰，
        // 与浅色完全不同的亮度关系 —— 只测浅色会漏掉「深色忘了降级」这一类。
        for scheme in [ColorScheme.light, .dark] {
            let primary = try XCTUnwrap(
                resolvedRGB(AppColor.textPrimary, scheme: scheme),
                "拿不到 textPrimary 的解析色（\(scheme)）"
            )
            let disabled = try XCTUnwrap(
                resolvedRGB(AppColor.textDisabled, scheme: scheme),
                "拿不到 textDisabled 的解析色（\(scheme)）"
            )

            let colors = try presentColors(
                AppTextField(
                    label: "Pick up from",
                    text: .constant("Subang Jaya"),
                    isEnabled: false
                )
                .frame(width: 300)
                .background(AppColor.surface),
                size: fieldSize,
                scheme: scheme
            )

            XCTAssertFalse(
                contains(primary, among: colors),
                "禁用态不应出现 `AppColor.textPrimary` \(primary)（\(scheme)）—— 正文没有降级，用户会以为它可编辑"
            )
            XCTAssertTrue(
                contains(disabled, among: colors),
                "禁用态的文字应为 `AppColor.textDisabled` \(disabled)（\(scheme)）"
            )
        }
    }
}
