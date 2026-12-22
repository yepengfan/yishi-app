import Metal
import QuartzCore
import RealityKit
import simd
import Synchronization

/// Must match `Frame` in DayReplay.metal.
struct DayReplayPostFrame: Sendable {
    var cameraToWorld = matrix_identity_float4x4
    /// Horizontal scale, vertical scale, unused, unused.
    var projection = SIMD4<Float>(1, 1, 0, 0)
    var size = SIMD4<Float>.zero
    var background = SIMD4<Float>.zero
    var beamDirection = SIMD4<Float>(0, -1, 0, 0)
    var beamColor = SIMD4<Float>.zero
    var steam = SIMD4<Float>.zero
    /// Idle seconds, unused, unused, unused.
    var clock = SIMD4<Float>.zero
}

/// Contact shadows, light beams, bloom and the film curve, on top of RealityKit's image.
final class DayReplayPost: @unchecked Sendable {
    private enum Kernel: String, CaseIterable {
        case occlusion = "replayOcclusion"
        case occlusionBlur = "replayOcclusionBlur"
        case scene = "replayScene"
        case dust = "replayDust"
        case bright = "replayBright"
        case blur = "replayBlur"
        case finish = "replayFinish"
    }

    private struct Fade {
        /// Reduce Motion fades between pictures, so the last one has to be kept.
        var keepsPictures = false
        var isRequested = false
        /// When the running cross-fade began.
        var start: CFTimeInterval?
    }

    static let fadeDuration: CFTimeInterval = 0.45

    let frame = Mutex(DayReplayPostFrame())
    /// Frames the GPU has finished with the effect on.
    let finishedFrames = Mutex(0)
    let depthPass: DayReplayDepthPass
    private let fade = Mutex(Fade())
    private let pipelines: [Kernel: any MTLComputePipelineState]
    private var targets: Targets?
    /// The last picture and the one it fades from.
    private var pictures: (shown: any MTLTexture, held: any MTLTexture)?

    init(device: any MTLDevice, library: any MTLLibrary) throws {
        var pipelines: [Kernel: any MTLComputePipelineState] = [:]
        for kernel in Kernel.allCases {
            guard let function = library.makeFunction(name: kernel.rawValue) else {
                throw DayReplayRoomFile.Failure.missing(kernel.rawValue)
            }
            pipelines[kernel] = try device.makeComputePipelineState(function: function)
        }
        self.pipelines = pipelines
        depthPass = try DayReplayDepthPass(device: device, library: library)
    }

    func keepPictures() { fade.withLock { $0.keepsPictures = true } }

    /// Cross-fades from the picture on screen to the next one.
    func beginFade() { fade.withLock { $0.isRequested = true } }

