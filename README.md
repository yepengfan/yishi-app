<p align="center">English · <a href="README.zh-Hans.md">简体中文</a></p>

[Next app icon]
<h1 align="center">Next</h1>
<p align="center"><b>Do the one right thing next.</b><br>A calm to-do list and focus timer for iPhone and Mac.</p>
[Hero: iPhone Tasks screen + Mac window, side by side, light]

## Why Next

Most planners make you manage the plan. Next keeps you on the task.
Open it and you see what to do now. Press play if the task deserves a timer.
Every block you time becomes a real record of how long things take.

- **Tasks first.** The timer is optional. Plain to-dos work the way you expect.
- **One glance.** Shape and color instead of text, so you see what matters at a glance.
- **Native.** Built with SwiftUI for iPhone and Mac, synced through your own iCloud.

## What you can do

### Plan with the four quadrants
Sort tasks by importance and urgency. Break big tasks into steps, repeat them like Apple Reminders, add notes, and reorder today's list by hand.
[Screenshot: Tasks with quadrant radar]

### Focus with a dial
Turn the dial to set the time. Upcoming meetings show on the dial's edge, so you know how long you really have. Stop early or run over; Next records what actually happened. On iPhone, breaks can be saved to Apple Health as Mindful Minutes.
[Screenshot: Timer page, focus and break]

### See where the day went
Schedule puts your calendar and the time you actually spent side by side.
[Screenshot: Schedule, iPhone + Mac]

### Queues for time you have
Keep a reading list or any queue with a time budget. Next suggests the next item from queues that still have time left in their budget.
[Screenshot: Queue]

### Always at hand
Lock Screen Live Activity and Dynamic Island, Home Screen and desktop widgets, and a Mac menu bar timer.
[Screenshot strip: Live Activity · widget · menu bar]

## Coming next

- **AI time estimates** learned from your own history, to tell you what is really urgent.
- **MCP integration** so AI agents can read and plan your tasks.
- **Observability and evals** for the AI features, built in from day one.

## Availability

Next is in private testing on TestFlight. Requires iOS 26 or macOS 26.
English and Simplified Chinese.

## Under the hood

SwiftUI, Swift Package shared by iPhone and Mac, CloudKit sync, EventKit, HealthKit, WidgetKit and ActivityKit. A planned AWS serverless backend hosts the AI and MCP services. See [Architecture](docs/architecture.md) and [Design System](docs/design-system.md).

Building, testing and contributing: [docs/development.md](docs/development.md).
