import Foundation
import RealityKit
import simd

/// The person, the cat and the things they use.
extension DayReplayRoom {
    static func sippingHands(_ pose: DayReplayPose, _ state: DayReplayFrameState) -> (left: Vec3, right: Vec3) {
        let raise = state.sip * pow(clamp(sin(state.idle * 1.1)), 3), offset = Vec3(0, raise * 0.17, -raise * 0.1)
        return (pose.handL + offset, pose.handR + offset)
    }

    static func mugPosition(_ hands: (left: Vec3, right: Vec3)) -> Vec3 {
        (hands.left + hands.right) / 2 + Vec3(0, -0.045, -0.015)
    }

    func person(_ state: DayReplayFrameState) {
        let pose = livingPose(state)
        nodes["slip"]?.isEnabled = state.station < 0.93
        body(pose, state)
        legs(pose, state)
        face(pose, state)
        let writing = state.focus * state.atDesk
        nodes["pen"]?.isEnabled = writing > 0.5
        nodes["pen"]?.position = pose.handR + Vec3(0.035, 0.028, 0)
        nodes["pen"]?.orientation = Self.euler(0.3, 0, -0.5 + sin(state.idle * 13) * 0.08)
        nodes["mugH"]?.isEnabled = state.sip > 0.3
        nodes["mugH"]?.position = Self.mugPosition((pose.handL, pose.handR))
        nodes["mugH"]?.scale = Vec3(repeating: smooth(0.3, 0.7, state.sip))
        drapeBlanket(
            cover: 1 - smooth(0.3, 0.7, state.station), breath: sin(state.idle * 1.7),
            fold: smooth(0.02, 0.3, state.station) * (1 - smooth(0.72, 1, state.station))
        )
    }

    /// The station's pose with breathing, writing, talking and sipping on top.
    private func livingPose(_ state: DayReplayFrameState) -> DayReplayPose {
        let time = state.idle, breath = sin(time * 1.7)
        var pose = DayReplayPose.at(station: state.station, facing: state.facing, meeting: state.meeting)
        pose.chest.y += breath * 0.004
        pose.head.y += breath * 0.005
        let writing = state.focus * state.atDesk, talking = state.meeting * state.atDesk
        if writing > 0 {
            let line = (time * 0.35).truncatingRemainder(dividingBy: 1) * 0.07 - 0.035
            pose.handR.x += writing * sin(time * 13) * 0.007
            pose.handR.z += writing * (line + sin(time * 17) * 0.005)
            pose.head.y += writing * sin(time * 0.9) * 0.006
            pose.look.z += writing * sin(time * 0.7) * 0.1
        }
        if talking > 0 {
            pose.handR.y += talking * (0.07 + 0.06 * sin(time * 2.6))
            pose.handR.x += talking * 0.04 * sin(time * 2)
            pose.look.y += talking * 0.07 * sin(time * 3.4)
            pose.look.z += talking * 0.12 * sin(time * 1.1)
        }
        if state.sip > 0 {
            let raise = state.sip * pow(clamp(sin(time * 1.1)), 3) * 0.07
            (pose.handL, pose.handR) = Self.sippingHands(pose, state)
            pose.elbowL.y += raise
            pose.elbowR.y += raise
            pose.look.x += state.sip * sin(time * 0.5) * 0.3
        }
        return pose
    }