    private static func makeTexture(
        _ device: any MTLDevice, _ format: MTLPixelFormat, _ width: Int, _ height: Int
    ) -> (any MTLTexture)? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: format, width: max(width, 1), height: max(height, 1), mipmapped: false
        )
        descriptor.usage = [.shaderRead, .shaderWrite]
        descriptor.storageMode = .private
        return device.makeTexture(descriptor: descriptor)
    }

    private struct Targets {
        let width: Int
        let height: Int
        let occlusion, scratch, scene, bright: any MTLTexture
        let bloom: [(across: any MTLTexture, down: any MTLTexture)]

        init?(device: any MTLDevice, width: Int, height: Int) {
            func make(_ format: MTLPixelFormat, level: Int = 0) -> (any MTLTexture)? {
                makeTexture(device, format, width >> level, height >> level)
            }
            guard let occlusion = make(.r16Float), let scratch = make(.r16Float), let scene = make(.rgba16Float),
                  let bright = make(.rg11b10Float, level: 1) else { return nil }
            bloom = (1...5).compactMap { level in
                guard let across = make(.rg11b10Float, level: level),
                      let down = make(.rg11b10Float, level: level) else { return nil }
                return (across, down)
            }
            guard bloom.count == 5 else { return nil }
            (self.width, self.height) = (width, height)
            (self.occlusion, self.scratch, self.scene, self.bright) = (occlusion, scratch, scene, bright)
        }
    }

    // MARK: - Encoding, on RealityKit's render thread, one frame at a time

    func encode(commands: any MTLCommandBuffer, source: any MTLTexture, target: any MTLTexture, projection: simd_float4x4) {
        let (width, height) = (source.width, source.height)
        if targets?.width != width || targets?.height != height {
            targets = Targets(device: commands.device, width: width, height: height)
            pictures = nil
        }
        let distance = depthPass.encode(commands: commands, projection: projection, width: width, height: height)
        guard let targets, let distance else { return }
        var frame = frame.withLock { $0 }
        frame.projection = [projection.columns.0.x, projection.columns.1.y, 0, 0]
        frame.size = [Float(width), Float(height), 1 / Float(width), 1 / Float(height)]

        guard let encoder = commands.makeComputeCommandEncoder() else { return }
        light(encoder, targets, source: source, distance: distance, frame: frame)
        bloom(encoder, targets, frame: frame)
        encoder.endEncoding()
        finish(commands, targets, target: target, frame: frame)
        commands.addCompletedHandler { [weak self] _ in self?.finishedFrames.withLock { $0 += 1 } }
    }

    private func light(
        _ encoder: any MTLComputeCommandEncoder, _ targets: Targets, source: any MTLTexture, distance: any MTLTexture,
        frame: DayReplayPostFrame
    ) {
        run(.occlusion, encoder, [distance, targets.scratch], frame)
        run(.occlusionBlur, encoder, [targets.scratch, distance, targets.occlusion], frame, constants: Int32(1))
        run(.occlusionBlur, encoder, [targets.occlusion, distance, targets.scratch], frame, constants: Int32(2))
        run(.scene, encoder, [source, targets.scratch, distance, targets.scene], frame)
        guard frame.beamColor.w > 0, let dust = pipelines[.dust] else { return }
        let motes = 70
        encoder.setComputePipelineState(dust)
        encoder.setTextures([targets.scene, distance], range: 0..<2)
        encoder.dispatchThreads(
            MTLSize(width: motes, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: min(64, dust.maxTotalThreadsPerThreadgroup), height: 1, depth: 1)
        )
    }

    private func bloom(_ encoder: any MTLComputeCommandEncoder, _ targets: Targets, frame: DayReplayPostFrame) {
        run(.bright, encoder, [targets.scene, targets.bright], frame)
        var previous = targets.bright
        for (level, pair) in targets.bloom.enumerated() {
            let radius = Int32(3 + level * 2)
            run(.blur, encoder, [previous, pair.across], SIMD4<Int32>(1, 0, radius, 0))
            run(.blur, encoder, [pair.across, pair.down], SIMD4<Int32>(0, 1, radius, 0))
            previous = pair.down
        }
    }

    private func finish(
        _ commands: any MTLCommandBuffer, _ targets: Targets, target: any MTLTexture, frame: DayReplayPostFrame
    ) {
        let left = advanceFade(commands, targets)
        guard let encoder = commands.makeComputeCommandEncoder() else { return }
        // Write encoded values through a non-sRGB view so the dither lands on 8-bit steps.
        let plain = target.pixelFormat == .bgra8Unorm_srgb ? target.makeTextureView(pixelFormat: .bgra8Unorm) : nil
        let textures = [targets.scene] + targets.bloom.map(\.down) + [plain ?? target, pictures?.held, pictures?.shown]
        run(.finish, encoder, textures, frame, constants: SIMD2<Float>(plain == nil ? 1 : 0, left))
        encoder.endEncoding()
    }

    /// Freezes the picture on screen when a cross-fade starts, and returns how much of it is left.
    private func advanceFade(_ commands: any MTLCommandBuffer, _ targets: Targets) -> Float {
        let now = CACurrentMediaTime()
        // Nil while no cross-fade can happen, so the page keeps no spare pictures.
        let step = fade.withLock { fade -> (starts: Bool, left: Float)? in
            let starts = fade.isRequested
            if starts { (fade.isRequested, fade.start) = (false, now) }
            guard fade.keepsPictures else { return nil }
            guard let start = fade.start else { return (false, 0) }
            let left = 1 - (now - start) / Self.fadeDuration
            if left <= 0 { fade.start = nil }
            return (starts, Float(max(0, left)))
        }
        guard let step else { return 0 }
        guard let pictures else {
            if let shown = Self.makeTexture(commands.device, .rgba16Float, targets.width, targets.height),
               let held = Self.makeTexture(commands.device, .rgba16Float, targets.width, targets.height) {
                pictures = (shown, held)
            }
            // There is no earlier picture to fade from yet.
            fade.withLock { $0.start = nil }
            return 0
        }
        if step.starts, let blit = commands.makeBlitCommandEncoder() {
            blit.copy(from: pictures.shown, to: pictures.held)
            blit.endEncoding()
        }
        return step.left
    }

    /// Covers the last texture's size, except for the finish which covers the scene's.
    private func run<Block>(
        _ kernel: Kernel, _ encoder: any MTLComputeCommandEncoder, _ textures: [(any MTLTexture)?], _ block: Block
    ) {
        let covered = kernel == .finish ? textures.first : textures.last
        guard let pipeline = pipelines[kernel], case let size?? = covered else { return }
        encoder.setComputePipelineState(pipeline)
        encoder.setTextures(textures, range: 0..<textures.count)
        withUnsafeBytes(of: block) { bytes in
            if let base = bytes.baseAddress { encoder.setBytes(base, length: MemoryLayout<Block>.stride, index: 0) }
        }
        encoder.dispatchThreads(
            MTLSize(width: size.width, height: size.height, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
        )
    }

    private func run<Constants>(
        _ kernel: Kernel, _ encoder: any MTLComputeCommandEncoder, _ textures: [(any MTLTexture)?],
        _ frame: DayReplayPostFrame, constants: Constants
    ) {
        withUnsafeBytes(of: constants) { bytes in
            if let base = bytes.baseAddress { encoder.setBytes(base, length: MemoryLayout<Constants>.stride, index: 1) }
        }
        run(kernel, encoder, textures, frame)
    }
}

struct DayReplayPostEffect: PostProcessEffect {
    /// RealityKit keeps the last effect after the view is gone, so it must not keep the room's buffers alive.
    weak let post: DayReplayPost?

    init(post: DayReplayPost) { self.post = post }

    nonisolated mutating func postProcess(context: borrowing PostProcessEffectContext<any MTLCommandBuffer>) {
        guard let post else {
            if let blit = context.commandBuffer.makeBlitCommandEncoder() {
                blit.copy(from: context.sourceColorTexture, to: context.targetColorTexture)
                blit.endEncoding()
            }
            return
        }
        post.encode(
            commands: context.commandBuffer, source: context.sourceColorTexture, target: context.targetColorTexture,
            projection: context.projection
        )
    }
}
