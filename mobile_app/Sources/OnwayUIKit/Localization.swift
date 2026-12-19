import Foundation

/// 本地化查表：key → 当前语言文案。
public enum L10n {

    /// 本模块的资源包。catalog 打包在这里。
    public static var bundle: Bundle { .module }

    /// 取一条文案。
    public static func text(_ key: String) -> String {
        NSLocalizedString(key, bundle: bundle, comment: "")
    }

    /// 取一条带参数的文案（如「最多 %@ 个字符」）。
    public static func text(_ key: String, _ arguments: [CVarArg]) -> String {
        guard !arguments.isEmpty else { return text(key) }
        return String(format: text(key), arguments: arguments)
    }
}
