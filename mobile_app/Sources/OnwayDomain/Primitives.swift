import Foundation

// MARK: - 基础包装类型
//
// 来源：.team/wiki/domain-skeleton.md W6
// 作用：凡是构造时可能非法的值，都用包装类型在构造处拦住。
// 铁律：这些类型之外，不接受裸 Double / String 参与业务判断。

// MARK: - 正整数

public struct PositiveInt: Equatable, Comparable, Sendable, Codable {
    public let value: Int

    public init?(_ value: Int) {
        guard value > 0 else { return nil }
        self.value = value
    }

    /// 测试与 mock 内部用途；业务代码不得使用。
    fileprivate init(unchecked value: Int) { self.value = value }

    public static func < (lhs: PositiveInt, rhs: PositiveInt) -> Bool {
        lhs.value < rhs.value
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(Int.self)
        guard let wrapped = PositiveInt(raw) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath,
                      debugDescription: "expected positive integer, got \(raw)")
            )
        }
        self = wrapped
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(value)
    }
}

// MARK: - 地理坐标

public struct GeoPoint: Equatable, Sendable, Codable {
    public let latitude: Double
    public let longitude: Double

    public init?(latitude: Double, longitude: Double) {
        guard latitude >= -90, latitude <= 90 else { return nil }
        guard longitude >= -180, longitude <= 180 else { return nil }
        guard latitude.isFinite, longitude.isFinite else { return nil }
        self.latitude = latitude
        self.longitude = longitude
    }
}

// MARK: - 距离（不允许 0 或负，杜绝「用 0 代表失败」）

public struct Distance: Equatable, Sendable, Codable {
    public let meters: PositiveInt

    public init?(meters: Int) {
        guard let m = PositiveInt(meters) else { return nil }
        self.meters = m
    }

    /// 只用 Mock 数据构造。生产代码必须经真实路线服务。
    public static func mockMeters(_ m: Int) -> Distance {
        Distance(meters: m)!
    }
}

// MARK: - 时长

public struct Duration_: Equatable, Sendable, Codable {
    public let seconds: PositiveInt

    public init?(seconds: Int) {
        guard let s = PositiveInt(seconds) else { return nil }
        self.seconds = s
    }
}

// MARK: - 归一化分数（0.0 ~ 1.0，越界即失败）

public struct Score: Equatable, Comparable, Sendable, Codable {
    public let value: Double

    public init?(_ value: Double) {
        guard value.isFinite else { return nil }
        guard value >= 0.0, value <= 1.0 else { return nil }
        self.value = value
    }

    public static func < (lhs: Score, rhs: Score) -> Bool {
        lhs.value < rhs.value
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(Double.self)
        guard let wrapped = Score(raw) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath,
                      debugDescription: "score must be within [0,1], got \(raw)")
            )
        }
        self = wrapped
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(value)
    }
}

// MARK: - 打分权重
//
// 服务端下发，客户端不得硬编码（PRD AC-NFR-08-1）。
// 报告定义的默认值 0.40/0.30/0.30 仅作说明，不写进代码。

public struct MatchWeights: Equatable, Sendable, Codable {
    public let routeSimilarity: Score
    public let capacityMatch: Score
    public let timeCompatibility: Score

    public init(routeSimilarity: Score, capacityMatch: Score, timeCompatibility: Score) {
        self.routeSimilarity = routeSimilarity
        self.capacityMatch = capacityMatch
        self.timeCompatibility = timeCompatibility
    }
}
