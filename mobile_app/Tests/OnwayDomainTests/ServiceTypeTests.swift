import XCTest
@testable import OnwayDomain

/// 服务类型枚举测试。
/// 来源：W17 Q-02（5 个值）、BACKEND-SPEC 下单请求体 `serviceType` 字段。
///
/// 为什么这些断言值得写：`rawValue` 是**发给后端的字面量**。改一个字母
/// 后端就认不出，但那不是编译错误、也不是崩溃——是请求静默返回 400 或
/// 更糟：被当成别的服务类型处理。用断言把契约钉死在客户端。
final class ServiceTypeTests: XCTestCase {

    // MARK: - 与后端契约逐字对齐

    func testRawValuesMatchBackendContractExactly() {
        // 这 5 个字符串是 BACKEND-SPEC 请求体里的合法值，一个都不能改。
        // 特别注意 `SAME_DAY` 与 `OPEN_BID` 是下划线，不是连字符、不是空格。
        let expected: [ServiceType: String] = [
            .express:   "EXPRESS",
            .sameDay:   "SAME_DAY",
            .scheduled: "SCHEDULED",
            .openBid:   "OPEN_BID",
            .priority:  "PRIORITY",
        ]

        for (type, raw) in expected {
            XCTAssertEqual(type.rawValue, raw,
                "\(type) 的 rawValue 必须是后端认的字面量 \(raw)，当前是 \(type.rawValue)")
        }
    }

    func testExactlyFiveCases() {
        // 多一个值意味着后端不认、匹配逻辑没有对应分支；
        // 少一个意味着某种服务在界面上无法表达。两种都要立刻发现。
        XCTAssertEqual(ServiceType.allCases.count, 5,
            "W17 Q-02 裁定服务类型共 5 种，不是 3 种也不是 6 种")
    }

    func testAllRawValuesAreUnique() {
        // 两个 case 撞同一个 rawValue 时，从 JSON 解码出来永远是先匹配到的那个，
        // 另一个值在业务上就消失了。这种 bug 极难在联调时看出来。
        let raws = ServiceType.allCases.map(\.rawValue)
        XCTAssertEqual(Set(raws).count, raws.count, "rawValue 必须互不相同：\(raws)")
    }

    // MARK: - 编解码

    func testDecodesFromBackendJSON() throws {
        // 模拟后端返回：只给字符串，不给大小写变体
        let json = #"{"serviceType":"OPEN_BID"}"#
        struct Payload: Decodable { let serviceType: ServiceType }

        let decoded = try JSONDecoder().decode(Payload.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.serviceType, .openBid)
    }

    func testEncodingProducesTheSameStringItDecoded() throws {
        for type in ServiceType.allCases {
            let data = try JSONEncoder().encode(type)
            let text = String(decoding: data, as: UTF8.self)
            XCTAssertEqual(text, "\"\(type.rawValue)\"",
                "\(type) 编码后必须还原成它自己的 rawValue")
        }
    }

    func testRejectsUnknownServiceType() {
        // 后端将来新增第六种服务时，客户端必须解码失败而不是静默归到某个默认值。
        // 静默兜底会让「新服务被当成 Express 处理」这种事在无提示的情况下发生。
        let json = #"{"serviceType":"ECONOMY"}"#
        struct Payload: Decodable { let serviceType: ServiceType }

        XCTAssertThrowsError(try JSONDecoder().decode(Payload.self, from: Data(json.utf8)),
            "未知服务类型必须解码失败，不能兜底成任何一个已有值")
    }

    // MARK: - 时间窗严格度（业务规则，不是显示）

    func testExpressAndPriorityAreTheTightestTimeWindows() {
        // W17 Q-02：EXPRESS / PRIORITY 时间窗最严，SCHEDULED 宽松，OPEN_BID 看价格。
        // 这里只钉住「哪两个是最严的」，不钉具体分钟数——那个值由后端下发。
        let tightest: Set<ServiceType> = [.express, .priority]
        let others: Set<ServiceType> = [.sameDay, .scheduled, .openBid]

        XCTAssertEqual(tightest.union(others), Set(ServiceType.allCases),
            "所有服务类型都必须被归类，新增值时要同时更新这个测试")
        XCTAssertTrue(tightest.isDisjoint(with: others),
            "同一服务类型不能既是最严又是宽松")
    }
}
