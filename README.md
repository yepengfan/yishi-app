<p align="center">English · <a href="README.zh-Hans.md">简体中文</a></p>

<p align="center"><img src="docs/images/app-icon.png" width="96" alt="Next app icon"></p>
<h1 align="center">Next</h1>
<p align="center"><b>Do the one right thing next.</b><br>A calm to-do list and focus timer for iPhone and Mac.</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/hero-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/hero-light.png">
    <img src="docs/images/hero-light.png" alt="Next Tasks on iPhone and Mac" width="980">
  </picture>
</p>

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

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/tasks-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/tasks-light.png">
    <img src="docs/images/tasks-light.png" alt="Tasks and the four-quadrant radar on iPhone" width="430">
  </picture>
</p>

### Focus with a dial
Turn the dial to set the time. Upcoming meetings show on the dial's edge, so you know how long you really have. Stop early or run over; Next records what actually happened. On iPhone, breaks can be saved to Apple Health as Mindful Minutes.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/timer-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/timer-light.png">
    <img src="docs/images/timer-light.png" alt="The iPhone timer during focus and during a break" width="680">
  </picture>
</p>

### See where the day went
Schedule puts your calendar and the time you actually spent side by side.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/schedule-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/schedule-light.png">
    <img src="docs/images/schedule-light.png" alt="Calendar events and recorded focus time on iPhone and Mac" width="980">
  </picture>
</p>

### Queues for time you have
Keep a reading list or any queue with a time budget. Next suggests the next item from queues that still have time left in their budget.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/queue-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/queue-light.png">
    <img src="docs/images/queue-light.png" alt="Time-budgeted queues on iPhone" width="430">
  </picture>
</p>

### Always at hand
Lock Screen Live Activity and Dynamic Island, Home Screen and desktop widgets, and a Mac menu bar timer.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/always-at-hand-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/always-at-hand-light.png">
    <img src="docs/images/always-at-hand-light.png" alt="Lock Screen Live Activity, Next Up widget, and Mac menu bar panel" width="980">
  </picture>
</p>

## Coming next

None of this has started, and there are no dates. See the [roadmap](docs/roadmap.md).

- **Optional sign-in** with Apple or Google, and sync through our own backend on AWS. Without signing in, the app keeps working on one device.
- **MCP**, an open standard, so external tools can read and plan your tasks.
- **AI time estimates** learned from your own history. They ship only if evals show they beat today's simple estimate.
- **App Store** release.

## Availability

Next is in private testing on TestFlight. Requires iOS 27, iPadOS 27 or macOS 26.
English and Simplified Chinese.

## Under the hood

SwiftUI, Swift Package shared by iPhone and Mac, CloudKit sync, EventKit, HealthKit, WidgetKit and ActivityKit. A planned AWS backend will hold the data of signed-in people, replace iCloud sync for them, and run MCP and the AI estimates. None of it exists yet. See [Architecture](docs/architecture.md) and [Design System](docs/design-system.md).

Building, testing and contributing: [docs/development.md](docs/development.md).
