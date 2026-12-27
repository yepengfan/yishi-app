#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif
import XCTest

/// The seeded report has a stopped block first and two completed blocks after it.
extension YishiTaskFirstUITests {
    func testDotsFollowTheOrderTheBlocksHappenedLight() throws { try checkDotOrder(dark: false) }
    func testDotsFollowTheOrderTheBlocksHappenedDark() throws { try checkDotOrder(dark: true) }

    private enum Dot { case completed, partial, running }

    private func checkDotOrder(dark: Bool) throws {
        let app = launch(language: "en", dark: dark)
        let row = app.buttons["task-details-\(report)"].firstMatch
        let timer = app.buttons["task-timer-\(report)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8), app.debugDescription)
        let finished: [Dot] = [.partial, .completed, .completed]
        try assertDots(finished, in: row, diameter: 12)

        tap(timer)
        let effort = app.buttons["Task effort"].firstMatch
        XCTAssertTrue(effort.waitForExistence(timeout: 5), app.debugDescription)
        try assertDots(finished, in: effort, diameter: 9)
        tap(app.buttons["focus-control-play.fill"].firstMatch)
        XCTAssertTrue(app.buttons["focus-control-pause.fill"].firstMatch.waitForExistence(timeout: 5))
        try assertDots(finished + [.running], in: effort, diameter: 9)
        capture("Dot order timer \(dark ? "dark" : "light")", app)

        collapseTimer(app.buttons["collapse-timer"].firstMatch, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        try assertDots(finished + [.running], in: row, diameter: 12)
        capture("Dot order row \(dark ? "dark" : "light")", app)

        #if os(macOS)
        tap(row)
        let summary = app.descendants(matching: .any)["task-effort-summary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5), app.debugDescription)
        try assertDots(finished + [.running], in: summary, diameter: 12)
        capture("Dot order inspector \(dark ? "dark" : "light")", app)
        #endif
    }

    private func assertDots(_ expected: [Dot], in element: XCUIElement, diameter: CGFloat, line: UInt = #line) throws {
        var dots: [Dot] = []
        let deadline = Date().addingTimeInterval(5)
        repeat {
            dots = try terracottaDots(in: element, diameter: diameter)
        } while dots != expected && Date() < deadline
        if dots != expected { attach("Unexpected dots", screenshot: element.screenshot()) }
        XCTAssertEqual(dots, expected, element.debugDescription, line: line)
    }

    /// Reads the terracotta circles of the given size from left to right. Dashed estimate dots are gray.
    private func terracottaDots(in element: XCUIElement, diameter: CGFloat) throws -> [Dot] {
        #if os(macOS)
        let image = try XCTUnwrap(element.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #else
        let image = try XCTUnwrap(element.screenshot().image.cgImage)
        #endif
        let size = diameter * CGFloat(image.width) / element.frame.width
        let width = image.width, height = image.height
        let bitmap = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let data = try XCTUnwrap(bitmap.data).assumingMemoryBound(to: UInt8.self)
        let ink = (0..<(width * height)).map { index in
            let red = Int(data[index * 4]), green = Int(data[index * 4 + 1]), blue = Int(data[index * 4 + 2])
            // Low enough for the outline of a small dot, which is thinner than one pixel on a 1x Mac display.
            return red - blue > 30 && red - green > 20
        }
        let circles = connectedAreas(ink, width: width)
            .filter { abs($0.width - size) < size * 0.18 && abs($0.height - size) < size * 0.18 }
            .sorted { $0.minX < $1.minX }
        guard let first = circles.first else { return [] }
        return circles.filter { abs($0.midY - first.midY) < size * 0.2 }.map { circle in
            func isInked(_ offset: CGFloat) -> Bool {
                ink[Int(circle.midY) * width + Int(circle.midX + offset * size)]
            }
            return isInked(0.25) ? (isInked(-0.25) ? .completed : .partial) : .running
        }
    }

    private func connectedAreas(_ ink: [Bool], width: Int) -> [CGRect] {
        var unvisited = ink
        var areas: [CGRect] = []
        for start in ink.indices where unvisited[start] {
            unvisited[start] = false
            var stack = [start]
            var (minX, maxX, minY, maxY) = (start % width, start % width, start / width, start / width)
            while let index = stack.popLast() {
                let column = index % width, row = index / width
                (minX, maxX) = (min(minX, column), max(maxX, column))
                (minY, maxY) = (min(minY, row), max(maxY, row))
                for y in max(0, row - 1)...min(ink.count / width - 1, row + 1) {
                    for x in max(0, column - 1)...min(width - 1, column + 1) where unvisited[y * width + x] {
                        unvisited[y * width + x] = false
                        stack.append(y * width + x)
                    }
                }
            }
            areas.append(CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
        }
        return areas
    }
}