    private func body(_ pose: DayReplayPose, _ state: DayReplayFrameState) {
        limb("torso", pose.hip, pose.chest)
        ring("hem", pose.hip, pose.chest, 0.16)
        limb("shl", pose.shoulderL, pose.shoulderR)
        limb("nk", pose.chest, pose.head)
        ring("col", pose.chest, pose.head, 0.38)
        limb("ual", pose.shoulderL, pose.elbowL)
        limb("uar", pose.shoulderR, pose.elbowR)
        let wristL = simd_mix(pose.handL, pose.elbowL, Vec3(repeating: 0.22))
        let wristR = simd_mix(pose.handR, pose.elbowR, Vec3(repeating: 0.22))
        limb("fal", pose.elbowL, wristL)
        limb("far", pose.elbowR, wristR)
        ring("cfl", pose.elbowL, wristL, 1)
        ring("cfr", pose.elbowR, wristR, 1)
        for (name, wrist, elbow) in [("hL", wristL, pose.elbowL), ("hR", wristR, pose.elbowR)] {
            guard let hand = nodes[name] else { continue }
            hand.position = wrist
            var forward = simd_normalize(wrist - elbow), upward: Vec3 = state.station < 0.6 ? [0, 1, 0] : [0, 1, 0.15]
            if state.atDesk > 0.5 { forward.y *= 0.35 }
            if state.sip > 0.5 {
                let mug = (pose.handL + pose.handR) / 2
                forward = Vec3(mug.x, wrist.y + 0.01, mug.z + 0.03) - wrist
                upward = [0, 1, 0]
            }
            hand.orientation = Self.aim(forward, upward: upward)
        }
    }

    private func legs(_ pose: DayReplayPose, _ state: DayReplayFrameState) {
        let hip = simd_normalize(pose.kneeL - pose.kneeR) * 0.072
        limb("tl", pose.hip + hip, pose.kneeL)
        limb("tr", pose.hip - hip, pose.kneeR)
        let toes = simd_normalize(state.station < 0.6 ? [0, 1, 0] : Vec3(pose.look.x, 0, pose.look.z)) * 0.09
        let ankle = Vec3(0, 0.045, 0)
        limb("cl", pose.kneeL, pose.footL + ankle)
        limb("cr", pose.kneeR, pose.footR + ankle)
        ring("pcl", pose.kneeL, pose.footL + ankle, 0.99)
        ring("pcr", pose.kneeR, pose.footR + ankle, 0.99)
        limb("fl", pose.footL, pose.footL + toes)
        limb("fr", pose.footR, pose.footR + toes)
    }

    private func face(_ pose: DayReplayPose, _ state: DayReplayFrameState) {
        let time = state.idle, lying = 1 - smooth(0.1, 0.8, state.station), talking = state.meeting * state.atDesk
        nodes["head"]?.position = pose.head
        nodes["head"]?.orientation = Self.aim(pose.look, upward: simd_normalize(Vec3(lying, 1 - lying, 0)))
        let isShut = lying > 0.5 || time.truncatingRemainder(dividingBy: 3.7) < 0.12
        for side in 0...1 {
            nodes["eyes.\(side)"]?.isEnabled = !isShut
            nodes["lids.\(side)"]?.isEnabled = isShut
            nodes["brows.\(side)"]?.position.y = 0.034 + talking * 0.006 * sin(time * 1.7)
        }
        let voice = talking * clamp(sin(time * 9) * sin(time * 1.3) + 0.1)
        nodes["mouthO"]?.isEnabled = voice > 0.12
        nodes["mouthO"]?.scale.y = 0.4 + voice * 0.8
        nodes["mouth"]?.isEnabled = voice <= 0.12
        nodes["hs"]?.isEnabled = state.meeting > 0.35 && state.atDesk > 0.5
        nodes["hs"]?.scale = Vec3(repeating: smooth(0.3, 0.7, state.meeting) * 0.15 + 0.85)
    }

    // MARK: - Props

