import SwiftUI

public struct AppBackdrop: View {

    private let glass: Bool

    public init(glass: Bool = false) {
        self.glass = glass
    }

    @ViewBuilder
    public var body: some View {
        if glass {
            AppGlassCanvas()
        } else {
            AppColor.canvas
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
    }
}

public extension View {
    func appBackdrop(glass: Bool = false) -> some View {
        background(AppBackdrop(glass: glass))
    }
}
