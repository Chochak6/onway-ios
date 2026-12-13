import XCTest
import SwiftUI
@testable import OnwayUIKit
import OnwaySnapshotSupport

/// AppValueRow（可点值行，T390 新建）的像素基线。
///
/// 为什么单独一张文件而不是塞进 CarryRoute 基线：
/// 门禁 G-16 逐组件要求至少 2 张（默认 + 深色）。本组件是时间行的唯一形态，
/// 已选（格式化时间）与未选（灰字占位）两种态都要看守。
final class AppValueRowTests: XCTestCase {

    private let width: CGFloat = 358

    private func stage<V: View>(_ view: V) -> some View {
        view
            .padding(AppSpacing.pageHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.background)
    }

    @MainActor
    func testAppValueRowDefault() throws {
        try SnapshotHarness.assert(
            stage(
                CardContainer {
                    VStack(spacing: 0) {
                        AppValueRow(
                            icon: AppIcon.Field.clock,
                            label: "Departure",
                            value: "12 Dec 2026, 09:00",
                            placeholder: "Select departure time",
                            onTap: {}
                        )
                        AppFormDivider()
                        AppValueRow(
                            icon: AppIcon.Field.clock,
                            label: "Arrival",
                            value: nil,
                            placeholder: "Select arrival time",
                            onTap: {}
                        )
                    }
                }
            ),
            name: "AppValueRow_default",
            size: CGSize(width: width, height: 180)
        )
    }

    @MainActor
    func testAppValueRowDefaultDark() throws {
        try SnapshotHarness.assert(
            stage(
                CardContainer {
                    VStack(spacing: 0) {
                        AppValueRow(
                            icon: AppIcon.Field.clock,
                            label: "Departure",
                            value: "12 Dec 2026, 09:00",
                            placeholder: "Select departure time",
                            onTap: {}
                        )
                        AppFormDivider()
                        AppValueRow(
                            icon: AppIcon.Field.clock,
                            label: "Arrival",
                            value: nil,
                            placeholder: "Select arrival time",
                            onTap: {}
                        )
                    }
                }
            ),
            name: "AppValueRow_default_dark",
            size: CGSize(width: width, height: 180),
            scheme: .dark
        )
    }
}
