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
