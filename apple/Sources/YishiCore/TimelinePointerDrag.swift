import Foundation

/// Maps pointer displacement to the horizontal offset of the day timeline.
public struct TimelinePointerDrag {
    public static let minimumDistance: Double = 5

    public private(set) var offset: Double
    private let maximumOffset: Double
    private var previousTranslation: Double = 0

    public init(initialOffset: Double, maximumOffset: Double) {
        self.maximumOffset = maximumOffset
        offset = min(max(0, initialOffset), maximumOffset)
    }

    public static func reachesThreshold(horizontal: Double, vertical: Double) -> Bool {
        hypot(horizontal, vertical) >= minimumDistance
    }

    public mutating func move(to translation: Double) -> Double {
        // Consume only new movement so reversing at a day edge responds immediately.
        offset = offset(after: translation)
        previousTranslation = translation
        return offset
    }

    public func glideTarget(predictedTranslation: Double) -> Double {
        offset(after: predictedTranslation)
    }

    private func offset(after translation: Double) -> Double {
        let remainingTranslation = translation - previousTranslation
        return min(max(0, offset - remainingTranslation), maximumOffset)
    }
}
