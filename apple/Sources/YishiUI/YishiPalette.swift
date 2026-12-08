import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Semantic adaptive color tokens for Palette D (Muted Terracotta + Cool Slate Blue)
/// paired with native Apple system neutral surfaces.
public enum YishiPalette {
    /// Active focus accent: Light `#9E4B39`, Dark `#C96F5B`.
    public static let focus = adaptiveColor(
        light: RGB(158, 75, 57),
        dark: RGB(201, 111, 91)
    )

    /// Subtle progress ring track / Q1 soft accent: Light `#9E4B39` @ 14%, Dark `#C96F5B` @ 18%.
    public static let focusTrack = adaptiveColor(
        light: RGB(158, 75, 57, alpha: 0.14),
        dark: RGB(201, 111, 91, alpha: 0.18)
    )

    /// Second-lap flow overrun & Q2 important accent: Light `#4B5F75`, Dark `#7D97B3`.
    public static let overrun = adaptiveColor(
        light: RGB(75, 95, 117),
        dark: RGB(125, 151, 179)
    )

    /// Subtle selection glow / soft slate tint: Light `#4B5F75` @ 14%, Dark `#7D97B3` @ 20%.
    public static let overrunTrack = adaptiveColor(
        light: RGB(75, 95, 117, alpha: 0.14),
        dark: RGB(125, 151, 179, alpha: 0.20)
    )

    /// Faint Q2 calm quadrant wash inside the 2D planning radar.
    public static let calmZoneTint = adaptiveColor(
        light: RGB(75, 95, 117, alpha: 0.055),
        dark: RGB(125, 151, 179, alpha: 0.09)
    )

    /// Faint Q1 guard-rail quadrant wash inside the 2D planning radar.
    public static let guardZoneTint = adaptiveColor(
        light: RGB(158, 75, 57, alpha: 0.06),
        dark: RGB(201, 111, 91, alpha: 0.10)
    )

    /// Native Apple grouped/window canvas background.
    public static var canvasBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemGroupedBackground)
        #elseif canImport(AppKit)
        Color(nsColor: .windowBackgroundColor)
        #else
        Color.clear
        #endif
    }

    /// Native Apple elevated card surface for radar panel and task rows.
    public static var cardSurface: Color {
        #if canImport(UIKit)
        Color(uiColor: .secondarySystemGroupedBackground)
        #elseif canImport(AppKit)
        Color(nsColor: .controlBackgroundColor)
        #else
        Color.clear
        #endif
    }

    /// Subtle neutral control fill for chips and compact icon buttons.
    public static var subtleFill: Color {
        #if canImport(UIKit)
        Color(uiColor: .tertiarySystemFill)
        #elseif canImport(AppKit)
        Color(nsColor: .quaternaryLabelColor).opacity(0.45)
        #else
        Color.secondary.opacity(0.14)
        #endif
    }

    /// Crisp axis and dashed guard-line stroke inside the 2D planning radar.
    public static let radarAxis = adaptiveColor(
        light: RGB(17, 17, 19, alpha: 0.12),
        dark: RGB(245, 245, 247, alpha: 0.16)
    )

    /// Monochrome active chip fill preserving Palette D's <= 5% chroma budget.
    public static let chipSelectedFill = adaptiveColor(
        light: RGB(17, 17, 19),
        dark: RGB(245, 245, 247)
    )

    /// Contrasting ink on top of `chipSelectedFill`.
    public static let chipSelectedInk = adaptiveColor(
        light: RGB(255, 255, 255),
        dark: RGB(17, 17, 19)
    )

    /// Hairline divider and axis stroke adapting to Light and Dark modes.
    public static var hairline: Color {
        #if canImport(UIKit)
        Color(uiColor: .separator).opacity(0.45)
        #elseif canImport(AppKit)
        Color(nsColor: .separatorColor).opacity(0.75)
        #else
        Color.secondary.opacity(0.22)
        #endif
    }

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
