import CoreGraphics
import Foundation
import Metal
import RealityKit
import simd
import YishiCore
import YishiUI

/// The RealityKit room. `show` puts every light, joint and prop where the hour says it belongs, and nothing
/// animates by itself.
@MainActor
final class DayReplayRoom {
    nonisolated static let bundle = Bundle.module

    let root = Entity()
    let post: DayReplayPost
    var nodes: [String: Entity] = [:]
    var curtains: [Cloth] = []
    var blanket: Cloth?
    /// Cover, breath and fold of the blanket as last draped.
    var blanketShape = Vec3(repeating: -9)

    private let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let globals: LowLevelTexture
    private var shapes: [(entity: Entity, shape: DayReplayDepthPass.Shape)] = []
    private let surfaceMaterial: CustomMaterial
    private var skyMaterial: CustomMaterial
    private let sky = ModelEntity()
    private let sun = Entity()
    private let lamp = Entity()
    private let camera = PerspectiveCamera()

    /// RealityKit light units per three.js unit, measured with a white matte patch.
    private static let sunUnits: Float = 1000 / .pi / 0.46 * 0.5
    private static let lampUnits: Float = 2350 * 0.5
    private static let lampHead = Vec3(-0.63, 1.32, -0.8)
    private static let lampTarget = Vec3(-0.84, 0.74, -0.46)
    private static let tints = ["top", "trim", "pants", "sock"]
    /// Texels of the per-frame texture, in the order of `Slot` in DayReplay.metal.
    private static let slotCount = 24

    /// Reads and unpacks off the main actor and yields between surfaces, so the page stays responsive.
    static func load() async throws -> DayReplayRoom {
        let file = try await DayReplayRoomFile.read()
        guard let device = MTLCreateSystemDefaultDevice() else { throw DayReplayRoomFile.Failure.noGraphics }
        let room = try DayReplayRoom(device: device, library: device.makeDefaultLibrary(bundle: bundle))
        try await room.furnish(file)
        return room
    }

    private init(device: any MTLDevice, library: any MTLLibrary) throws {
        guard let queue = device.makeCommandQueue() else { throw DayReplayRoomFile.Failure.noGraphics }
        self.device = device
        self.queue = queue
        post = try DayReplayPost(device: device, library: library)
        globals = try LowLevelTexture(descriptor: .init(
            pixelFormat: .rgba16Float, width: Self.slotCount, height: 1, textureUsage: [.shaderRead, .shaderWrite]
        ))
        let shader = CustomMaterial.SurfaceShader(named: "replaySurface", in: library)
        var material = try CustomMaterial(surfaceShader: shader, lightingModel: .lit)
        material.custom.texture = .init(try TextureResource(from: globals))
        surfaceMaterial = material
        material.writesDepth = false   // keeps occlusion off the view outside
        skyMaterial = material

        // The view outside the window, painted by the shader.
        sky.model = ModelComponent(mesh: .generatePlane(width: 2.3, height: 1.89), materials: [skyMaterial])
        sky.position = [-1.15, 1.47, -2.22]
        sky.components.set(DynamicLightShadowComponent(castsShadow: false))
        root.addChild(sky)

        try addShadowWalls(shader: shader, library: library)
        sun.components.set(DirectionalLightComponent.Shadow(
            shadowProjection: .fixed(zNear: 1, zFar: 16, orthographicScale: 6.8), depthBias: 1
        ))
        root.addChild(sun)
        let lampAt = Self.lampHead + simd_normalize(Self.lampTarget - Self.lampHead) * 0.1
        lamp.look(at: Self.lampTarget, from: lampAt, relativeTo: nil)
        lamp.components.set(SpotLightComponent.Shadow())
        root.addChild(lamp)
        camera.camera = PerspectiveCameraComponent(near: 3, far: 30, fieldOfViewInDegrees: 21)
        root.addChild(camera)
    }

    /// Walls and ceiling that only the sun's shadow pass sees, so daylight enters by the window alone.
    private func addShadowWalls(shader: CustomMaterial.SurfaceShader, library: any MTLLibrary) throws {
        var material = try CustomMaterial(
            surfaceShader: shader, geometryModifier: .init(named: "replayShadowOnly", in: library), lightingModel: .lit
        )
        material.faceCulling = .none
        for (size, place) in [
            (Vec3(6.4, 0.004, 5.4), Vec3(0, 2.594, 0)), (Vec3(0.1, 3.4, 5.4), Vec3(2.6, 1.1, 0)),
            (Vec3(0.1, 3.4, 5.4), Vec3(-2.6, 1.1, 0)), (Vec3(6.4, 1.1, 0.1), Vec3(0, -0.55, -1.95)),
        ] {
            let wall = ModelEntity(mesh: .generateBox(size: size), materials: [material])
            wall.position = place
            root.addChild(wall)
        }
    }

