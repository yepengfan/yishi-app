#if os(macOS) && DEBUG
import SwiftUI

struct PlanningColumnBounds: PreferenceKey {
    enum Column {
        case radar
        case list
    }

    static var defaultValue: [Column: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [Column: Anchor<CGRect>], nextValue: () -> [Column: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, current in current })
    }
}
#endif
