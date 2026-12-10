import XCTest
@testable import OnwayUI

/// 首页分段状态机的纯逻辑测试。
///
/// ## 为什么这些断言不能靠快照代替
///
/// 快照只能证明「某一帧长什么样」。它证明不了：
///   · 点当前段到底有没有触发重算（画面本来就一样，看不出区别）
///   · `select` 的返回值对不对（像素里没有返回值）
///   · 某个分段该显示哪些内容块（两张基线不覆盖映射错的组合）
///
/// 这三件事都是**逻辑**，所以放在这里用断言钉住；视觉由
/// `HomeSegmentStateSnapshotTests` 的两张基线看守。
///
/// ## 与 IA-FLOW §2.4.2 的对应
///
/// 「点当前段不回调、不重算、不闪动」那一条，落点就在 `select` 的返回值：
/// 返回 false 表示没有变化，调用方据此不做副作用。原语那一层也用
/// `guard !isSelected else { return }` 兜了一层，两层都要有测试。
final class HomeSegmentStateTests: XCTestCase {

    // MARK: - 初始状态

    /// 默认初始值是 `.send`。
    ///
    /// 为什么必须是 send：寄件人发起请求是交易的起点，承运是响应方。
    /// 默认值表达的是「先有需求」，这条约定如果被无声改掉，
    /// 首页首屏就会从「发布寄件请求」变成「发布承运路线」——
    /// 而这在快照里可能只表现为一处文案变化，很难看出是主路径被换了。
    func testDefaultSelectionIsSend() {
        let state = HomeSegmentState()
        XCTAssertEqual(state.selected, .send, "首页默认分段必须是 .send（寄件是交易起点）")
    }

    /// 可以显式指定初始分段（深链 `/home?segment=carry` 用）。
    func testCustomInitialSelection() {
        let state = HomeSegmentState(selected: .carry)
        XCTAssertEqual(state.selected, .carry)
    }

    // MARK: - select 的返回值

    /// 切到**另一段**：返回 true，且状态真的变了。
    ///
    /// 返回值 true 的含义是「确实变了，调用方可以做副作用」。首页当前没有
    /// 副作用可做，但返回值这条约定要让后续接数据的人能依赖。
    func testSelectDifferentSegmentReturnsTrueAndMutates() {
        var state = HomeSegmentState(selected: .send)

        let changed = state.select(.carry)

        XCTAssertTrue(changed, "从 send 切到 carry 必须报告「有变化」")
        XCTAssertEqual(state.selected, .carry, "select 之后 selected 必须是新分段")
    }

    /// 切**当前段**：返回 false，且状态不变。
    ///
    /// 这是 §2.4.2「点当前段不回调、不重算、不闪动」的逻辑落点。
    /// 如果这里返回 true，调用方会做一次无意义的重算，
    /// 在有数据的情况下就会出现「内容没变但闪一下」。
    func testSelectCurrentSegmentReturnsFalse() {
        var state = HomeSegmentState(selected: .send)

        let changed = state.select(.send)

        XCTAssertFalse(changed, "点当前段必须返回 false —— 没有变化就没有副作用")
        XCTAssertEqual(state.selected, .send, "点当前段不应改变状态")
    }

    /// 来回切两次：每次切换都报告一次变化，状态跟随。
    ///
    /// 覆盖「A → B → A」这条真实路径，确认 select 不是只在第一次生效
    /// （比如误写成「只要切过一次就永远返回 true」或「永远返回 false」）。
    func testSelectRoundTrip() {
        var state = HomeSegmentState(selected: .send)

        XCTAssertTrue(state.select(.carry))
        XCTAssertEqual(state.selected, .carry)

        XCTAssertTrue(state.select(.send))
        XCTAssertEqual(state.selected, .send)
    }

    /// 连续点同一个段两次：第二次必须返回 false。
    ///
    /// 用户连点两下是常见行为。第一下改变状态，第二下不能又报告一次变化，
    /// 否则就是「点当前段」那条规则在连续操作下失效。
    func testSelectSameSegmentTwiceOnlyFirstChanges() {
        var state = HomeSegmentState(selected: .send)

        XCTAssertTrue(state.select(.carry), "第一次切到 carry 应报告变化")
        XCTAssertFalse(state.select(.carry), "第二次点同一个段不应再报告变化")
    }

    // MARK: - visibleSections 归属

    /// `.send` 段只显示寄件入口。
    func testVisibleSectionsForSend() {
        let state = HomeSegmentState(selected: .send)
        XCTAssertEqual(state.visibleSections, [.sendEntry])
    }

    /// `.carry` 段只显示承运入口。
    func testVisibleSectionsForCarry() {
        let state = HomeSegmentState(selected: .carry)
        XCTAssertEqual(state.visibleSections, [.carryEntry])
    }

    /// 切换后 `visibleSections` 立刻跟随。
    ///
    /// 单独测 `selected` 是不够的：如果 `visibleSections` 是缓存的、
    /// 或者实现里写死了某个值，上面的两条断言都能过而这条会挂。
    func testVisibleSectionsFollowSelection() {
        var state = HomeSegmentState(selected: .send)
        XCTAssertEqual(state.visibleSections, [.sendEntry])

        state.select(.carry)
        XCTAssertEqual(state.visibleSections, [.carryEntry], "切换后内容块必须立刻跟随")

        state.select(.send)
        XCTAssertEqual(state.visibleSections, [.sendEntry])
    }

