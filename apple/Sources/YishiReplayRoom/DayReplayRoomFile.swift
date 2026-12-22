import CoreGraphics
import Foundation
import ImageIO
import simd

/// The room's geometry and textures, exported from the approved prototype by `scripts/day-replay/export.mjs`.
///
/// Reading and unpacking happen off the main actor.
struct DayReplayRoomFile: Sendable {
    enum Failure: Error { case missing(String), damaged(String), noGraphics }

    struct Surface: Decodable, Sendable {
        let map: Int
        let bump: Int
        let bumpScale: Float
        let bumpRatio: [Float]
        let double: Bool
        let kind: Int
        let tint: String?
        let shadow: Bool
        let min: [Float]
        let max: [Float]
        let offset: Int
        let vertices: Int
        let indices: Int

        var low: Vec3 { [min[0], min[1], min[2]] }
        var high: Vec3 { [max[0], max[1], max[2]] }
        fileprivate var indexOffset: Int { offset + vertices * DayReplayRoomFile.vertexBytes }
        fileprivate var end: Int { indexOffset + indices * 4 }
    }

    struct Node: Decodable, Sendable {
        let name: String
        let parent: String?
        let position: [Float]
        let rotation: [Float]
        let scale: [Float]
        let surfaces: [Surface]
    }

    private struct Texture: Decodable {
        let file: String
    }

    private struct Manifest: Decodable {
        let nodes: [Node]
        let textures: [Texture]
    }

    /// Position 6, normal 4, uv 4, color 3, surface 2, and one unused byte.
    fileprivate static let vertexBytes = 20

    let nodes: [Node]
    let images: [CGImage]
    private let bytes: Data

    @concurrent
    static func read() async throws -> DayReplayRoomFile {
        func url(_ name: String) throws -> URL {
            guard let url = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Assets") else {
                throw Failure.missing(name)
            }
            return url
        }
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: url("replay-room.json")))
        let packed = try Data(contentsOf: url("replay-room.bin")) as NSData
        let bytes = try packed.decompressed(using: .zlib) as Data
        guard manifest.nodes.allSatisfy({ $0.surfaces.allSatisfy { $0.end <= bytes.count } }) else {
            throw Failure.damaged("replay-room.bin")
        }
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        let images = try manifest.textures.map { texture in
            guard let source = try CGImageSourceCreateWithURL(url(texture.file) as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, options) else { throw Failure.missing(texture.file) }
            return image
        }
        return DayReplayRoomFile(nodes: manifest.nodes, images: images, bytes: bytes)
    }

    @concurrent
    func vertices(of surface: Surface) async -> [DayReplayVertex] {
        let low = surface.low, span = surface.high - surface.low
        return bytes.withUnsafeBytes { raw in
            (0..<surface.vertices).map { index in
                let start = surface.offset + index * Self.vertexBytes
                func word(_ offset: Int) -> UInt16 { raw.loadUnaligned(fromByteOffset: start + offset, as: UInt16.self) }
                func signed(_ offset: Int) -> Float { Float(Int16(bitPattern: word(offset))) / 32_767 }
                var vertex = DayReplayVertex()
                vertex.position = low + span * [Float(word(0)), Float(word(2)), Float(word(4))] / 65_535
                vertex.orient(Self.normal(signed(6), signed(8)))
                vertex.uv = [Float16(bitPattern: word(10)), Float16(bitPattern: word(12))]
                vertex.color = [raw[start + 14], raw[start + 15], raw[start + 16], 255]
                vertex.surface = [raw[start + 17], raw[start + 18]]
                return vertex
            }
        }
    }

    func withIndices(of surface: Surface, _ body: (UnsafeRawBufferPointer) -> Void) {
        bytes.withUnsafeBytes { body(UnsafeRawBufferPointer(rebasing: $0[surface.indexOffset..<surface.end])) }
    }

    /// Unfolds an octahedral normal.
    private static func normal(_ x: Float, _ y: Float) -> Vec3 {
        let depth = 1 - abs(x) - abs(y)
        guard depth < 0 else { return simd_normalize([x, y, depth]) }
        return simd_normalize([(1 - abs(y)) * (x >= 0 ? 1 : -1), (1 - abs(x)) * (y >= 0 ? 1 : -1), depth])
    }
}
