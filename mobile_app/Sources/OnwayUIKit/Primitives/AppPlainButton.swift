import SwiftUI

/// 通用内容按钮：原生 `Button` + `.buttonStyle(.plain)`，外观由 `label` 决定。
public struct AppPlainButton<Label: View>: View {
    private let action: () -> Void
    private let glassLevel: AppGlassLevel?
    private let glassRadius: CGFloat
    private let label: Label

    public init(
        action: @escaping () -> Void,
        glassLevel: AppGlassLevel? = nil,
        glassRadius: CGFloat = AppGlassRadius.card,
        @ViewBuilder label: () -> Label
    ) {
        self.action = action
        self.glassLevel = glassLevel
        self.glassRadius = glassRadius
        self.label = label()
    }

    public var body: some View {
        Button(action: action) {
            if let glassLevel {
                label
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassSurface(glassLevel, radius: glassRadius)
            } else {
                label
            }
        }
        .buttonStyle(.plain)
    }
}
