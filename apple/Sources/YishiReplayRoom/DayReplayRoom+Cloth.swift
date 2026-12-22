import Foundation
import Metal
import RealityKit
import simd

/// Curtains and blanket, draped by a formula instead of a simulation so any minute can be shown directly.
extension DayReplayRoom {
    /// A grid mesh whose vertices are rewritten in place.
    @MainActor
    struct Cloth {
        let mesh: LowLevelMesh
        let shape: DayReplayDepthPass.Shape
        let columns: Int
        let rows: Int

        init(
            mesh: LowLevelMesh, shape: DayReplayDepthPass.Shape, columns: Int, rows: Int, device: any MTLDevice
        ) throws {
            guard mesh.vertexCapacity == columns * rows else { throw DayReplayRoomFile.Failure.damaged("cloth") }
            try shape.makeDynamic(device: device)
            (self.mesh, self.shape, self.columns, self.rows) = (mesh, shape, columns, rows)
        }

        func drape(_ point: (Float, Float) -> Vec3) {
            let points = (0..<rows * columns).map { index in
                point(Float(index % columns) / Float(columns - 1), Float(index / columns) / Float(rows - 1))
            }
            mesh.withUnsafeMutableBytes(bufferIndex: 0) { raw in
                let vertices = raw.bindMemory(to: DayReplayVertex.self)
                for index in points.indices {
                    let (row, column) = (index / columns, index % columns)
                    let left = points[row * columns + max(column - 1, 0)]
                    let right = points[row * columns + min(column + 1, columns - 1)]
                    let above = points[max(row - 1, 0) * columns + column]
                    let below = points[min(row + 1, rows - 1) * columns + column]
                    let normal = simd_cross(below - above, right - left)
                    vertices[index].position = points[index]
                    vertices[index].orient(
                        simd_length(normal) > 1e-12 ? simd_normalize(normal) : [0, 1, 0], along: simd_normalize(right - left)
                    )
                }
                shape.update(from: UnsafeRawBufferPointer(raw))
            }
        }
    }

    func drapeCurtains(idle time: Float) {
        for (index, curtain) in curtains.enumerated() {
            let side: Float = index == 0 ? -1 : 1
            curtain.drape { across, down in
                let y = 0.86 - 1.72 * down, drop = 0.86 - y, tie = exp(-pow((y + 0.3) / 0.24, 2))
                let x = (across - 0.5) * mix(0.42, 0.17, tie) + side * tie * 0.045
                let folds = sin(across * .pi * 13) * mix(0.032, 0.02, tie)
                return Vec3(
                    x + sin(time * 0.7 + drop * 2) * 0.006 * drop, y,
                    folds + sin(time * 0.8 + across * 3 + side) * 0.008 * drop
                )
            }
        }
    }

    func drapeBlanket(cover: Float, breath: Float, fold: Float) {
        let shape = Vec3(cover, cover > 0 ? breath : 0, fold)
        guard let blanket, simd_distance(shape, blanketShape) > 1e-4 else { return }
        blanketShape = shape
        blanket.drape { across, down in
            let x = 0.37 + across * (1.28 - 0.7 * fold), flat = (down - 0.5) * 1.34
            var z = -1.14 + clamp(flat, -0.515, 0.515), y: Float = flat < -0.5 ? 0.5 : 0.543
            let over = max(0, flat - 0.485)
            if over > 0 {
                y -= over * 1.55
                z += 0.034 + 0.012 * sin(x * 24) * min(1, over * 9)
            }
            let body = 1 / (1 + pow(abs(flat + 0.02) / 0.3, 5)) * smooth(0, 0.16, across)
            y += cover * body * (0.15 + 0.055 * smooth(0.3, 0.75, across) * (1 + 0.1 * breath))
            y += 0.006 * sin(x * 15 + z * 8) * cos(z * 13) + 0.004 * sin(x * 31 - z * 22)
            let hem = smooth(0.9 - 0.2 * fold, 0.97 - 0.1 * fold, across) * (1 - smooth(0.975, 1, across))
            return Vec3(x, y + (0.026 + 0.06 * fold) * hem, z)
        }
    }
}
