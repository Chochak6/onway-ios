// OnwayData —— 把契约的 fieldErrors 翻成客户端的 FieldError
//
// ═══════════════════════════════════════════════════════════════════════════
// 为什么需要「反推」
// ═══════════════════════════════════════════════════════════════════════════
//
// 权威契约（`docs/api/BACKEND-SPEC.md` §5.7）的 `fieldErrors` 元素长这样：
//
//     { "field": "expectedPickupWindow.start",
//       "message": "Pickup window cannot start in the past." }
//
// **只有 `field` 和 `message`，没有 `code`。**
//
// 而客户端的 `FieldError` 是按 `FieldErrorCode` 枚举渲染本地化文案的 ——
// 那是设计要求：英文原句不能直接显示给中文用户，文案归本地化层管。
//
// 所以这里必须从 `message` 反推枚举。
//
// ─────────────────────────────────────────────────────────────────
// 这是已知的信息损失点，不是完美映射
// ─────────────────────────────────────────────────────────────────
//
//   契约没给 code，反推就只能是启发式的。现行契约下它准确，因为
//   后端文案是固定的；一旦后端改了文案，反推会落到 `.invalidFormat` 兜底。
//
//   兜底是**可接受**的：位置（`field`）永远是对的，只是文案变成
//   「输入无效」而具体不到「哪里错」。比起把英文原句甩给用户，
//   这个退化更安全。
//
//   这条约束已经写进 `docs/backend/09-errors.md`：
//   **后端改 message 会让反推失效，文案要稳定。**
//
// ─────────────────────────────────────────────────────────────────
// 为什么单独一个文件，而不是各仓储自己写一份
// ─────────────────────────────────────────────────────────────────
//
//   这份逻辑原来只在 `AuthRepositoryLive` 里（私有 static）。
//   后来 `HTTPClient` 也需要给 `HTTPErrorMapper` 提供 fieldErrors，
//   如果各写一份，两处的关键词表一定会漂移 —— 表现是「登录时能认出
//   'too long'，下单时认不出」，而没人会想到是两处词表不同。
//
//   所以抽到这里，一处定义。

import Foundation
import OnwayDomain

/// 契约的 `fieldErrors` 元素。
public struct WireFieldError: Decodable, Sendable {
    public let field: String
    public let message: String

    public init(field: String, message: String) {
        self.field = field
        self.message = message
    }
}

/// 把线上错误翻译成本地模型。
public enum WireErrorTranslator {

    /// 单条字段错误。
    public static func fieldError(from wire: WireFieldError) -> FieldError {
        let (code, arguments) = inferCode(from: wire.message)
        return FieldError(field: wire.field, code: code, arguments: arguments)
    }

    /// 一批字段错误。
    public static func fieldErrors(from wires: [WireFieldError]) -> [FieldError] {
        wires.map(fieldError(from:))
    }

    /// 从文案反推错误码。
    ///
    /// 判定顺序有意从「越具体」到「越笼统」：
    /// `already`（唯一性）→ `byte`（字节上限）→ 长度 → 匹配 → 必填 → 兜底。
    ///
    /// 顺序不能随便调：`"Use at least 8 characters"` 同时含 `at least`，
    /// 若把必填判定提到前面，它会被误判成 `required`。
    public static func inferCode(from message: String) -> (FieldErrorCode, [String]) {
        let text = message.lowercased()

        if text.contains("already") {
            return (.alreadyRegistered, [])
        }
        if text.contains("byte") {
            return argumentBearing(.tooLongBytes, in: text)
        }
        if text.contains("at least") || text.contains("too short") || text.contains("minimum") {
            return argumentBearing(.tooShort, in: text)
        }
        if text.contains("at most") || text.contains("too long")
            || text.contains("exceed") || text.contains("maximum") {
            return argumentBearing(.tooLong, in: text)
        }
        if text.contains("do not match") || text.contains("does not match")
            || text.contains("must match") {
            return (.mismatch, [])
        }
        if text.contains("empty") || text.contains("required")
            || text.contains("must not be blank") {
            return (.required, [])
        }
        // 兜底：位置仍然落在正确的字段上，只是文案具体不到「哪里错」。
        return (.invalidFormat, [])
    }

    /// 需要数字参数的错误码。
    ///
    /// ⚠️ **取不到数字时退回 `.invalidFormat`，不能返回空参数。**
    ///
    /// 这几条文案的模板里带 `%@` 占位符（「Must be at least %@ characters.」）。
    /// 如果给了 `.tooShort` 但参数是空的，界面会原样显示 `%@` —— 用户看到
    /// 「Must be at least %@ characters.」，比「输入无效」糟得多。
    ///
    /// 服务端文案不一定带数字（「Password is too short.」就没有）。
    /// 那种情况下我们只知道「太短了」，不知道具体下限，所以退回不需要参数的
    /// `.invalidFormat`：位置仍然对，文案说「输入无效」，不显示占位符。
    ///
    /// 这条是被测试钉住的：
    /// `testNoServerMessageEverRendersAPlaceholder`
    /// `testTooLongBytesWithoutNumberNeverRendersPlaceholder`
    private static func argumentBearing(
        _ code: FieldErrorCode,
        in text: String
    ) -> (FieldErrorCode, [String]) {
        guard let number = firstNumber(in: text) else {
            return (.invalidFormat, [])
        }
        return (code, [number])
    }

    /// 取文案里第一段连续数字。
    ///
    /// 不能用 `split(whereSeparator: { !$0.isNumber }).first` ——
    /// 那个在「Value is below the minimum.」上会返回 `"V"` 之类的字母段。
    /// 这里逐字符扫，只在遇到数字时累积、遇到非数字且已累积时收尾。
    private static func firstNumber(in text: String) -> String? {
        var current = ""
        for character in text {
            if character.isNumber {
                current.append(character)
            } else if !current.isEmpty {
                return current
            }
        }
        return current.isEmpty ? nil : current
    }
}