    func props(_ state: DayReplayFrameState) {
        let time = state.idle, meeting = state.meeting
        let watching = smooth(1.3, 2, state.station) * (1 - smooth(3, 3.6, state.station))
        let lift = max(watching, pow(clamp(sin(time * 0.23)), 24) * 0.6)
        nodes["cb2"]?.scale = [1, 1 + 0.022 * sin(time * 1.25), 1 + 0.012 * sin(time * 1.25)]
        nodes["ch"]?.position.y = 0.09 + lift * 0.055
        nodes["ch"]?.orientation = Self.euler(0.16 - lift * 0.3, 0.05, 0.14 * (1 - lift))

        // The window sill holds ten tomatoes. A longer day keeps ten there, and the summary has the real count.
        var index = 0
        while let tomato = nodes["tom.\(index)"] {
            let grown = index < state.tomatoAges.count ? clamp(state.tomatoAges[index] / 9) : 0
            tomato.isEnabled = grown > 0
            tomato.scale = Vec3(repeating: max(0.001, 1 + 2.2 * pow(grown - 1, 3) + 1.2 * pow(grown - 1, 2)))
            index += 1
        }

        let desk = DayReplayPose.deskZ, top = DayReplayPose.deskTop + 0.006
        nodes["book"]?.position = [mix(-0.87, -0.62, meeting), top, mix(desk, desk + 0.42, meeting)]
        nodes["book"]?.orientation = simd_quatf(angle: 0.25 * meeting, axis: [0, 1, 0])
        let page = (time * 0.42).truncatingRemainder(dividingBy: 1)
        nodes["flip"]?.isEnabled = state.focus * state.atDesk > 0.6 && page > 0.72
        nodes["flip"]?.orientation = simd_quatf(angle: -smooth(0.72, 0.98, page) * .pi, axis: [1, 0, 0])
        nodes["lap"]?.position = [mix(-0.6, -0.84, meeting), top, mix(desk + 0.5, desk, meeting)]
        nodes["lap"]?.orientation = simd_quatf(angle: mix(0.12, 0, meeting), axis: [0, 1, 0])
        nodes["lid"]?.orientation = simd_quatf(angle: -meeting * 1.9, axis: [0, 0, 1])
        nodes["scr"]?.isEnabled = meeting > 0.03

        func hand(_ name: String, _ turns: Float) {
            nodes[name]?.orientation = simd_quatf(angle: -turns * .pi * 2, axis: [0, 0, 1])
        }
        hand("mh", state.hour.truncatingRemainder(dividingBy: 1))
        hand("hh", state.hour.truncatingRemainder(dividingBy: 12) / 12)
        hand("sh2", time.truncatingRemainder(dividingBy: 60) / 60)
    }

    // MARK: - Joints

    private func limb(_ name: String, _ from: Vec3, _ to: Vec3) {
        let delta = to - from, length = max(simd_length(delta), 0.001)
        nodes["\(name).c"]?.position = (from + to) / 2
        nodes["\(name).c"]?.scale = [1, length, 1]
        nodes["\(name).c"]?.orientation = Self.turn([0, 1, 0], delta / length)
        nodes["\(name).a"]?.position = from
        nodes["\(name).b"]?.position = to
    }

    private func ring(_ name: String, _ from: Vec3, _ to: Vec3, _ part: Float) {
        nodes[name]?.position = from + (to - from) * part
        nodes[name]?.orientation = Self.turn([0, 0, 1], simd_normalize(to - from))
    }

    /// Shortest rotation, defined for opposite vectors the way three.js does it.
    private static func turn(_ from: Vec3, _ to: Vec3) -> simd_quatf {
        let real = simd_dot(from, to) + 1
        if real < 1e-6 {
            let axis: Vec3 = abs(from.x) > abs(from.z) ? [-from.y, from.x, 0] : [0, -from.z, from.y]
            return simd_quatf(angle: .pi, axis: simd_normalize(axis))
        }
        let axis = simd_cross(from, to)
        return simd_normalize(simd_quatf(ix: axis.x, iy: axis.y, iz: axis.z, r: real))
    }

    private static func aim(_ forward: Vec3, upward: Vec3) -> simd_quatf {
        let front = simd_normalize(forward), side = simd_normalize(simd_cross(upward, front))
        return simd_quatf(simd_float3x3(side, simd_cross(front, side), front))
    }

    /// three.js XYZ Euler order.
    private static func euler(_ x: Float, _ y: Float, _ z: Float) -> simd_quatf {
        simd_quatf(angle: x, axis: [1, 0, 0]) * simd_quatf(angle: y, axis: [0, 1, 0]) * simd_quatf(angle: z, axis: [0, 0, 1])
    }
}
