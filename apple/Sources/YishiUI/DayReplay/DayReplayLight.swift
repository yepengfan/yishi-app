import Foundation
import simd

/// Sky, sun and ambient light of the replay room, blended between hourly keyframes.
///
/// Colors are linear sRGB. The room and the labels over it both read this table.
public struct DayReplayLight: Sendable {
    public var skyTop, skyBottom, sunColor, ambientSky, ambientGround, backdrop: SIMD3<Float>
    public var sunPower, ambientPower: Float

    private struct Key {
        let hour: Float
        let light: DayReplayLight

        init(
            _ hour: Float, sky: (top: UInt32, bottom: UInt32), sun: (color: UInt32, power: Float),
            ambient: (sky: UInt32, ground: UInt32), ambientPower: Float, backdrop: UInt32
        ) {
            self.hour = hour
            light = DayReplayLight(
                skyTop: linear(sky.top), skyBottom: linear(sky.bottom), sunColor: linear(sun.color),
                ambientSky: linear(ambient.sky), ambientGround: linear(ambient.ground), backdrop: linear(backdrop),
                sunPower: sun.power, ambientPower: ambientPower
            )
        }
    }

    private static let keys = [
        Key(0, sky: (0x0A1233, 0x27305E), sun: (0x8FA8FF, 1.1),
            ambient: (0x8093D6, 0x4A4A72), ambientPower: 1.15, backdrop: 0x1C2140),
        Key(4.8, sky: (0x111B45, 0x3A3F73), sun: (0x8FA8FF, 0.9),
            ambient: (0x8093D6, 0x4A4A72), ambientPower: 1.15, backdrop: 0x20264A),
        Key(6, sky: (0x51609F, 0xF2A27C), sun: (0xFF9A5E, 0.5),
            ambient: (0xA99AB8, 0x6A5260), ambientPower: 0.85, backdrop: 0x6D668C),
        Key(6.8, sky: (0x7FA3D6, 0xFFD2A0), sun: (0xFFB070, 5),
            ambient: (0xDCC6C4, 0x9A7763), ambientPower: 1.25, backdrop: 0xD9B7A4),
        Key(8.5, sky: (0x74B1EA, 0xD8EEFB), sun: (0xFFE0B4, 6.4),
            ambient: (0xF2EDE6, 0xB99878), ambientPower: 1.6, backdrop: 0xF6DCBC),
        Key(12.5, sky: (0x5FA6E8, 0xCFE8FA), sun: (0xFFF0D8, 6.4),
            ambient: (0xF7F4EE, 0xBFA283), ambientPower: 1.75, backdrop: 0xF7E6CF),
        Key(15.5, sky: (0x6FABE2, 0xF3E6CF), sun: (0xFFDCA6, 6.2),
            ambient: (0xF5EAD9, 0xBB9875), ambientPower: 1.6, backdrop: 0xF7DCB8),
        Key(17.4, sky: (0x6F86C4, 0xFFB47C), sun: (0xFF9850, 5.6),
            ambient: (0xE8BFA6, 0x96685A), ambientPower: 1.25, backdrop: 0xDFA98A),
        Key(18.5, sky: (0x4A4F94, 0xF0866A), sun: (0xFF7D55, 0.4),
            ambient: (0xA987A8, 0x5D4558), ambientPower: 0.95, backdrop: 0x8D6681),
        Key(19.8, sky: (0x1B2456, 0x5A4A80), sun: (0x8FA8FF, 0.4),
            ambient: (0x8A90CC, 0x4C466C), ambientPower: 1.08, backdrop: 0x363863),
        Key(21, sky: (0x0D1638, 0x2C3565), sun: (0x8FA8FF, 1),
            ambient: (0x8093D6, 0x4A4A72), ambientPower: 1.12, backdrop: 0x20264A),
        Key(24, sky: (0x0A1233, 0x27305E), sun: (0x8FA8FF, 1.1),
            ambient: (0x8093D6, 0x4A4A72), ambientPower: 1.15, backdrop: 0x1C2140),
    ]

    public static func at(hour: Float) -> DayReplayLight {
        let index = max(0, (keys.dropLast().lastIndex { $0.hour <= hour }) ?? 0)
        let (from, to) = (keys[index], keys[index + 1])
        let part = min(max((hour - from.hour) / (to.hour - from.hour), 0), 1)
        func mix(_ path: KeyPath<DayReplayLight, SIMD3<Float>>) -> SIMD3<Float> {
            simd_mix(from.light[keyPath: path], to.light[keyPath: path], SIMD3(repeating: part))
        }
        return DayReplayLight(
            skyTop: mix(\.skyTop), skyBottom: mix(\.skyBottom), sunColor: mix(\.sunColor),
            ambientSky: mix(\.ambientSky), ambientGround: mix(\.ambientGround), backdrop: mix(\.backdrop),
            sunPower: from.light.sunPower + (to.light.sunPower - from.light.sunPower) * part,
            ambientPower: from.light.ambientPower + (to.light.ambientPower - from.light.ambientPower) * part
        )
    }

    // MARK: - Color math

    /// Linear light from an sRGB hex value.
    public static func linear(_ hex: UInt32) -> SIMD3<Float> {
        func channel(_ shift: UInt32) -> Float { Float(linear(Double((hex >> shift) & 255) / 255)) }
        return SIMD3(channel(16), channel(8), channel(0))
    }

    public static func encoded(_ color: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(Float(encoded(Double(color.x))), Float(encoded(Double(color.y))), Float(encoded(Double(color.z))))
    }

    private static func linear(_ value: Double) -> Double {
        value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    private static func encoded(_ value: Double) -> Double {
        value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
    }

    /// The backdrop after the room's film curve, as sRGB. Matches `aces` in DayReplay.metal.
    static func backdropOnScreen(hour: Double) -> [Double] {
        let color = at(hour: Float(hour)).backdrop * 1.05 / 0.6
        let input = simd_float3x3([0.59719, 0.076, 0.0284], [0.35458, 0.90834, 0.13383], [0.04823, 0.01566, 0.83777]) * color
        let curve = (input * (input + 0.0245786) - 0.000090537) / (input * (0.983729 * input + 0.432951) + 0.238081)
        let output = simd_float3x3([1.60475, -0.10208, -0.00327], [-0.53108, 1.10813, -0.07276], [-0.07367, -0.00605, 1.07602])
            * curve
        return [output.x, output.y, output.z].map { encoded(Double(min(max($0, 0), 1))) }
    }

    /// WCAG contrast ratio of two sRGB colors.
    static func contrast(_ first: [Double], _ second: [Double]) -> Double {
        func luminance(_ color: [Double]) -> Double {
            zip(color, [0.2126, 0.7152, 0.0722]).reduce(0) { $0 + linear($1.0) * $1.1 }
        }
        let (one, two) = (luminance(first), luminance(second))
        return (max(one, two) + 0.05) / (min(one, two) + 0.05)
    }
}
