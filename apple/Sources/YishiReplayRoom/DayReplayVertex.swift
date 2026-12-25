import Metal
import RealityKit
import simd

/// One vertex as the room shader reads it, packed to 40 bytes.
struct DayReplayVertex: Sendable {
    static let stride = MemoryLayout<Self>.stride
    static let attributes: [LowLevelMesh.Attribute] = [
        .init(semantic: .position, format: .float3, offset: 0),
        .init(semantic: .uv0, format: .half2, offset: 12),
        .init(semantic: .normal, format: .short4Normalized, offset: 16),
        .init(semantic: .tangent, format: .int1010102Normalized, offset: 24),
        .init(semantic: .bitangent, format: .int1010102Normalized, offset: 28),
        .init(semantic: .color, format: .uchar4Normalized, offset: 32),
        .init(semantic: .uv1, format: .uchar2Normalized, offset: 36),
    ]

    private var x: Float = 0
    private var y: Float = 0
    private var z: Float = 0
    /// The bits of two half floats. Swift has no `Float16` on Intel Macs.
    var uv: SIMD2<UInt16> = .zero
    private var normal: SIMD4<Int16> = .zero
    private var tangent: UInt32 = 0
    private var bitangent: UInt32 = 0
    /// sRGB-encoded base color.
    var color: SIMD4<UInt8> = .init(repeating: 255)
    /// Roughness, metalness.
    var surface: SIMD2<UInt8> = .zero

    var position: Vec3 {
        get { [x, y, z] }
        set { (x, y, z) = (newValue.x, newValue.y, newValue.z) }
    }

    /// Stores the normal with a tangent frame around it, which the shader expresses bumps in.
    mutating func orient(_ direction: Vec3, along guide: Vec3? = nil) {
        let guide = guide ?? (abs(direction.y) < 0.9 ? [0, 1, 0] : [1, 0, 0])
        let side = simd_normalize(guide - direction * simd_dot(guide, direction))
        normal = SIMD4(SIMD4<Float>(direction, 0) * 32_767, rounding: .toNearestOrEven)
        tangent = Self.packed(side)
        bitangent = Self.packed(simd_cross(direction, side))
    }

    private static func packed(_ direction: Vec3) -> UInt32 {
        let steps = SIMD3<Int32>(direction * 511, rounding: .toNearestOrEven)
        func bits(_ value: Int32) -> UInt32 { UInt32(bitPattern: value) & 1_023 }
        return bits(steps.x) | bits(steps.y) << 10 | bits(steps.z) << 20
    }
}
