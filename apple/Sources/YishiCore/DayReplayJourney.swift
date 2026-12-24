import Foundation

/// Where the person is in the room, as a pure function of the minute of the day.
///
/// Stations sit on a line: asleep 0, on the bed's edge 1, walking 2 to 3, at the desk 4. Walking happens
/// only outside desk records: the person leaves after one ends and is back before the next one starts.
public struct DayReplayJourney: Sendable, Equatable {
    public struct Position: Sendable, Equatable {
        public let station: Double
        /// 1 facing the bed, -1 facing the desk.
        public let direction: Double
    }

    private struct Move: Sendable, Equatable {
        let start: Double
        let end: Double
        let from: Double
        let to: Double
    }

    private static let desk = 4.0
    private let replay: DayReplay
    private let moves: [Move]
    private let lastStation: Double

    public init(_ replay: DayReplay) {
        self.replay = replay
        var stays: [(station: Double, range: Range<Double>)] = []
        for scene in replay.scenes {
            let station = Self.station(scene.kind)
            if let last = stays.last, last.station == station {
                stays[stays.count - 1].range = last.range.lowerBound..<scene.range.upperBound
            } else {
                stays.append((station, scene.range))
            }
        }
        moves = zip(stays, stays.dropFirst()).map { previous, next in
            let isFar = previous.station + next.station > 3
            // The walk happens inside whichever stay is not at the desk.
            let leavesDesk = previous.station == Self.desk
            let host = leavesDesk ? next : previous
            let width = min(isFar ? 66 : 44, (host.range.upperBound - host.range.lowerBound) * 0.46)
            let start = leavesDesk ? next.range.lowerBound : next.range.lowerBound - width
            return Move(start: start, end: start + width, from: previous.station, to: next.station)
        }
        lastStation = stays.last?.station ?? 1
    }

    private static func station(_ kind: DayReplay.Kind) -> Double {
        switch kind {
        case .sleep: 0
        case .rest: 1
        case .focus, .overtime, .meeting: desk
        }
    }

    public func position(at minute: Double) -> Position {
        for move in moves {
            if minute < move.start { return Position(station: move.from, direction: 1) }
            if minute < move.end {
                let part = (minute - move.start) / (move.end - move.start)
                return Position(
                    station: move.from + (move.to - move.from) * part * part * (3 - 2 * part),
                    direction: move.from > move.to ? 1 : -1
                )
            }
        }
        return Position(station: lastStation, direction: 1)
    }

    /// Share of the time around `minute` spent in `kinds`, so lights ease without stored state.
    public func amount(of kinds: Set<DayReplay.Kind>, at minute: Double, halfWidth: Double = 9) -> Double {
        let samples = 12
        let hits = (0..<samples).count { index in
            let offset = 2 * halfWidth * (Double(index) + 0.5) / Double(samples) - halfWidth
            return kinds.contains(replay.sceneKind(at: min(max(minute + offset, 0), replay.length)))
        }
        return Double(hits) / Double(samples)
    }
}
