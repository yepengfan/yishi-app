import SwiftUI
import YishiCore

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct AnimatedTimerAccent<Content: View>: View, Animatable {
    nonisolated var slateAmount: Double
    @ViewBuilder let content: (Color) -> Content

    nonisolated var animatableData: Double {
        get { slateAmount }
        set { slateAmount = newValue }
    }

    var body: some View {
        let tint = YishiPalette.focus.mix(with: YishiPalette.overrun, by: slateAmount)
        // The interpolated color updates independently of the native controls' layout and hit regions.
        content(tint).transaction { $0.animation = nil }
    }
}

/// Semantic adaptive color tokens for Next - 一事 across Focus (Palette D) and
/// the 4-quadrant Planning radar (Palette A - Matte Semantic Tints).
public enum YishiPalette {
    /// System danger color for overdue timestamps in the menu bar panel.
    public static let overdue = Color.red
    /// System danger color for deleting. A plain button on the Mac does not show its destructive role, and a swipe
    /// action takes the app's accent instead of it.
    static let destructive = Color.red

    /// System Health heart accent.
    public static let healthHeart = Color.pink
    public static let healthSwitchOn = Color.green

    /// Active focus accent & Q1 red-line solid: Light `#9E4B39`, Dark `#C96F5B`.
    public static let focus = adaptiveColor(
        light: RGB(158, 75, 57),
        dark: RGB(201, 111, 91)
    )

    /// Subtle progress ring track / Q1 soft border: Light `#9E4B39` @ 14%, Dark `#C96F5B` @ 18%.
    public static let focusTrack = adaptiveColor(
        light: RGB(158, 75, 57, alpha: 0.14),
        dark: RGB(201, 111, 91, alpha: 0.18)
    )

    /// Second-lap flow overrun overlay: Light `#4B5F75`, Dark `#7D97B3`.
    public static let overrun = adaptiveColor(
        light: RGB(75, 95, 117),
        dark: RGB(125, 151, 179)
    )

    // The Lock Screen card and system-black Dynamic Island have fixed contrast surfaces.
    public static let liveActivityFocusGradient = [RGB(184, 100, 79), RGB(143, 69, 53)].map(fixedColor)
    public static let liveActivitySlateGradient = [RGB(111, 132, 156), RGB(75, 95, 117)].map(fixedColor)
    public static let liveActivityFocusInk = fixedColor(RGB(208, 122, 99))
    public static let liveActivitySlateInk = fixedColor(RGB(143, 166, 192))

    /// Neutral ink for completed and partially filled task effort dots.
    public static let taskEffortInk = adaptiveColor(light: RGB(28, 28, 30), dark: RGB(242, 242, 247))

    /// Neutral dashed outline for remaining task effort.
    public static let taskEffortRemainingInk = adaptiveColor(light: RGB(199, 199, 204), dark: RGB(99, 99, 102))

    // MARK: - Calendar Timeline Ribbon Tokens

    static func scheduleCalendarTint(_ event: CalendarEvent) -> Color {
        if let tint = event.tint {
            return Color(.sRGB, red: tint.red, green: tint.green, blue: tint.blue)
        }
        switch event.sourceKind {
        case .apple: return quadrantQ2Accent
        case .google: return overrun
        case .other: return .secondary
        }
    }

    /// Subtle Cool Slate Blue fill for busy calendar blocks on the focus ribbon.
    public static let calendarBusyFill = adaptiveColor(
        light: RGB(75, 95, 117, alpha: 0.14),
        dark: RGB(125, 151, 179, alpha: 0.22)
    )

    /// Crisp Cool Slate Blue stroke for busy calendar blocks.
    public static let calendarBusyStroke = adaptiveColor(
        light: RGB(75, 95, 117, alpha: 0.36),
        dark: RGB(125, 151, 179, alpha: 0.46)
    )

