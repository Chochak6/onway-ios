import XCTest
import SwiftUI
import OnwayDomain
import OnwaySnapshotSupport
import OnwayUIKit
@testable import OnwayUI

/// C5 可接任务详情的像素基线与结构断言。
///
/// 拍 `TaskDetailContent` 而不是 `TaskDetailView`：
/// 外壳套了 `AppScreen`，body 是 `ScrollView`，而 `ImageRenderer`
/// 不布局 scroll content —— 拍外壳只会得到一张纯背景（门禁判假基线）。
///
/// 三张基线对应三个用户真实会看到的分支：
///   · `default`      主态：能接
///   · `default_dark` 主态深色
///   · `taken`        **被抢态** —— 本卡的重点，它要证明「被抢」长得不像普通错误
///
/// ⚠️ 基线必须人眼看。G-25 只查「代码引用的 key 在 catalog 里存在」，
/// 不查「这个 key 渲染出来对不对」。C8 那次三张图整页显示 key 原文，
/// build ✓ / 563 测试 ✓ / gate ✓ 三绿全废 —— 发现它的唯一方式是打开 PNG。
final class TaskDetailSnapshotTests: XCTestCase {

    private let width: CGFloat = 358

    /// 内容层套页面底色与边距。
    ///
    /// 按卡面要求用 `AppColor.background`，不用 `AppBackdrop`：
    /// 内容层基线的目的是看守布局与文案，不是看守玻璃材质。
    private func stage<V: View>(
        _ view: V,
        scheme: ColorScheme = .light
    ) -> some View {
        view
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
            .environment(\.colorScheme, scheme)
    }

    // MARK: - 样例

    /// 主态样例：字段全填，能接。
    ///
    /// 刻意**全填**而不是留一半 nil：基线要能看守「所有区块都画出来了」，
    /// 缺字段的形态由下面的结构断言管（`notesCard` 整行隐藏）。
    private var filledTask: TaskDetail {
        TaskDetail(
            requestId: "GP-2614",
            cargoName: "Small parcel",
            specText: "Birthday gift · 2 kg · Medium",
            serviceType: "EXPRESS",
            pickupLabel: "Pavilion KL",
            dropoffLabel: "Mid Valley Megamall",
            pickupDistanceText: "12.4 km away",
            windowText: "Today 14:00–18:00",
            fitsRoute: true,
            detourText: "+1.2 km",
            offeredPrice: Money(cents: 1_800),
            senderName: "Siti Aminah",
            senderPhone: nil,
            cargoInfo: "Two boxes of books",
            orderNote: "Call before arriving"
        )
    }

    // MARK: - 像素基线

    @MainActor
    func testTaskDetailDefault() throws {
        try SnapshotHarness.assert(
            stage(TaskDetailContent(task: filledTask)),
            name: "TaskDetailContent_default",
            size: CGSize(width: width, height: 640),
            tolerance: 0.02
        )
    }

    @MainActor
    func testTaskDetailDefaultDark() throws {
        try SnapshotHarness.assert(
            stage(TaskDetailContent(task: filledTask), scheme: .dark),
            name: "TaskDetailContent_default_dark",
            size: CGSize(width: width, height: 640),
            scheme: .dark,
            tolerance: 0.02
        )
    }

    /// 被抢态 —— 本卡最重要的一张。
    ///
    /// 它要证明的是：这一态**不是**主态加一行红字，而是整块内容被
    /// 「Someone got there first + Back to available jobs」替换掉。
    /// 用户在这一屏看不到价格、顺路判定、路线 —— 因为那些已经没有意义了。
    @MainActor
    func testTaskDetailTaken() throws {
        try SnapshotHarness.assert(
            stage(TaskDetailContent(task: filledTask, state: .takenByOther)),
            name: "TaskDetailContent_taken",
            size: CGSize(width: width, height: 420),
            tolerance: 0.02
        )
    }

    // MARK: - 被抢态与「任务已不存在」必须是两种界面文案

    /// `takenByOther` 与 `gone` 的文案必须不同，且不得互相借用因果。
    ///
    /// 这条守的是**不编造原因**：404 可能是寄件方自己取消了，
    /// 把它说成「别人抢走了」会让用户学到「下次要更快」——而真实原因
    /// 与速度无关。编造原因比不解释更糟。
    func testTakenAndGoneCopyAreDifferent() {
        XCTAssertNotEqual(
            TaskDetailCopy.takenTitle, TaskDetailCopy.goneTitle,
            "被抢与已不存在的标题不能相同"
        )
        XCTAssertNotEqual(
            TaskDetailCopy.takenMessage, TaskDetailCopy.goneMessage,
            "被抢与已不存在的说明不能相同"
        )

        // gone 的文案里不得出现「别人/抢先/接走」这类因果断言
        let goneCopy = (TaskDetailCopy.goneTitle + TaskDetailCopy.goneMessage).lowercased()
        for forbidden in ["another", "someone", "first", "someone else", "taken by"] {
            XCTAssertFalse(
                goneCopy.contains(forbidden),
                "gone 态的文案里出现了「被别人接走」的因果断言「\(forbidden)」："
                + "404 可能是寄件方取消，编造原因会让用户误判"
            )
        }
    }

