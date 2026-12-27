import SwiftUI
import YishiCore

/// One focus round in Settings: focus, then the break or open-ended overtime.
///
/// The Settings pictures only repeat what the rows below them say, so VoiceOver skips them.
struct FocusRoundRow: View {
    let settings: FocusSettings

    var body: some View {
        FocusRoundBar(round: FocusRoundPicture(settings: settings))
            .settingsPicture(animating: settings)
    }
}

/// A day from noon to noon with the usual sleep filled in.
struct SleepDayPicture: View {
    static let ticks = [12, 18, 0, 6, 12]

    let sleep: SleepSchedule
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 5) {
            SleepDayBar(sleep: sleep)
            tickLabels
        }
        // Larger ticks would run into each other. The rows below grow with the text size.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .settingsPicture(animating: sleep)
    }

    private var tickLabels: some View {
        // The hidden label gives the row its height, and the labels then sit on the quarters of the bar.
        Text(verbatim: "0").hidden().frame(maxWidth: .infinity).overlay {
            GeometryReader { area in
                HStack(spacing: 0) {
                    ForEach(Array(Self.ticks.enumerated()), id: \.offset) { index, hour in
                        let isFirst = index == 0, isLast = index == Self.ticks.count - 1
                        Text(verbatim: Self.label(hour: hour, locale: locale))
                            .fixedSize()
                            .frame(
                                width: area.size.width / (isFirst || isLast ? 8 : 4),
                                alignment: isFirst ? .leading : isLast ? .trailing : .center
                            )
                    }
                }
            }
        }
        .font(.caption2)
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }

    /// The hour in the system's 12-hour or 24-hour style.
    static func label(hour: Int, locale: Locale) -> String {
        let date = Date(timeIntervalSinceReferenceDate: TimeInterval(hour * 3_600))
        switch locale.hourCycle {
        case .zeroToTwentyThree, .oneToTwentyFour:
            // The localized style adds a unit in some languages, which the short axis has no room for.
            return hour.formatted(.number.locale(locale))
        default:
            var style = Date.FormatStyle(locale: locale).hour(.defaultDigits(amPM: .abbreviated))
            style.timeZone = .gmt
            return date.formatted(style)
        }
    }
}

struct FocusRoundBar: View {
    let round: FocusRoundPicture

    var body: some View {
        SettingsBar { width in
            let gap: CGFloat = 3
            HStack(spacing: gap) {
                part.fill(YishiPalette.focus)
                    .frame(width: max(0, width - gap) * round.focusShare)
                part.fill(LinearGradient(
                    colors: [YishiPalette.overrun, YishiPalette.overrun.opacity(round.isOpenEnded ? 0 : 1)],
                    startPoint: .leading,
                    endPoint: .trailing
                ))
            }
        }
    }

    private var part: RoundedRectangle { RoundedRectangle(cornerRadius: 4) }
}

struct SleepDayBar: View {
    let sleep: SleepSchedule

    var body: some View {
        SettingsBar { width in
            let point = width / CGFloat(SleepSchedule.minutesPerDay)
            ZStack(alignment: .leading) {
                Rectangle().fill(YishiPalette.subtleFill)
                ForEach(sleep.minutesAfterNoon, id: \.lowerBound) { part in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(YishiPalette.overrun)
                        .overlay {
                            // A short nap has no room for the moon.
                            if part.count > 130 {
                                Image(systemName: "moon")
                                    .font(.system(size: SettingsBar<EmptyView>.height * 0.55, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(width: CGFloat(part.count) * point)
                        .padding(.leading, CGFloat(part.lowerBound) * point)
                }
            }
        }
    }
}

/// A picture and the first row it belongs to, without a line between them.
struct PicturedRow<Picture: View, Row: View>: View {
    @ViewBuilder let picture: Picture
    @ViewBuilder let row: Row

    var body: some View {
        #if os(macOS)
        // The Mac form draws a line between any two rows, so both share one.
        // The spacing leaves as much room below the picture as above it, also around the focus ring of the field.
        VStack(spacing: 22) {
            picture
            row
        }
        .padding(.top, 4)
        #else
        picture
        row
        #endif
    }
}

/// The capsule both pictures draw in.
private struct SettingsBar<Content: View>: View {
    static var height: CGFloat {
        #if os(macOS)
        16
        #else
        22
        #endif
    }

    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        GeometryReader { area in content(area.size.width) }
            .frame(height: Self.height)
            .clipShape(.capsule)
    }
}

private extension View {
    func settingsPicture(animating value: some Equatable) -> some View {
        modifier(SettingsPictureStyle(value: value))
    }
}

private struct SettingsPictureStyle<Value: Equatable>: ViewModifier {
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: value)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .listRowSeparator(.hidden, edges: .bottom)
            // The picture belongs to the row below it.
            .listRowInsets(.top, 18)
            .listRowInsets(.bottom, 4)
    }
}
