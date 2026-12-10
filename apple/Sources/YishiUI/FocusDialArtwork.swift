import SwiftUI
import YishiCore

struct FocusDialArtwork: View {
    static let size: CGFloat = 290
    static let tickRadius: CGFloat = 126
    static let bandInnerRadius: CGFloat = 87
    static let meetingRadius: CGFloat = 136
    static let meetingWidth: CGFloat = 7
    static let infoWidth: CGFloat = 150

    let face: FocusDial.Face
    let plannedMinutes: Double
    let arcs: [ClosedRange<Double>]
    let accent: Color

    private var ink: Color { face.isOverrun ? YishiPalette.overrun : accent }

    var body: some View {
        ZStack {
            Canvas { context, _ in
                drawFace(in: context)
            }
            .rotationEffect(.degrees(face.rotation))

            if !arcs.isEmpty {
                Canvas { context, _ in
                    drawMeetings(in: context)
                }
                // Plan changes shift the ticks and the band together. Meetings move only with elapsed time.
                .rotationEffect(.degrees(FocusDial.meetingRotation(
                    plannedMinutes: plannedMinutes,
                    remainingMinutes: face.remainingMinutes
                )))
            }

            Canvas { context, _ in
                let index = Path { path in
                    path.move(to: CGPoint(x: Self.size / 2 - 7, y: 3))
                    path.addLine(to: CGPoint(x: Self.size / 2 + 7, y: 3))
                    path.addLine(to: CGPoint(x: Self.size / 2, y: 17))
                    path.closeSubpath()
                }
                context.fill(index, with: .color(ink))
            }
        }
        .frame(width: Self.size, height: Self.size)
        .allowsHitTesting(false)
    }

    private func drawFace(in context: GraphicsContext) {
        context.stroke(Path(ellipseIn: circle(radius: Self.tickRadius + 1)), with: .color(.secondary.opacity(0.15)))
        let angles = face.bandAngles
        if angles.upperBound > angles.lowerBound {
            let band = sector(inner: Self.bandInnerRadius, outer: Self.tickRadius - 2, angles: angles)
            context.fill(band, with: .color(ink.opacity(face.isOverrun ? 0.24 : 0.15)))
            let edge = arc(radius: Self.tickRadius - 2, angles: angles)
            context.stroke(edge, with: .color(ink), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }

        for value in face.tickValues {
            let angle = FocusDial.angle(for: Double(value))
            let isMajor = value.isMultiple(of: 5)
            let start = point(radius: isMajor ? 111 : 118, degrees: angle)
            let tick = Path { path in
                path.move(to: start)
                path.addLine(to: point(radius: Self.tickRadius, degrees: angle))
            }
            let tickInk = value < 0 ? YishiPalette.overrun : (isMajor ? .primary : .secondary)
            let style = StrokeStyle(lineWidth: isMajor ? 1.8 : 1, lineCap: .round)
            context.stroke(tick, with: .color(tickInk.opacity(isMajor ? 1 : 0.6)), style: style)
            if isMajor { drawNumber(value, angle: angle, in: context) }
        }
    }

    private func drawNumber(_ value: Int, angle: Double, in context: GraphicsContext) {
        let label = Text(abs(value).formatted(.number.grouping(.never)))
            .font(.system(size: 12, weight: value == 0 ? .semibold : .regular))
            .monospacedDigit()
            .foregroundStyle(value < 0 ? YishiPalette.overrun : (value == 0 ? .primary : .secondary))
        let position = point(radius: 99, degrees: angle)
        var upright = context
        upright.translateBy(x: position.x, y: position.y)
        upright.rotate(by: .degrees(-face.rotation))
        upright.draw(label, at: .zero)
    }

    private func drawMeetings(in context: GraphicsContext) {
        let inner = Self.meetingRadius - Self.meetingWidth / 2
        let outer = Self.meetingRadius + Self.meetingWidth / 2
        let mask = Path { path in
            for angles in arcs {
                path.addPath(sector(inner: inner, outer: outer, angles: angles))
            }
        }
        var clipped = context
        clipped.clip(to: mask)

        let stripes = Path { path in
            for offset in stride(from: -Self.size, through: Self.size, by: 6) {
                path.move(to: CGPoint(x: offset, y: 0))
                path.addLine(to: CGPoint(x: offset + Self.size, y: Self.size))
            }
        }
        clipped.stroke(stripes, with: .color(YishiPalette.overrun.opacity(0.65)), lineWidth: 2.5)
    }

    private func circle(radius: CGFloat) -> CGRect {
        let origin = Self.size / 2 - radius
        return CGRect(x: origin, y: origin, width: radius * 2, height: radius * 2)
    }

    private func point(radius: CGFloat, degrees: Double) -> CGPoint {
        let radians = Angle.degrees(degrees).radians
        return CGPoint(x: Self.size / 2 + radius * sin(radians), y: Self.size / 2 - radius * cos(radians))
    }

    private func arc(radius: CGFloat, angles: ClosedRange<Double>) -> Path {
        if angles.upperBound - angles.lowerBound >= 360 {
            return Path(ellipseIn: circle(radius: radius))
        }
        return Path { path in
            addArc(to: &path, radius: radius, from: angles.lowerBound, to: angles.upperBound)
        }
    }

    private func sector(inner: CGFloat, outer: CGFloat, angles: ClosedRange<Double>) -> Path {
        Path { path in
            let start = angles.lowerBound
            let end = angles.upperBound
            addArc(to: &path, radius: outer, from: start, to: end)
            path.addLine(to: point(radius: inner, degrees: end))
            addArc(to: &path, radius: inner, from: end, to: start)
            path.closeSubpath()
        }
    }

    private func addArc(to path: inout Path, radius: CGFloat, from start: Double, to end: Double) {
        let center = CGPoint(x: Self.size / 2, y: Self.size / 2)
        path.addRelativeArc(center: center, radius: radius, startAngle: .degrees(start - 90), delta: .degrees(end - start))
    }
}