    /// Subtle diagonal hatch line inside busy calendar blocks.
    public static let calendarBusyHatch = adaptiveColor(
        light: RGB(75, 95, 117, alpha: 0.16),
        dark: RGB(125, 151, 179, alpha: 0.22)
    )

    /// Legible Cool Slate Blue ink for short meeting labels inside expanded busy blocks.
    public static let calendarBusyInk = adaptiveColor(
        light: RGB(56, 74, 94),
        dark: RGB(180, 202, 224)
    )

    /// Subtle Muted Sage Green wash for available free focus slots and free caliper windows.
    public static let freeSlotFill = adaptiveColor(
        light: RGB(59, 122, 87, alpha: 0.10),
        dark: RGB(99, 176, 136, alpha: 0.15)
    )

    /// Dashed Muted Sage Green border for available free focus slots.
    public static let freeSlotStroke = adaptiveColor(
        light: RGB(59, 122, 87, alpha: 0.46),
        dark: RGB(99, 176, 136, alpha: 0.54)
    )

    /// Soft Matte Terracotta conflict wash for colliding readout chips and dial warnings.
    public static let conflictFill = adaptiveColor(
        light: RGB(158, 75, 57, alpha: 0.15),
        dark: RGB(201, 111, 91, alpha: 0.24)
    )

    /// Borderless translucent sage wash for a clear frameless ghost Pomodoro block (Option A).
    public static let ghostFreeFill = adaptiveColor(
        light: RGB(59, 122, 87, alpha: 0.20),
        dark: RGB(99, 176, 136, alpha: 0.26)
    )

    /// Borderless translucent terracotta wash for a colliding frameless ghost Pomodoro block (Option A).
    public static let ghostConflictFill = adaptiveColor(
        light: RGB(158, 75, 57, alpha: 0.20),
        dark: RGB(201, 111, 91, alpha: 0.26)
    )

    /// Subtle terracotta diagonal hatching rendered strictly on overlap slices inside the ghost block.
    public static let conflictOverlapHatch = adaptiveColor(
        light: RGB(158, 75, 57, alpha: 0.30),
        dark: RGB(201, 111, 91, alpha: 0.36)
    )

    /// Neutral translucent wash for past-time frameless ghost inspection.
    public static let caliperNeutralFill = adaptiveColor(
        light: RGB(142, 142, 147, alpha: 0.14),
        dark: RGB(142, 142, 147, alpha: 0.22)
    )

    // MARK: - Palette A: Semantic 4-Quadrant Radar Tokens

    /// Q1 (Top-Left, Red-Line / Action) matte terracotta wash: Light `#9E4B39` @ 13%, Dark `#C96F5B` @ 22%.
    public static let quadrantQ1Fill = adaptiveColor(
        light: RGB(158, 75, 57, alpha: 0.13),
        dark: RGB(201, 111, 91, alpha: 0.22)
    )

    /// Q1 solid accent: Light `#9E4B39`, Dark `#C96F5B`.
    public static let quadrantQ1Accent = focus

    /// Q2 (Top-Right, Healthy Calm Zone) muted sage green wash: Light `#3B7A57` @ 11%, Dark `#5FA882` @ 18%.
    public static let quadrantQ2Fill = adaptiveColor(
        light: RGB(59, 122, 87, alpha: 0.11),
        dark: RGB(95, 168, 130, alpha: 0.18)
    )

    /// Q2 solid accent (dots, Q2 micro-label, footer, list badge): Light `#3B7A57`, Dark `#63B088`.
    public static let quadrantQ2Accent = adaptiveColor(
        light: RGB(59, 122, 87),
        dark: RGB(99, 176, 136)
    )

    /// Q3 (Bottom-Left, Urgent Chore) warm sand amber wash: Light `#B5843B` @ 11%, Dark `#D9AA62` @ 15%.
    public static let quadrantQ3Fill = adaptiveColor(
        light: RGB(181, 132, 59, alpha: 0.11),
        dark: RGB(217, 170, 98, alpha: 0.15)
    )

