/// Colors of the clock over the replay room.
///
/// The digits cross the wall, the curtains and the backdrop, which together span more brightness than any single
/// ink can clear. A soft veil behind the digits closes the gap. `DayReplayClockTests` checks every minute.
struct DayReplayClockStyle {
    /// sRGB components.
    let ink: [Double]
    let veil: [Double]
    let veilOpacity: Double

    init(hour: Double) {
        if (6.8..<17.8).contains(hour) {
            ink = [40.0 / 255, 27.0 / 255, 20.0 / 255]
            veil = [255.0 / 255, 248.0 / 255, 238.0 / 255]
            veilOpacity = 0.25
        } else {
            ink = [1, 1, 1]
            veil = [20.0 / 255, 16.0 / 255, 30.0 / 255]
            // The dark veil comes with the dawn light and leaves when the lamps go out. The night needs none.
            let dawn = (hour - 5.3) / 1, lampsOut = (23.2 - hour) / 0.5
            veilOpacity = 0.35 * min(max(hour < 12 ? dawn : lampsOut, 0), 1)
        }
    }
}
