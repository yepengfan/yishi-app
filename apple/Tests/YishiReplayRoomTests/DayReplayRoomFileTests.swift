import Metal
import simd
import Testing
@testable import YishiReplayRoom

@Suite("Day replay room file")
struct DayReplayRoomFileTests {
    @Test func everySurfaceUnpacksInsideItsBounds() async throws {
        let file = try await DayReplayRoomFile.read()
        #expect(file.images.count == 25)
        #expect(file.nodes.filter { $0.name.hasPrefix("tom.") }.count == 10)
        for node in file.nodes {
            for surface in node.surfaces {
                let vertices = await file.vertices(of: surface)
                let low = surface.low - 1e-4, high = surface.high + 1e-4
                #expect(vertices.count == surface.vertices)
                #expect(vertices.allSatisfy { all($0.position .>= low) && all($0.position .<= high) }, "\(node.name)")
                file.withIndices(of: surface) { raw in
                    #expect(raw.count == surface.indices * 4)
                    let last = raw.withMemoryRebound(to: UInt32.self) { $0.max() ?? 0 }
                    #expect(Int(last) < surface.vertices)
                }
            }
        }
    }

    @Test func aVertexTakesFortyBytes() {
        #expect(DayReplayVertex.stride == 40)
    }

    @Test func aVertexKeepsTheLayoutTheShaderReads() {
        #expect(DayReplayVertex.attributes.map(\.offset) == [0, 12, 16, 24, 28, 32, 36])
        #expect(DayReplayVertex.attributes.map(\.format) == [
            .float3, .half2, .short4Normalized, .int1010102Normalized, .int1010102Normalized,
            .uchar4Normalized, .uchar2Normalized,
        ])
        var vertex = DayReplayVertex()
        vertex.position = [1, -2, 0.5]
        vertex.uv = [0x3C00, 0xB800]
        vertex.orient([0, 0, 1])
        vertex.color = [1, 2, 3, 4]
        vertex.surface = [5, 6]
        withUnsafeBytes(of: vertex) { raw in
            #expect(raw.load(fromByteOffset: 0, as: Float.self) == 1)
            #expect(raw.load(fromByteOffset: 4, as: Float.self) == -2)
            #expect(raw.load(fromByteOffset: 8, as: Float.self) == 0.5)
            #expect(raw.load(fromByteOffset: 12, as: SIMD2<UInt16>.self) == [0x3C00, 0xB800])
            #expect(raw.load(fromByteOffset: 16, as: SIMD4<Int16>.self) == [0, 0, 32_767, 0])
            #expect(raw.load(fromByteOffset: 24, as: UInt32.self) == 511 << 10)
            #expect(raw.load(fromByteOffset: 28, as: UInt32.self) == 0x201)
            #expect(raw.load(fromByteOffset: 32, as: SIMD4<UInt8>.self) == [1, 2, 3, 4])
            #expect(raw.load(fromByteOffset: 36, as: SIMD2<UInt8>.self) == [5, 6])
        }
    }

    /// The expected bits come from the exported file.
    @Test func textureCoordinatesKeepTheBitsInTheFile() async throws {
        let file = try await DayReplayRoomFile.read()
        let room = try #require(file.nodes.first { $0.name == "static" }?.surfaces.first)
        let vertices = await file.vertices(of: room)
        #expect(vertices[0].uv == [0x0000, 0x3C00])
        #expect(vertices[1].uv == [0x0000, 0x3BA4])
        #expect(vertices.last?.uv == [0x3BF3, 0x38A0])
        let sleeve = try #require(file.nodes.first { $0.name == "torso.a" }?.surfaces.first)
        #expect(await file.vertices(of: sleeve).last?.uv == [0x46E0, 0x0000])
    }

    @Test func theCompiledShadersHoldEveryFunctionTheRoomAsksFor() throws {
        // GitHub's virtual Macs have a Metal device too. Without one there is nothing to check.
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let library = try device.makeDefaultLibrary(bundle: DayReplayRoom.bundle)
        let names = Set(library.functionNames)
        #expect(names.isSuperset(of: [
            "replaySurface", "replayShadowOnly", "replayDistanceVertex", "replayDistanceFragment", "replayOcclusion",
            "replayOcclusionBlur", "replayScene", "replayDust", "replayBright", "replayBlur", "replayFinish",
        ]))
    }
}
