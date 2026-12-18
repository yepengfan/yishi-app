import Foundation
import YishiCore

struct TimerAlertDelivery {
    let identifier: String
    let categoryIdentifier: String
    let deliveredAt: Date
    let fireDate: Date?

    static func changes(
        from delivered: [Self], firedThrough: Date = .distantPast, deliveredThrough: Date = .distantPast, presenting: Self? = nil
    ) -> (remove: [String], shouldPresent: Bool) {
        let timers = delivered.filter { TimerAlertRequest.Kind(rawValue: $0.categoryIdentifier) != nil }
        let candidates = presenting.map { timers + [$0] } ?? timers
        let newest = candidates.filter { candidate in
            candidate.deliveredAt > deliveredThrough && (candidate.fireDate ?? .distantPast) > firedThrough
        }.max { first, second in
            (first.fireDate ?? .distantPast, first.deliveredAt, first.identifier) <
                (second.fireDate ?? .distantPast, second.deliveredAt, second.identifier)
        }
        let shouldPresent = presenting.map { $0.identifier == newest?.identifier } ?? false
        return (timers.map(\.identifier).filter { $0 != newest?.identifier }, shouldPresent)
    }
}
