// OnwayLocalization —— 全项目唯一的本地化入口
//
// 为什么单独一层，而不是把 catalog 塞进某个 UI 模块：
// 依赖方向要求 `OnwayUIKit`（组件库）与 `OnwayUI`（页面）**都能**取文案，
// 但 `OnwayUIKit` 不能依赖 `OnwayUI`——那会让组件库反向依赖页面层。
// 所以需要一个两者都能依赖、且谁都不依赖的中立层。本模块就是它：
//
//     OnwayLocalization  (无依赖，持有 catalog)
//        ↑          ↑
//     OnwayUIKit  OnwayUI
//
// 铁律：**全项目只允许一份 Localizable.xcstrings**，就在本模块的 Resources/ 下。
// 两份 catalog 一定会漂——改了一处忘了另一处，症状是某些页面说英文、某些说中文，
// 而且编译器完全不管。

import Foundation

/// 本地化查表：key → 当前语言文案。
///
/// key 是 catalog 的索引，不是用户可见文案，所以允许以字符串形式出现在代码里。
public enum L10n {

    /// 本模块的资源包。catalog 打包在这里。
    public static var bundle: Bundle { .module }

    /// 取一条文案。
    ///
    /// 取不到时返回 key 本身 —— 那正是门禁 G-25 要拦的状态（界面显示 key 原文）。
    /// 所以新增 key 必须同时进 catalog，不能只写代码。
    public static func text(_ key: String) -> String {
        NSLocalizedString(key, bundle: bundle, comment: "")
    }

    /// 取一条带参数的文案（如「最多 %@ 个字符」）。
    ///
    /// 参数顺序必须与 catalog 里的格式串一致。多参数文案请用 `%1$@` 这类
    /// 位置参数，避免不同语言的语序差异导致串位。
    public static func text(_ key: String, _ arguments: [CVarArg]) -> String {
        guard !arguments.isEmpty else { return text(key) }
        return String(format: text(key), arguments: arguments)
    }
}
