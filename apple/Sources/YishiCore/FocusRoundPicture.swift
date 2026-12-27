/// The proportions of one focus round, as Settings draws it.
public struct FocusRoundPicture: Equatable, Sendable {
    /// Focus as a share of the whole picture. The rest is the break or the overtime.
    public let focusShare: Double
    /// Overtime has no planned end, so its part fades out.
    public let isOpenEnded: Bool

    public init(settings: FocusSettings) {
        let focus = Double(settings.focusMinutes)
        isOpenEnded = settings.endBehavior == .keepCounting
        // Overtime has no length to draw. A steady share of the focus reads as "and on", with a floor for short blocks.
        let rest = isOpenEnded ? max(8, focus * 0.45) : Double(settings.breakMinutes)
        focusShare = focus / (focus + rest)
    }
}
