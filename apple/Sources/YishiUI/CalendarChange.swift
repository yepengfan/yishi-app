import Combine
import Foundation

@MainActor
enum CalendarChange {
    /// Sends on the main thread when the day or the time zone changes. The system posts the day change on a background
    /// thread, and SwiftUI accepts published values only on the main thread. Views share this one instance, so an update
    /// between the post and its delivery keeps their subscription.
    static let publisher = NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
        .merge(with: NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange))
        .receive(on: DispatchQueue.main)
        .eraseToAnyPublisher()
}