    /// 两段的可见块**互不重叠**，且都不为空。
    ///
    /// 「本段不出现另一段的入口」是 SCREENS.md H-01 的禁止项
    /// （Send 段不出现承运入口、Carry 段不出现寄件入口）。
    /// 用集合关系断言，比逐条比对更不容易在加内容块时漏掉。
    func testSegmentsDoNotShareSections() {
        let send = HomeSection.allCasesFor(.send)
        let carry = HomeSection.allCasesFor(.carry)

        XCTAssertFalse(send.isEmpty, "send 段必须至少有一个内容块")
        XCTAssertFalse(carry.isEmpty, "carry 段必须至少有一个内容块")
        XCTAssertTrue(
            Set(send).isDisjoint(with: Set(carry)),
            "两段的内容块不能重叠 —— 否则一个入口会同时出现在两边"
        )
    }

    /// 每个 `HomeSection` 的 `segment` 归属必须与「它出现在哪一段」一致。
    ///
    /// 这条是防「映射写反」：如果 `allCasesFor(.send)` 返回 `[.carryEntry]`，
    /// 上面几条断言仍可能各自通过（因为它们是成对写的），而这条会直接挂。
    func testSectionSegmentOwnershipMatchesAllCasesFor() {
        for segment in HomeSegment.allCases {
            let sections = HomeSection.allCasesFor(segment)
            for section in sections {
                XCTAssertEqual(
                    section.segment, segment,
                    "\(section) 被放在 \(segment) 段下，但它的 segment 归属是 \(section.segment)"
                )
            }
        }
    }

    // MARK: - 分段枚举本身

    /// 固定 2 个分段，且标签 key 用的是动词。
    ///
    /// 「固定 2 个」是 §2.4.2 的硬要求（原语支持 1–4，但首页只用 2 个）。
    /// 「key 里不能有 sender/carrier」是 IA-FLOW §3.1 的命名要求——
    /// 名词听起来像账号身份。这条在这里机器化，避免以后改 key 时滑回去。
    func testSegmentCountIsTwoAndKeysAreVerbs() {
        XCTAssertEqual(HomeSegment.allCases.count, 2, "首页固定 2 个分段（Send / Carry）")

        for segment in HomeSegment.allCases {
            let key = segment.titleKey.lowercased()
            XCTAssertFalse(key.contains("sender"), "分段 key 不得含 sender：\(segment.titleKey)")
            XCTAssertFalse(key.contains("carrier"), "分段 key 不得含 carrier：\(segment.titleKey)")
        }
    }

    /// 两个分段是不同的 case（防止有人把它们合并成一个）。
    func testSegmentsAreDistinct() {
        XCTAssertNotEqual(HomeSegment.send, HomeSegment.carry)
    }

    // MARK: - 文案禁止项（IA-FLOW §3.1 / §3.2）

    /// 首页全部可见文案不得出现身份语义。
    ///
    /// 这条为什么必须是测试而不是 review 时的「我记得别写」：
    /// 第一版英文说明写的是 "Carriers travelling your route can take it."，
    /// 编译通过、快照也正常，只有人眼看截图才发现多了个名词 Carriers——
    /// 而名词听起来像账号身份，正是 IA-FLOW §3.1 明令不要的东西
    /// （「同一个 User 账号的两种工作流，不是账号属性」）。
    ///
    /// 现在 `HomeCopy.allStrings` 把它们集中起来，这里逐条扫。
    /// 新增文案必须同时加进 `allStrings`，否则这条断言就有漏网的位置。
    func testHomeCopyHasNoIdentityWording() {
        let strings = HomeCopy.allStrings
        XCTAssertFalse(strings.isEmpty, "首页文案清单不能为空 —— 空了这条断言等于没测")

        for text in strings {
            let lower = text.lowercased()
            for phrase in HomeCopy.forbiddenIdentityPhrases {
                XCTAssertFalse(
                    lower.contains(phrase.lowercased()),
                    "文案\" \(text) \"含禁止的身份语义片段\" \(phrase) \"（IA-FLOW §3.1 / §3.2）"
                )
            }
        }
    }

    /// 六条文案都必须真的取到值，不能是 L10n 找不到时原样返回的 key。
    ///
    /// `L10n.text(_:)` 取不到译文时返回 key 本身，**不报错也不崩**。
    /// 所以「key 在 .xcstrings 里漏了」这种事只有在界面上才会被发现，
    /// 而首页是很晚才被人看到的页面。这条断言把「文案 == key」变成失败。
    func testHomeCopyStringsAreLocalizedNotRawKeys() {
        let expectedKeys = [
            "home.send.entry.title", "home.send.entry.body", "home.send.entry.action",
            "home.carry.entry.title", "home.carry.entry.body", "home.carry.entry.action",
        ]
        let resolved = HomeCopy.allStrings
        XCTAssertEqual(resolved.count, expectedKeys.count)

        for (text, key) in zip(resolved, expectedKeys) {
            XCTAssertNotEqual(text, key, "文案 \(key) 没有译文，界面会直接显示 key")
            XCTAssertFalse(text.isEmpty, "文案 \(key) 是空串")
        }
    }
}
