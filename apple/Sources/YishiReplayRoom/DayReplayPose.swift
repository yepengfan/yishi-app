import simd

/// Joint positions of the person in room space, in meters.
struct DayReplayPose {
    var hip, chest, head, shoulderL, shoulderR, elbowL, elbowR, handL, handR, kneeL, kneeR, footL, footR, look: Vec3

    static let deskZ: Float = -0.42
    static let deskTop: Float = 0.74
    private static let chairX: Float = -1.45
    private static let bedX: Float = 1.02
    private static let bedZ: Float = -1.16

    private static func blend(_ from: DayReplayPose, _ to: DayReplayPose, _ part: Float) -> DayReplayPose {
        func mix(_ path: KeyPath<DayReplayPose, Vec3>) -> Vec3 {
            from[keyPath: path] + (to[keyPath: path] - from[keyPath: path]) * part
        }
        return DayReplayPose(
            hip: mix(\.hip), chest: mix(\.chest), head: mix(\.head), shoulderL: mix(\.shoulderL), shoulderR: mix(\.shoulderR),
            elbowL: mix(\.elbowL), elbowR: mix(\.elbowR), handL: mix(\.handL), handR: mix(\.handR), kneeL: mix(\.kneeL),
            kneeR: mix(\.kneeR), footL: mix(\.footL), footR: mix(\.footR), look: simd_normalize(mix(\.look))
        )
    }

    /// Pose at a journey station. `meeting` turns writing into talking at the desk.
    static func at(station: Float, facing: Float, meeting: Float) -> DayReplayPose {
        let nearDesk = SIMD2<Float>(-1.42, 0.34), nearBed = SIMD2<Float>(bedX - 0.05, -0.3)
        if station <= 1 { return blend(sleeping, sitting, station) }
        if station < 2 { return blend(sitting, standing(at: nearBed, facing: facing), station - 1) }
        if station <= 3 {
            let part = station - 2
            let bend = SIMD2<Float>(0, 0.42 * sin(part * .pi))
            return standing(
                at: simd_mix(nearBed, nearDesk, SIMD2(repeating: part)) + bend, facing: facing, phase: part * .pi * 5,
                stride: smooth(0, 0.12, part) * (1 - smooth(0.88, 1, part))
            )
        }
        return blend(standing(at: nearDesk, facing: facing), blend(writing, talking, meeting), station - 3)
    }

    private static let writing: DayReplayPose = {
        let (x, z, top) = (chairX, deskZ, deskTop)
        return DayReplayPose(
            hip: [x + 0.02, 0.6, z], chest: [x + 0.14, 0.98, z], head: [x + 0.27, 1.24, z],
            shoulderL: [x + 0.15, 1.0, z - 0.15], shoulderR: [x + 0.15, 1.0, z + 0.15],
            elbowL: [x + 0.36, 0.81, z - 0.27], elbowR: [x + 0.36, 0.81, z + 0.27],
            handL: [-0.93, top + 0.05, z - 0.17], handR: [-0.9, top + 0.06, z + 0.13],
            kneeL: [x + 0.4, 0.57, z - 0.11], kneeR: [x + 0.4, 0.57, z + 0.11],
            footL: [x + 0.38, 0.06, z - 0.12], footR: [x + 0.44, 0.06, z + 0.11], look: [0.82, -0.55, 0.1]
        )
    }()

    private static let talking: DayReplayPose = {
        let (x, z, top) = (chairX, deskZ, deskTop)
        return DayReplayPose(
            hip: [x + 0.02, 0.6, z], chest: [x + 0.06, 1.01, z], head: [x + 0.12, 1.31, z],
            shoulderL: [x + 0.06, 1.03, z - 0.15], shoulderR: [x + 0.06, 1.03, z + 0.15],
            elbowL: [x + 0.27, 0.81, z - 0.27], elbowR: [x + 0.26, 0.82, z + 0.28],
            handL: [-0.99, top + 0.05, z - 0.12], handR: [-1.0, top + 0.13, z + 0.2],
            kneeL: [x + 0.4, 0.57, z - 0.11], kneeR: [x + 0.4, 0.57, z + 0.11],
            footL: [x + 0.38, 0.06, z - 0.12], footR: [x + 0.44, 0.06, z + 0.11], look: [1, -0.12, 0.12]
        )
    }()

    private static let sitting: DayReplayPose = {
        let x = bedX
        return DayReplayPose(
            hip: [x, 0.66, -0.78], chest: [x, 1.05, -0.8], head: [x, 1.35, -0.76],
            shoulderL: [x + 0.15, 1.07, -0.8], shoulderR: [x - 0.15, 1.07, -0.8],
            elbowL: [x + 0.24, 0.86, -0.66], elbowR: [x - 0.24, 0.86, -0.66],
            handL: [x + 0.05, 0.95, -0.5], handR: [x - 0.05, 0.95, -0.5],
            kneeL: [x + 0.1, 0.6, -0.4], kneeR: [x - 0.1, 0.6, -0.4],
            footL: [x + 0.1, 0.06, -0.36], footR: [x - 0.11, 0.06, -0.32], look: [-0.12, -0.05, 1]
        )
    }()

    private static let sleeping: DayReplayPose = {
        let z = bedZ
        return DayReplayPose(
            hip: [1.12, 0.54, z], chest: [1.55, 0.55, z], head: [1.9, 0.71, z],
            shoulderL: [1.6, 0.55, z + 0.12], shoulderR: [1.6, 0.55, z - 0.12],
            elbowL: [1.36, 0.53, z + 0.13], elbowR: [1.36, 0.53, z - 0.13],
            handL: [1.22, 0.53, z + 0.1], handR: [1.22, 0.53, z - 0.1],
            kneeL: [0.85, 0.55, z + 0.06], kneeR: [0.85, 0.55, z - 0.06],
            footL: [0.55, 0.54, z + 0.05], footR: [0.55, 0.54, z - 0.05], look: [-0.2, 0.9, 0.55]
        )
    }()

    private static func standing(
        at place: SIMD2<Float>, facing: Float, phase: Float = 0, stride: Float = 0
    ) -> DayReplayPose {
        let (x, z) = (place.x, place.y)
        let swing = sin(phase) * stride, lift = cos(phase) * stride, bob = abs(cos(phase)) * stride * 0.02
        return DayReplayPose(
            hip: [x, 0.7 + bob, z], chest: [x + facing * 0.02, 1.1 + bob, z], head: [x + facing * 0.04, 1.4 + bob, z],
            shoulderL: [x, 1.12 + bob, z - 0.15], shoulderR: [x, 1.12 + bob, z + 0.15],
            elbowL: [x - swing * 0.12, 0.9, z - 0.21], elbowR: [x + swing * 0.12, 0.9, z + 0.21],
            handL: [x - swing * 0.24 + facing * 0.05, 0.7, z - 0.2], handR: [x + swing * 0.24 + facing * 0.05, 0.7, z + 0.2],
            kneeL: [x + swing * 0.17 + facing * 0.03, 0.38, z - 0.08], kneeR: [x - swing * 0.17 + facing * 0.03, 0.38, z + 0.08],
            footL: [x + swing * 0.27, 0.06 + max(0, lift) * 0.08, z - 0.08],
            footR: [x - swing * 0.27, 0.06 + max(0, -lift) * 0.08, z + 0.08], look: [facing, -0.05, 0.25]
        )
    }
}