    private func furnish(_ file: DayReplayRoomFile) async throws {
        var textures: [TextureResource] = []
        for image in file.images {
            textures.append(try await TextureResource(
                image: image,
                // Raw on purpose: the color semantic converts to Display P3, and the shader decodes sRGB itself.
                options: .init(semantic: .raw, mipmapsMode: .allocateAndGenerateAll)
            ))
        }
        for node in file.nodes {
            let entity = Entity()
            entity.name = node.name
            entity.position = Vec3(node.position[0], node.position[1], node.position[2])
            entity.orientation = simd_quatf(ix: node.rotation[0], iy: node.rotation[1], iz: node.rotation[2], r: node.rotation[3])
            // The exporter already mirrored the left hand's vertices.
            if node.name != "hL" { entity.scale = Vec3(node.scale[0], node.scale[1], node.scale[2]) }
            nodes[node.name] = entity
            for surface in node.surfaces {
                try Task.checkCancellation()
                let vertices = await file.vertices(of: surface)
                try add(surface, vertices: vertices, file: file, textures: textures, to: entity)
            }
        }
        for node in file.nodes {
            guard let entity = nodes[node.name] else { continue }
            (node.parent.flatMap { nodes[$0] } ?? root).addChild(entity)
        }
    }

    private func add(
        _ surface: DayReplayRoomFile.Surface, vertices: [DayReplayVertex], file: DayReplayRoomFile,
        textures: [TextureResource], to entity: Entity
    ) throws {
        let mesh = try LowLevelMesh(descriptor: .init(
            vertexCapacity: surface.vertices, vertexAttributes: DayReplayVertex.attributes,
            vertexLayouts: [.init(bufferIndex: 0, bufferStride: DayReplayVertex.stride)],
            indexCapacity: surface.indices, indexType: .uint32
        ))
        mesh.withUnsafeMutableBytes(bufferIndex: 0) { buffer in vertices.withUnsafeBytes { buffer.copyMemory(from: $0) } }
        mesh.withUnsafeMutableIndices { buffer in file.withIndices(of: surface) { buffer.copyMemory(from: $0) } }
        mesh.parts.replaceAll([.init(
            indexCount: surface.indices, bounds: BoundingBox(min: surface.low, max: surface.high)
        )])
        let isGlass = surface.kind == 3 || surface.kind == 7
        let model = ModelEntity(
            mesh: try MeshResource(from: mesh),
            materials: [material(for: surface, isGlass: isGlass, isThin: entity.name == "disc", textures: textures)]
        )
        if !surface.shadow { model.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        entity.addChild(model)
        guard !isGlass, let commands = queue.makeCommandBuffer() else { return }
        let shape = DayReplayDepthPass.Shape(mesh: mesh, isDoubleSided: surface.double, commands: commands)
        commands.commit()
        shapes.append((model, shape))
        if entity.name.hasPrefix("cg.") {
            curtains.append(try Cloth(mesh: mesh, shape: shape, columns: 61, rows: 25, device: device))
        } else if entity.name == "bg" {
            blanket = try Cloth(mesh: mesh, shape: shape, columns: 71, rows: 49, device: device)
        }
    }

    private func material(
        for surface: DayReplayRoomFile.Surface, isGlass: Bool, isThin: Bool, textures: [TextureResource]
    ) -> CustomMaterial {
        var material = surfaceMaterial
        let tint = surface.tint.flatMap { Self.tints.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        material.custom.value = [
            surface.bumpScale, surface.bumpRatio[0], Float(surface.kind + 10 * tint),
            (surface.double ? 1 : 0) + (surface.map >= 0 ? 2 : 0),
        ]
        if textures.indices.contains(surface.map) { material.baseColor.texture = .init(textures[surface.map]) }
        if textures.indices.contains(surface.bump) { material.normal.texture = .init(textures[surface.bump]) }
        if surface.double || isThin { material.faceCulling = .none }
        if isGlass { material.blending = .transparent(opacity: .init(floatLiteral: 1)) }
        return material
    }

    // MARK: - One instant

    func show(_ state: DayReplayFrameState, aspect: Float) {
        light(state)
        let view = state.camera(aspect: aspect)
        camera.look(at: view.target, from: view.position, relativeTo: nil)
        person(state)
        props(state)
        drapeCurtains(idle: state.idle)
        let cameraToWorld = camera.transformMatrix(relativeTo: nil)
        post.depthPass.show(shapes, cameraToWorld: cameraToWorld)
        air(state, cameraToWorld: cameraToWorld)
    }

    private func light(_ state: DayReplayFrameState) {
        let light = DayReplayLight.at(hour: state.hour), night = state.night
        let target = Vec3(-0.3, 0.6, -0.4)
        sun.look(at: target, from: target + state.sunDirection * 8.5, relativeTo: nil)
        sun.components.set(DirectionalLightComponent(
            color: Self.color(light.sunColor), intensity: light.sunPower * state.sunGate * state.sunBoost * Self.sunUnits
        ))
        let warm = DayReplayLight.linear(0xFFBF73), cool = DayReplayLight.linear(0x6F9FE6)
        let lampColor = simd_mix(warm, cool, Vec3(repeating: state.overtime))
        // RealityKit reads these as full cone angles.
        lamp.components.set(SpotLightComponent(
            color: Self.color(lampColor), intensity: state.focus * mix(6, 11, night) * Self.lampUnits * 1.15,
            innerAngleInDegrees: 12, outerAngleInDegrees: 84, attenuationRadius: 1.35, attenuationFalloffExponent: 1.2
        ))
        writeGlobals(slots(state, light: light, lampColor: lampColor))
        skyMaterial.custom.value = [state.hour, state.idle.truncatingRemainder(dividingBy: 600), 5, 0]
        sky.model?.materials = [skyMaterial]
    }

    private func slots(_ state: DayReplayFrameState, light: DayReplayLight, lampColor: Vec3) -> [Vec3] {
        let night = state.night, strings = state.stringLights
        let hemisphere = light.ambientPower * mix(0.86, 0.72, night)
        func outside(_ hex: UInt32, _ part: Float) -> Vec3 {
            DayReplayLight.encoded(simd_mix(light.skyBottom, DayReplayLight.linear(hex), Vec3(repeating: part)))
        }
        let pajamas = Vec3(repeating: 1 - smooth(0.35, 0.95, state.station))
        func clothes(day: UInt32, bed: UInt32) -> Vec3 {
            simd_mix(DayReplayLight.linear(day), DayReplayLight.linear(bed), pajamas)
        }
        let string = DayReplayLight.linear(0xFFB566) * strings
        let slots = [
            light.ambientSky * hemisphere,
            light.ambientGround * hemisphere,
            light.ambientSky * light.ambientPower * mix(0.6, 0.42, night),
            Vec3(repeating: mix(0.11, 0.045, night)),
            lampColor * state.focus * mix(0.15, 0.95, night),
            string * 2.1,
            string * 1.9,
            DayReplayLight.linear(0xA9D0FF) * state.meeting * mix(0.3, 0.9, night),
            simd_mix(lampColor, Vec3(1, 1, 1), Vec3(repeating: 0.35)) * mix(0.35, 5, state.focus),
            lampColor * mix(0.2, 2.2, state.focus),
            DayReplayLight.linear(0xBCDCFF) * 1.4,
            DayReplayLight.linear(0xFFB45E) * strings * (5 + 0.4 * sin(state.idle * 2)),
            DayReplayLight.encoded(light.skyTop),
            DayReplayLight.encoded(light.skyBottom),
            outside(0x39456B, 0.34),
            outside(0x2A3252, 0.62),
            clothes(day: 0xEAD7B6, bed: 0x9DB3C4),
            clothes(day: 0xE0C99F, bed: 0xDFE7EA),
            clothes(day: 0x506078, bed: 0x8299AE),
            DayReplayLight.linear(state.station < 0.93 ? 0xF3ECE0 : 0x8D6A52),
        ]
        return slots + [Vec3](repeating: .zero, count: Self.slotCount - slots.count)
    }

    private func writeGlobals(_ slots: [Vec3]) {
        let texels = slots.map { SIMD4<Float16>(SIMD4<Float>($0, 1)) }
        let length = texels.count * MemoryLayout<SIMD4<Float16>>.stride
        guard let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder(),
              let buffer = device.makeBuffer(bytes: texels, length: length, options: .storageModeShared) else { return }
        blit.copy(
            from: buffer, sourceOffset: 0, sourceBytesPerRow: length, sourceBytesPerImage: length,
            sourceSize: MTLSize(width: texels.count, height: 1, depth: 1),
            to: globals.replace(using: commands), destinationSlice: 0, destinationLevel: 0, destinationOrigin: .init()
        )
        blit.endEncoding()
        commands.commit()
    }

    /// Hands beams, dust, steam and the backdrop to the effects.
    private func air(_ state: DayReplayFrameState, cameraToWorld: simd_float4x4) {
        let light = DayReplayLight.at(hour: state.hour)
        let pose = DayReplayPose.at(station: state.station, facing: state.facing, meeting: state.meeting)
        let mug = Self.mugPosition(Self.sippingHands(pose, state))
        post.frame.withLock {
            $0.cameraToWorld = cameraToWorld
            $0.background = SIMD4(light.backdrop, 1)
            $0.beamDirection = SIMD4(-state.sunDirection, state.beamStrength)
            $0.beamColor = SIMD4(light.sunColor, state.isDay ? 0.55 * state.sunGate : 0)
            $0.steam = SIMD4(mug, state.sip > 0.8 ? 0.26 : 0)
            $0.clock.x = state.idle
        }
    }

    private static func color(_ linear: Vec3) -> SpotLightComponent.Color {
        let encoded = DayReplayLight.encoded(linear)
        let components = [encoded.x, encoded.y, encoded.z, 1].map { CGFloat($0) }
        // RealityKit lights in Display P3 primaries. Tagging the same numbers as P3 keeps them unchanged.
        guard let space = CGColorSpace(name: CGColorSpace.displayP3),
              let color = CGColor(colorSpace: space, components: components) else { return .white }
        #if os(macOS)
        return SpotLightComponent.Color(cgColor: color) ?? .white
        #else
        return SpotLightComponent.Color(cgColor: color)
        #endif
    }
}
