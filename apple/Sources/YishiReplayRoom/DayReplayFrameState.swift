import simd
import YishiCore

/// Everything the room needs for one instant, as a pure function of the minute and the idle time.
struct DayReplayFrameState {
    let hour: Float
    /// Seconds for breathing, writing and blinking, which go on while playback is paused.
    let idle: Float
    let station: Float
    let facing: Float
    let meeting: Float
    let focus: Float
    let overtime: Float
    /// Minutes since each focus session finished, negative while it is still ahead.
    let tomatoAges: [Float]

    init(minute: Double, idle: Double, replay: DayReplay, journey: DayReplayJourney) {
        let position = journey.position(at: minute)
        hour = Float(replay.hour(at: minute))
        self.idle = Float(idle)
        station = Float(position.station)
        facing = Float(position.direction)
        meeting = Float(journey.amount(of: [.meeting], at: minute))
        focus = Float(journey.amount(of: [.focus, .overtime], at: minute))
        overtime = Float(journey.amount(of: [.overtime], at: minute, halfWidth: 3))
        tomatoAges = replay.finishedFocusTimes.map { Float(minute - $0) }
    }

    /// 1 at night, 0 in daylight.
    var night: Float { max(1 - smooth(5.5, 8, hour), smooth(16.5, 19.5, hour)) }
    var isDay: Bool { hour > 5.9 && hour < 18.6 }
    /// 0 at sunrise and sunset, 1 at the highest sun.
    private var noon: Float { isDay ? sin(dayPart * .pi) : 0 }
    private var dayPart: Float { isDay ? (hour - 5.9) / 12.7 : 0 }
    /// Fades sun and moon through dawn and dusk.
    var sunGate: Float { min(1, abs(hour - 5.9) / 0.5, abs(hour - 18.6) / 0.5) }

    /// Direction towards the sun or moon.
    var sunDirection: Vec3 {
        let azimuth = isDay ? mix(-1.02, 0.95, dayPart) : 0.42
        let elevation = isDay ? 0.2 + 0.56 * noon : 0.72
        return Vec3(sin(azimuth) * cos(elevation), sin(elevation), -cos(azimuth) * cos(elevation))
    }

    var sunBoost: Float { mix(1.4, 0.8, noon) }
    var beamStrength: Float { sunGate * (isDay ? 0.0075 * (1 - 0.45 * noon) : 0.005 * 0.35) }
    var stringLights: Float { smooth(17.6, 18.8, hour) * (1 - smooth(22.6, 23.1, hour)) }

    /// How far the person sits on the bed with a mug.
    var sip: Float { 1 - clamp(abs(station - 1) * 1.6) }
    var atDesk: Float { smooth(3.85, 4, station) }

    /// Camera position and target. Narrow stages follow the person.
    func camera(aspect: Float) -> (position: Vec3, target: Vec3) {
        let isWide = aspect > 1.15
        let distance = isWide ? 14.7 : mix(14.6, 11.4, clamp((aspect - 0.6) / 0.55))
        let person = station < 1 ? mix(0.92, 0.6, station) : mix(0.6, -0.5, smooth(1.2, 3.8, station))
        let x = isWide ? person * 0.12 + 0.02 : person
        let turn = 0.5 + 0.09 * sin((hour - 12) / 24 * .pi * 2)
        return (
            Vec3(x + sin(turn) * distance * 0.86, 0.95 + distance * 0.4, cos(turn) * distance * 0.86),
            Vec3(x, isWide ? 0.8 : 1.24, -0.12)
        )
    }
}
