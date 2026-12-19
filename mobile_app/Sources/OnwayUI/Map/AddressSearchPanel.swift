//
//  AddressSearchPanel.swift
//  OnwayUI
//
//  T802（原生化重塑 ③）：地址搜索面板已**下沉到 OnwayUIKit**，实现见
//  `Sources/OnwayUIKit/Primitives/AppSearchPanel.swift`（`AppSearchPanel` /
//  `AppSearchModel` / `AppSearchResult` / `AppSearchPanelCopy`）。
//
//  ## 为什么这里只留别名
//
//  T797 审计 R1 判定：这个面板「跨页复用应下沉」。它是一个**独立的一层**（全屏 sheet），
//  在 `SendPlaceView` / `CarryRouteView` 各用一次 —— 两处复用还放在页面模块里，
//  别的模块想用就够不着。下沉到 OnwayUIKit 后：
//    · 原语在 `OnwayUIKit`，可被任何模块复用；
//    · 内部**沿用原有原生控件**（`AppTextField.bareInput` = 原生 TextField 基座；
//      关闭钮与建议行本来就是原生 `Button`；`MKLocalSearchCompleter` 仍是系统的）；
//    · 只是把类型从 `OnwayUI/Map/` 挪进 `OnwayUIKit/`，行为零改动。
//
//  本文件保留四个 typealias，让既有调用方（`SendPlaceView` / `CarryRouteView` /
//  `MapPickerView`）**一行不改**继续编译；新代码请直接用 `AppSearchPanel` 等新名。
//  待调用方逐步改名后，本文件可整份删除。

import OnwayUIKit

/// 兼容别名 —— 新代码请用 `AppSearchPanel`。
typealias AddressSearchPanel = AppSearchPanel

/// 兼容别名 —— 新代码请用 `AppSearchPanelCopy`。
typealias AddressSearchPanelCopy = AppSearchPanelCopy

/// 兼容别名 —— 新代码请用 `AppSearchModel`。
typealias AddressSearchModel = AppSearchModel

/// 兼容别名 —— 新代码请用 `AppSearchResult`。
typealias AddressSearchResult = AppSearchResult
