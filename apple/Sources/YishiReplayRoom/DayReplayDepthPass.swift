import Metal
import RealityKit
import simd
import Synchronization

/// Draws the room's distance from the camera for the light effects.
///
/// RealityKit's `sourceDepthTexture` is empty on the iOS simulator while its image is antialiased. Contact
/// shadows, beams and dust all need depth, so the room draws its own on every platform from RealityKit's buffers.
final class DayReplayDepthPass: @unchecked Sendable {
    /// The buffers of one surface. Cloth moves every frame, so it cycles through copies the GPU may still read.
    @MainActor
    final class Shape {
        fileprivate let indices: any MTLBuffer
        fileprivate let count: Int
        /// Matches the room's own culling: open shapes hide their back faces.
        fileprivate let isDoubleSided: Bool
        private var copies: [any MTLBuffer]
        private var current = 0

        init(mesh: LowLevelMesh, isDoubleSided: Bool, commands: any MTLCommandBuffer) {
            copies = [mesh.read(bufferIndex: 0, using: commands)]
            indices = mesh.readIndices(using: commands)
            count = mesh.indexCapacity
            self.isDoubleSided = isDoubleSided
        }

        fileprivate var latest: any MTLBuffer { copies[current] }

        /// Prepares copies for a surface whose vertices change.
        func makeDynamic(device: any MTLDevice) throws {
            let length = copies[0].length
            copies = (0..<4).compactMap { _ in device.makeBuffer(length: length) }
            guard copies.count == 4 else { throw DayReplayRoomFile.Failure.noGraphics }
        }

        func update(from vertices: UnsafeRawBufferPointer) {
            current = (current + 1) % copies.count
            guard let base = vertices.baseAddress else { return }
            copies[current].contents().copyMemory(from: base, byteCount: min(vertices.count, copies[current].length))
        }
    }

    private struct Draw {
        let vertices: any MTLBuffer
        let indices: any MTLBuffer
        let count: Int
        let world: simd_float4x4
        let isDoubleSided: Bool
    }

    private struct Scene: @unchecked Sendable {
        var draws: [Draw] = []
        var view = matrix_identity_float4x4
    }

    private let scene = Mutex(Scene())
    private let pipeline: any MTLRenderPipelineState
    private let closest: any MTLDepthStencilState
    private var targets: (distance: any MTLTexture, depth: any MTLTexture)?

    init(device: any MTLDevice, library: any MTLLibrary) throws {
        let vertices = MTLVertexDescriptor()
        vertices.attributes[0].format = .float3
        vertices.layouts[0].stride = DayReplayVertex.stride
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexDescriptor = vertices
        descriptor.vertexFunction = library.makeFunction(name: "replayDistanceVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "replayDistanceFragment")
        descriptor.colorAttachments[0].pixelFormat = .r32Float
        descriptor.depthAttachmentPixelFormat = .depth32Float
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        let depth = MTLDepthStencilDescriptor()
        depth.depthCompareFunction = .greater   // reverse Z
        depth.isDepthWriteEnabled = true
        guard let closest = device.makeDepthStencilState(descriptor: depth) else { throw DayReplayRoomFile.Failure.noGraphics }
        self.closest = closest
    }

    /// Records where everything stands for the frame about to render.
    @MainActor
    func show(_ shapes: [(entity: Entity, shape: Shape)], cameraToWorld: simd_float4x4) {
        let draws = shapes.filter(\.entity.isEnabledInHierarchy).map { item in
            Draw(
                vertices: item.shape.latest, indices: item.shape.indices, count: item.shape.count,
                world: item.entity.transformMatrix(relativeTo: nil), isDoubleSided: item.shape.isDoubleSided
            )
        }
        let next = Scene(draws: draws, view: cameraToWorld.inverse)
        scene.withLock { $0 = next }
    }

    /// Called on RealityKit's render thread, one frame at a time.
    func encode(commands: any MTLCommandBuffer, projection: simd_float4x4, width: Int, height: Int) -> (any MTLTexture)? {
        if targets?.distance.width != width || targets?.distance.height != height {
            targets = Self.makeTargets(device: commands.device, width: width, height: height)
        }
        guard let targets else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = targets.distance
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 1_000, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = targets.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 0
        pass.depthAttachment.storeAction = .dontCare
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        let scene = scene.withLock { $0 }
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(closest)
        encoder.setFrontFacing(.counterClockwise)
        for draw in scene.draws {
            var matrix = projection * scene.view * draw.world
            encoder.setCullMode(draw.isDoubleSided ? .none : .back)
            encoder.setVertexBuffer(draw.vertices, offset: 0, index: 0)
            encoder.setVertexBytes(&matrix, length: MemoryLayout<simd_float4x4>.stride, index: 1)
            encoder.drawIndexedPrimitives(
                type: .triangle, indexCount: draw.count, indexType: .uint32, indexBuffer: draw.indices, indexBufferOffset: 0
            )
        }
        encoder.endEncoding()
        return targets.distance
    }

    private static func makeTargets(
        device: any MTLDevice, width: Int, height: Int
    ) -> (distance: any MTLTexture, depth: any MTLTexture)? {
        func make(_ format: MTLPixelFormat, _ usage: MTLTextureUsage, _ storage: MTLStorageMode) -> (any MTLTexture)? {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: format, width: width, height: height, mipmapped: false
            )
            descriptor.usage = usage
            descriptor.storageMode = storage
            return device.makeTexture(descriptor: descriptor)
        }
        #if targetEnvironment(simulator)
        let transient = MTLStorageMode.private
        #else
        // Depth is only needed inside the pass, so Apple GPUs keep it in tile memory.
        let transient: MTLStorageMode = device.supportsFamily(.apple1) ? .memoryless : .private
        #endif
        guard let distance = make(.r32Float, [.renderTarget, .shaderRead], .private),
              let depth = make(.depth32Float, .renderTarget, transient) else { return nil }
        return (distance, depth)
    }
}
