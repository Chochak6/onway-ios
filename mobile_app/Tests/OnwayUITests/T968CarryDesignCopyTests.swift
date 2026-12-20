import XCTest
import OnwayDomain
@testable import OnwayUI

/// T968 · 设计 27/28/30 文案与样式对齐（T963 二轮 P2）。
///
/// 守住：
///   · 27 副标「今天顺路的活」、路线条浅 teal 底、车型「四轮 · 中型」；
///   · 28 标题「任务详情」（任务号作副标）、按钮「接这一单」、字段「顺路 / 是，0.8 公里」；
///   · 30 空态标题/说明按设计原文；
///   · T958 的数据驱动/接受→29/空态逻辑不动（由既有 T958CarryChainTests 看守）。
final class T968CarryDesignCopyTests: XCTestCase {

    private func packageRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/OnwayUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // mobile_app
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: packageRoot().appendingPathComponent(path), encoding: .utf8)
    }

    /// 从 carry 分片读 zh-Hans（不依赖测试进程当前语言）。
    private func zh(_ key: String) throws -> String {
        let data = try Data(contentsOf: packageRoot().appendingPathComponent("localization/pieces/carry.xcstrings"))
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try XCTUnwrap(root["strings"] as? [String: Any])
        let entry = try XCTUnwrap(strings[key] as? [String: Any], "carry.xcstrings 缺 \(key)")
        let locs = try XCTUnwrap(entry["localizations"] as? [String: Any])
        let zhLoc = try XCTUnwrap(locs["zh-Hans"] as? [String: Any])
        let unit = try XCTUnwrap(zhLoc["stringUnit"] as? [String: Any])
        return try XCTUnwrap(unit["value"] as? String)
    }

    func testDesignCopyInCarryCatalog() throws {
        XCTAssertEqual(try zh("carry.available.subtitle"), "今天顺路的活")
        XCTAssertEqual(try zh("carry.available.empty.title"), "这条路线暂时没有顺路的活")
        XCTAssertEqual(try zh("carry.available.empty.message"), "有人发布请求时会出现在这里。")
        XCTAssertEqual(try zh("carry.task.title"), "任务详情")
        XCTAssertEqual(try zh("carry.task.accept"), "接这一单")
        XCTAssertEqual(try zh("carry.task.fitsRoute"), "顺路")
        XCTAssertEqual(try zh("carry.task.noExtraFees"), "寄件方佣金 · 无额外费用")
        XCTAssertEqual(try zh("carry.task.accept.note"), "接单后此订单将分配给你，接单后无法取消。")
        XCTAssertEqual(try zh("carry.unit.km"), "公里")
    }

    func testTaskDetailCopyResolvesAndDistanceFormats() {
        let title = TaskDetailCopy.title
        XCTAssertFalse(title.hasPrefix("carry.task."), "标题回显成 key：\(title)")
        XCTAssertTrue(title == "任务详情" || title == "Job details", "标题应为「任务详情」/ Job details，实际：\(title)")
        XCTAssertTrue(TaskDetailCopy.accept == "接这一单" || TaskDetailCopy.accept == "Take this job", "按钮文案：\(TaskDetailCopy.accept)")
        XCTAssertTrue(TaskDetailCopy.fitsRoute == "顺路" || TaskDetailCopy.fitsRoute == "On your route", "顺路字段标签：\(TaskDetailCopy.fitsRoute)")

        let value = TaskDetailCopy.distanceText("0.8 km")
        XCTAssertFalse(value.contains("+"), "顺路距离不带 + 前缀：\(value)")
        XCTAssertTrue(value.contains("0.8"), "保留距离数值：\(value)")
        XCTAssertTrue(value.contains("公里") || value.contains("km"), "距离单位走 L10n：\(value)")
        XCTAssertEqual(TaskDetailCopy.distanceText("+1.2 km"), TaskDetailCopy.distanceText("1.2 km"), "正号前缀应被规范化去掉")
    }

    func testTaskDetailHeaderAndFieldsFollowDesign() throws {
        let task = try source("Sources/OnwayUI/Carry/TaskDetailView.swift")
        XCTAssertTrue(task.contains("title: TaskDetailCopy.title"), "28 页头标题应为「任务详情」")
        XCTAssertTrue(task.contains("subtitle: task.requestId"), "任务号应作为副标保留")
        XCTAssertTrue(task.contains("TaskDetailCopy.distanceText(detour)"), "顺路值应本地化单位并去 + 号")
        XCTAssertFalse(task.contains("Text(task.serviceType)"), "设计 28 的报价卡不显示 EXPRESS 等额外行")
        // 既有结构不动：4 处 AppKeyValueRow、canAccept/state.isButtonDisabled 判定保留。
        XCTAssertTrue(task.contains("task.canAccept && !state.isButtonDisabled && isActionAvailable"))
        XCTAssertEqual(task.components(separatedBy: "AppKeyValueRow(").count - 1, 4, "TaskDetail 仍应恰好 4 处 AppKeyValueRow")
    }

    func testCarryAvailableRouteCardUsesTealSurface() throws {
        let available = try source("Sources/OnwayUI/Carry/CarryAvailableView.swift")
        XCTAssertTrue(available.contains("routeCardSurface"), "27 路线条应有独立表面")
        XCTAssertTrue(available.contains("AppGlassColor.teal2"), "路线条应叠品牌青柔光（设计 27 浅 teal）")
        XCTAssertTrue(available.contains("AppGlassColor.soft2"), "路线条渐变尾色应为品牌柔底")
        XCTAssertTrue(available.contains("AppGlassLevel.glassStrong"), "底仍走 L2 玻璃")
        // 任务卡仍是白玻璃卡；空态分支仍由 loaded(jobs: []) 进入（T958 行为不动）。
        XCTAssertTrue(available.contains("if jobs.isEmpty {"))
        XCTAssertTrue(available.contains("AppGlassCard(.glass)"))
    }

    func testHomeRouteDetailUsesVehicleSummary() throws {
        let home = try source("Sources/OnwayUI/Home/HomeView.swift")
        XCTAssertTrue(home.contains("CarryOrderDisplay.vehicleSummaryText("), "27 顶部车型应走「类型 · 档位」")
        XCTAssertTrue(home.contains("size: carryOrderDraft.vehicleSize"), "车型档位取草稿 vehicleSize")
        XCTAssertFalse(home.contains("CarryOrderDisplay.vehicleTypeText(carryOrderDraft.vehicleType)"), "不得只显示「四轮」丢掉「中型」")
    }
}