    /// 只有 `.failed` 给重试入口；`.takenByOther` 与 `.gone` 不给。
    ///
    /// 这条守的是 `AcceptState` 分成六个 case 的意义：
    /// 被抢重试永远不会成功，给一个必然失败的按钮比不给更糟。
    func testRetryCopyOnlyBelongsToFailedState() {
        // 被抢态引导的是「回到可接任务」，不是「重试」
        XCTAssertTrue(
            TaskDetailCopy.takenBack.lowercased().contains("back")
            || TaskDetailCopy.takenBack.contains("回到"),
            "被抢态的按钮文案应该是「回到可接任务」，实际：\(TaskDetailCopy.takenBack)"
        )
        XCTAssertFalse(
            TaskDetailCopy.takenBack.lowercased().contains("retry"),
            "被抢态不得出现 Retry —— 重试永远不会成功"
        )
    }

    // MARK: - 按钮禁用读的是 AcceptState，不是页面自己判

    /// `.submitting` / `.accepted` / `.takenByOther` / `.gone` 都禁用。
    ///
    /// 页面若自己写 `if state == .submitting || ...`，将来加 case 时
    /// 这里不会报错、只会静默漏掉。所以断言的是「页面用了 isButtonDisabled」。
    func testButtonDisabledComesFromAcceptState() throws {
        let source = try String(
            contentsOf: packageRoot.appendingPathComponent(
                "Sources/OnwayUI/Carry/TaskDetailView.swift"
            ),
            encoding: .utf8
        )
        XCTAssertTrue(
            source.contains("state.isButtonDisabled"),
            "按钮的禁用判定必须读 AcceptState.isButtonDisabled，"
            + "不能自己写 if state == .submitting || ..."
        )
    }

    // MARK: - 电话：接单前不画联系入口，也不画占位

    /// `senderPhone == nil` 时不得出现「接单后可见」这类占位文案。
    ///
    /// 那是把系统约束说成功能缺失 —— 用户会以为产品缺功能，
    /// 而不是「这是设计如此」。
    func testNilPhoneDoesNotRenderPlaceholder() {
        // 只在**与电话/寄件人相关**的那几条文案里查。
        //
        // 不能扫全量：`carry.task.accept.note` 里的 "You cannot cancel after
        // accepting" 是另一件事（接单后不能取消），扫全量会把它误判成
        // 「接单后可见」类占位 —— 第一版就是这么假红的。
        let phoneRelated = [
            TaskDetailCopy.sender,
            TaskDetailCopy.senderBid,
            TaskDetailCopy.noExtraFees,
        ].joined(separator: " ").lowercased()

        for forbidden in ["visible after", "shown after", "接单后可见", "接单后显示"] {
            XCTAssertFalse(
                phoneRelated.contains(forbidden),
                "寄件人相关文案里出现了「接单后可见」这类占位「\(forbidden)」—— "
                + "接单前不给电话是设计约束，不是功能缺失"
            )
        }

        // 更直接的一条：整份文案里不许出现「接单后才能看到电话」这种说法
        let all = TaskDetailCopy.allStrings.joined(separator: " ").lowercased()
        XCTAssertFalse(
            all.contains("phone after") || all.contains("phone visible"),
            "文案里出现了「电话要接单后才给」的占位说法 —— 那会把系统约束说成功能缺失"
        )
    }

    // MARK: - 文案

    /// 文案清单不得为空，且必须已经过 L10n（不是 key 原文）。
    func testAllStringsAreResolved() {
        let strings = TaskDetailCopy.allStrings
        XCTAssertEqual(strings.count, 26, "文案条数变了：增删层都要同步更新这条断言（T665 新增 accept 两句禁用理由）")
        for text in strings {
            XCTAssertFalse(text.isEmpty, "有一条文案解析成了空串")
            XCTAssertFalse(
                text.hasPrefix("carry.task.") || text.hasPrefix("a11y.task."),
                "文案回显成了 key 本身（\(text)）—— catalog 里缺这条"
            )
        }
    }

    /// 不得出现身份语义（IA-FLOW §3.1）。
    func testNoIdentityPhrases() {
        let all = TaskDetailCopy.allStrings.joined(separator: " ")
        for phrase in TaskDetailCopy.forbiddenIdentityPhrases {
            XCTAssertFalse(
                all.lowercased().contains(phrase.lowercased()),
                "文案里出现了身份语义「\(phrase)」——同一个账号两种工作流，不是身份属性"
            )
        }
    }

    // MARK: - 能构造出来

    @MainActor
    func testViewCanBeConstructed() {
        _ = TaskDetailView(task: filledTask)
        _ = TaskDetailView(task: filledTask, state: .takenByOther)
        _ = TaskDetailView(task: filledTask, state: .gone)
        _ = TaskDetailContent(task: filledTask, state: .failed)
        _ = TaskDetailContent(task: filledTask, state: .submitting)
        _ = TaskDetailContent(task: filledTask, state: .accepted(orderId: "O-1"))
    }

    // MARK: - 收尾

    /// 「因环境指纹不同而跳过」必须看得见。
    override func tearDown() {
        super.tearDown()
        let skipped = SnapshotHarness.skippedCrossEnvironment
        if !skipped.isEmpty {
            print("⚠️ 本轮因环境指纹不同跳过的基线：\(skipped.joined(separator: ", "))")
        }
    }

    // MARK: - 辅助

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // …/Tests/OnwayUITests
            .deletingLastPathComponent()   // …/Tests
            .deletingLastPathComponent()   // …/mobile_app
    }
}
