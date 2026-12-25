import Accelerate
import simd

typealias Vec3 = SIMD3<Float>

func mix(_ from: Float, _ to: Float, _ part: Float) -> Float { from + (to - from) * part }

func clamp(_ value: Float, _ low: Float = 0, _ high: Float = 1) -> Float { min(high, max(low, value)) }

func smooth(_ from: Float, _ to: Float, _ value: Float) -> Float {
    let part = clamp((value - from) / (to - from))
    return part * part * (3 - 2 * part)
}

/// Rounds every float to the nearest half float and returns the bits, because Swift has no `Float16` on Intel Macs.
func halfBits(_ values: [SIMD4<Float>]) -> [SIMD4<UInt16>] {
    var halves = [SIMD4<UInt16>](repeating: .zero, count: values.count)
    let width = vImagePixelCount(values.count * 4)
    values.withUnsafeBytes { source in
        halves.withUnsafeMutableBytes { target in
            var floats = vImage_Buffer(
                data: UnsafeMutableRawPointer(mutating: source.baseAddress), height: 1, width: width, rowBytes: source.count
            )
            var bits = vImage_Buffer(data: target.baseAddress, height: 1, width: width, rowBytes: target.count)
            let error = vImageConvert_PlanarFtoPlanar16F(&floats, &bits, vImage_Flags(kvImageNoFlags))
            assert(error == kvImageNoError)
        }
    }
    return halves
}
