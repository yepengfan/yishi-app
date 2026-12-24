import simd

typealias Vec3 = SIMD3<Float>

func mix(_ from: Float, _ to: Float, _ part: Float) -> Float { from + (to - from) * part }

func clamp(_ value: Float, _ low: Float = 0, _ high: Float = 1) -> Float { min(high, max(low, value)) }

func smooth(_ from: Float, _ to: Float, _ value: Float) -> Float {
    let part = clamp((value - from) / (to - from))
    return part * part * (3 - 2 * part)
}