    /// Q3 solid accent (dots, Q3 micro-label, list badge): Light `#B5843B`, Dark `#D9AA62`.
    public static let quadrantQ3Accent = adaptiveColor(
        light: RGB(181, 132, 59),
        dark: RGB(217, 170, 98)
    )

    /// Q4 (Bottom-Right, Quiet Background) neutral mist gray wash: Light `#8E8E93` @ 8%, Dark `#787880` @ 12%.
    public static let quadrantQ4Fill = adaptiveColor(
        light: RGB(142, 142, 147, alpha: 0.08),
        dark: RGB(120, 120, 128, alpha: 0.12)
    )

    /// Q4 subtle accent (Q4 micro-label, list badge): Light `#9A9AA0`, Dark `#63636A`.
    public static let quadrantQ4Accent = adaptiveColor(
        light: RGB(154, 154, 160),
        dark: RGB(99, 99, 106)
    )

    /// Q4 quiet dot fill: Light `#A8A8B0`, Dark `#6E6E76`.
    public static let quadrantQ4Dot = adaptiveColor(
        light: RGB(168, 168, 176),
        dark: RGB(110, 110, 118)
    )

    public static func quadrantFill(for quadrant: EisenhowerQuadrant) -> Color {
        switch quadrant {
        case .q1: quadrantQ1Fill
        case .q2: quadrantQ2Fill
        case .q3: quadrantQ3Fill
        case .q4: quadrantQ4Fill
        }
    }

    public static func quadrantAccent(for quadrant: EisenhowerQuadrant) -> Color {
        switch quadrant {
        case .q1: quadrantQ1Accent
        case .q2: quadrantQ2Accent
        case .q3: quadrantQ3Accent
        case .q4: quadrantQ4Accent
        }
    }

    public static func quadrantDot(for quadrant: EisenhowerQuadrant) -> Color {
        switch quadrant {
        case .q1: quadrantQ1Accent
        case .q2: quadrantQ2Accent
        case .q3: quadrantQ3Accent
        case .q4: quadrantQ4Dot
        }
    }

    public static func queueAccent(for token: QueueAccentToken) -> Color {
        switch token {
        case .terracotta: focus
        case .sage: quadrantQ2Accent
        case .slate: overrun
        case .amber: quadrantQ3Accent
        case .mist: quadrantQ4Accent
        }
    }

    static func timerAccent(for accent: FocusTimerAccent) -> Color {
        switch accent {
        case .terracotta: focus
        case .slate: overrun
        }
    }

    static let timerAccentAnimation = Animation.easeInOut(duration: 0.5)

    // MARK: - Neutral System Surfaces & Controls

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

    /// Hairline divider adapting to Light and Dark modes.
    public static var hairline: Color {
        #if canImport(UIKit)
        Color(uiColor: .separator).opacity(0.45)
        #elseif canImport(AppKit)
        Color(nsColor: .separatorColor).opacity(0.75)
        #else
        Color.secondary.opacity(0.22)
        #endif
    }

    // MARK: - Day Replay

    /// The room's backdrop, also shown while the room loads or when it cannot.
    public static func replayBackdrop(hour: Double) -> Color {
        replayColor(DayReplayLight.backdropOnScreen(hour: hour))
    }

    /// The clock's digits. `DayReplayClockStyle` picks the color for the hour.
    static func replayClockInk(hour: Double) -> Color { replayColor(DayReplayClockStyle(hour: hour).ink) }

    /// The soft veil between the digits and the room.
    static func replayClockVeil(hour: Double) -> Color {
        let style = DayReplayClockStyle(hour: hour)
        return replayColor(style.veil).opacity(style.veilOpacity)
    }

    private static func replayColor(_ components: [Double]) -> Color {
        Color(.sRGB, red: components[0], green: components[1], blue: components[2])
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

    private static func fixedColor(_ rgb: RGB) -> Color {
        Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue, opacity: rgb.alpha)
    }
}
