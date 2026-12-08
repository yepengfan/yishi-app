import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Semantic adaptive color tokens for Palette D (Muted Terracotta + Cool Slate Blue).
public enum YishiPalette {
    /// Active focus accent: Light `#9E4B39`, Dark `#C96F5B`.
    public static let focus = adaptiveColor(
        light: RGB(158, 75, 57),
        dark: RGB(201, 111, 91)
    )

    /// Subtle progress ring track: Light `#9E4B39` @ 14%, Dark `#C96F5B` @ 18%.
    public static let focusTrack = adaptiveColor(
        light: RGB(158, 75, 57, alpha: 0.14),
        dark: RGB(201, 111, 91, alpha: 0.18)
    )

    /// Second-lap flow overrun overlay: Light `#4B5F75`, Dark `#7D97B3`.
    public static let overrun = adaptiveColor(
        light: RGB(75, 95, 117),
        dark: RGB(125, 151, 179)
    )

    private struct RGB: Sendable {
        let red: Double
        let green: Double
        let blue: Double
        let alpha: Double

        init(_ r: Int, _ g: Int, _ b: Int, alpha: Double = 1.0) {
            self.red = Double(r) / 255.0
            self.green = Double(g) / 255.0
            self.blue = Double(b) / 255.0
            self.alpha = alpha
        }
    }

    private static func adaptiveColor(light: RGB, dark: RGB) -> Color {
        #if canImport(UIKit)
        Color(
            uiColor: UIColor { traits in
                let rgb = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(
                    red: rgb.red,
                    green: rgb.green,
                    blue: rgb.blue,
                    alpha: rgb.alpha
                )
            }
        )
        #elseif canImport(AppKit)
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                let rgb = isDark ? dark : light
                return NSColor(
                    srgbRed: rgb.red,
                    green: rgb.green,
                    blue: rgb.blue,
                    alpha: rgb.alpha
                )
            }
        )
        #else
        Color(
            .sRGB,
            red: light.red,
            green: light.green,
            blue: light.blue,
            opacity: light.alpha
        )
        #endif
    }
}
