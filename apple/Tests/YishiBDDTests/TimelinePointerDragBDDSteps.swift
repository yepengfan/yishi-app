import Testing
@testable import YishiCore

@MainActor
enum TimelinePointerDragBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the macOS timeline is at (\\d+) points in a (\\d+)-point scroll range") { world, captures in
            world.timelinePointerDrag = TimelinePointerDrag(
                initialOffset: Double(captures[0]) ?? 0,
                maximumOffset: Double(captures[1]) ?? 0
            )
        }

        try registry.register("I drag the timeline by (-?\\d+) points") { world, captures in
            world.lastTimelineOffset = world.timelinePointerDrag?.move(to: Double(captures[0]) ?? 0)
        }
        try registry.register("I release with predicted translation (-?\\d+) points") { world, captures in
            world.lastTimelineOffset = world.timelinePointerDrag?.glideTarget(predictedTranslation: Double(captures[0]) ?? 0)
        }
        try registry.register("the timeline offset should be (\\d+) points") { world, captures in
            #expect(world.lastTimelineOffset == Double(captures[0]))
        }

        try registry.register("I move the mouse by (\\d+) points before releasing") { world, captures in
            world.reachedTimelineDragThreshold = TimelinePointerDrag.reachesThreshold(
                horizontal: Double(captures[0]) ?? 0,
                vertical: 0
            )
        }
        try registry.register("the gesture should remain a click") { world, _ in
            #expect(!world.reachedTimelineDragThreshold)
        }
    }
}
