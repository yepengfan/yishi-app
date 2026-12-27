#if DEBUG
import SwiftUI

extension EnvironmentValues {
    /// UI tests read every offset the timeline shows, because XCTest only sees it at rest.
    @Entry public var recordsScheduleOffsets = false
}

struct ScheduleOffsetRecorder: ViewModifier {
    @Environment(\.recordsScheduleOffsets) private var isEnabled

    func body(content: Content) -> some View {
        if isEnabled {
            content.modifier(Recording())
        } else {
            content
        }
    }

    private struct Recording: ViewModifier {
        @State private var offsets: [Int] = []

        func body(content: Content) -> some View {
            content
                .onScrollGeometryChange(for: Int.self) { geometry in
                    // Tenths of a point.
                    Int(((geometry.contentOffset.y + geometry.contentInsets.top) * 10).rounded())
                } action: { _, offset in
                    offsets.append(offset)
                }
                .overlay(alignment: .topLeading) {
                    Text(verbatim: offsets.map(String.init).joined(separator: " "))
                        .foregroundStyle(.clear)
                        .frame(width: 1, height: 1)
                        .accessibilityIdentifier("schedule-offsets")
                        .allowsHitTesting(false)
                }
        }
    }
}
#endif
