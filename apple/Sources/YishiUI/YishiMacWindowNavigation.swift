#if os(macOS)
import Observation

@MainActor
@Observable
public final class YishiMacWindowNavigation {
    public static let windowID = "next-main"

    var requestedTasks = false

    public init() {}
}
#endif
