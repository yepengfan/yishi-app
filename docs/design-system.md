# Design System & Visual Constitution

This document is the authoritative visual and interaction specification for **一事** (`yepengfan/yishi-app`) across iOS/iPadOS 27+ and macOS 26+. Its purpose is to keep the product calm, unmistakable, and free from aesthetic or structural drift over long-term development.

## App Icon

The iOS and macOS host shares the `AppIcon.icon` Icon Composer bundle. Its
`▶ 一` mark uses two SVG layers over a vertical sRGB background gradient.
The artwork is matte, with the platform's default edge highlight.

On a 100 × 100 design grid scaled to 1024 × 1024:

- The right-pointing triangle connects (26.5, 44.25), (36.5, 50), and
  (26.5, 55.75). The fill and 2.4-unit stroke match, with round joins.
- The line runs from (43.5, 50) to (73.5, 50) with a 3.4-unit stroke and round caps.

| Appearance | Background, top to bottom | Triangle | Production line | Dev line |
| --- | --- | --- | --- | --- |
| Light | `#F4F1EC` to `#E6E0D7` | `#2A2A2C` | `#B7791F` | `#34507A` |
| Dark | `#2B2B2E` to `#161618` | `#ECE8E1` | `#E0A84A` | `#8FA9CF` |

The system derives the tinted and clear colors. Both shapes use its light
foreground role in the monochrome appearance to stay legible at Home Screen
size. `AppIconDev.icon` uses the same composition and selects the ink-blue line
for the side-by-side 一事 Dev build.

## 1. Pure Apple-Native SwiftUI First

Build exclusively with official Apple-native iOS/iPadOS 27+ and macOS 26+ SwiftUI primitives so the app inherits platform ergonomics, Dynamic Type, Light/Dark adaptation, Liquid Glass optics, and accessibility for free:

| Surface / Pattern | Required Native Primitive | Current Implementation |
| --- | --- | --- |
| Zero-modal scrollable focus ribbon | Native `GlassEffectContainer`, `.glassEffect(.regular.interactive(), in: Capsule())`, `GeometryReader`, inertial `ScrollView(.horizontal)` with `.scrollEdgeEffectStyle(.soft, for: .horizontal)`, native `.sheet` | `CalendarFocusRibbonView`, `CalendarFilterSheet` |
| Rotating Focus dial | `Canvas` + `.rotationEffect` + `TimelineView(.animation)` + `DragGesture` + `.accessibilityAdjustableAction` | `FocusDialView`, `FocusDialArtwork` |
| Focus action controls | `GlassEffectContainer` + `.buttonStyle(.glassProminent)` / `.buttonStyle(.glass)` + `.buttonBorderShape(.circle)` | `FocusScreenView`, `CalendarFocusRibbonView` |
| Focus effort details | Native `Button` + `.buttonStyle(.glass)` + `.buttonBorderShape(.capsule)` + `.popover` | `FocusScreenView` |
| Primary navigation (iOS) | Native Liquid Glass `TabView` with Tasks, Queue, and Settings tabs | `YishiRootView` |
| Primary navigation (macOS) | Native `NavigationSplitView` with one native sidebar list, a pinned Settings row, and a `CommandGroup` for Command-comma | `MacSidebarNavigation` |
| Settings | One grouped `Form` with no second level: `Label`, `Stepper`, `Toggle`, and `DatePicker`. iPhone chooses the end behavior in a `Menu` with an inline `Picker`. macOS adds a numeric `TextField` and a radio-group `Picker` | `SettingsRootView` |
| Settings pictures | Display-only `RoundedRectangle` parts in a `Capsule`, with an SF Symbol moon | `FocusRoundRow`, `SleepDayPicture` |
| Menu bar quick actions (macOS) | Window-style `MenuBarExtra` with system panel material, native `Button` controls and SF Symbols | `YishiMenuBarViews` |
| Task timer presentation | iOS `.fullScreenCover` with a `DragGesture` on the top row, macOS split view detail | `YishiRootView`, `FocusScreenView` |
| Collapsed timer | iPhone and iPad: one native `Button` filling `.tabViewBottomAccessory`. Mac: a native `Button` with `.buttonStyle(.glass)` and `.buttonBorderShape(.capsule)` in the running row or card | `MiniTimerBar`, `TimerRowButton` |
| Quick add | `.sheet` with `NavigationStack`, `TextField`, `Menu` with an inline `Picker` in `.buttonStyle(.bordered)` capsules, `DatePicker`, and toolbar buttons | `QuickAddSheet` |
| Question before a timer switch | `.alert` | `TimerSwitchQuestion` |
| Radar that opens on iPhone | One `Animatable` view with `UnevenRoundedRectangle` tiles and `Circle` dots, a native `Button` for the row of words, and a `DragGesture` | `PlanningPhoneRadar`, `PlanningRadarOpening` |
| Main shortcuts (macOS) | `CommandGroup` with Command-N, Command-1, Command-2, and Command-3, and `.keyboardShortcut(.space)` on the timer button | `YishiNavigationCommands`, `FocusScreenView` |
| 2D Quadrant Slack Radar & Next List | Native `GeometryReader` + `Circle`/`RoundedRectangle` shapes + `ScrollViewReader` | `PlanningRadarView`, `PlanningRadarPlot`, `PlanningScreenView`, `PlanningQueueCandidateViews` |
| Budgeted queues | Native `List` + `Section` + `.sheet` (`Form` / `List` + `.onMove` / `.swipeActions`) | `QueueScreenView`, `QueueCardViews`, `QueueDetailSheet`, `CreateQueueSheet` |
| Pickers, summaries, quick capture | Native `Menu`, `.popover`, `.sheet`, `Form`, `List`, `ContentUnavailableView` | `FocusScreenView`, `NewTaskSheet`, `PlanningScreenView`, `QueueScreenView` |
| Unsaved changes | Native `.alert` for every way out inside the app, also for pulling a sheet down (`interactiveDismissDisabled` and `UIAdaptivePresentationControllerDelegate`). `.dismissalConfirmationDialog` for closing the window or quitting on Mac | `LeaveEditorQuestion`, `UnsavedChanges` |
| Data messages, sync state | One row with a `.bordered` capsule `Button` above the Tasks `List`, `LabeledContent` in the Settings `Form` | `DataNoticeRow`, `SyncSettingsSection` |
| Nested steps | iOS: `NavigationStack(path:)` + `navigationDestination(for:)`, and rows are `NavigationLink(value:)`. macOS: the inspector swaps step pages in place with `.transition(.push(from:))` and a `Button` back control on Command-[, because a stack inside `.inspector` pushes over the whole detail column. macOS rows open on double-click or Return, and `onKeyPress` handles Tab and Shift-Tab. Both use `Form`, `Toggle`, `TextField`, `.onMove`, `.onDelete`, `.alert` | `StepEditorNavigation`, `StepDetailPage`, `TaskStepsSection` |
| Replay Day | `ToolbarItem`, `.navigationDestination(item:)` with the system back button, `Button` with `.glassProminent`, `.keyboardShortcut`, `TimelineView`, `ContentUnavailableView`. The 3D room (`RealityView`) and the segmented timeline have no system counterpart and were approved by the owner | `DayReplayScreen`, `DayReplayTimeline`, `YishiReplayRoom` |
| Sleep times | `Form` section with a picture of the day and two time-only `DatePicker`s | `SleepSettingsSection` |
| Iconography | Apple SF Symbols only | All `YishiUI` views |

Hard constraints:

- **Zero custom `Canvas` or hand-rolled chrome**: do not introduce `Canvas`, custom glass/blur shaders, bespoke floating tab bars, custom segmented controls, or custom button press animations unless explicitly approved in a design review by the owner.
- **No cross-platform visual lowest-common-denominator**: adopt native iOS patterns (`TabView`, `.swipeActions`, `.navigationBarTitleDisplayMode(.inline)`) and native macOS patterns (`.windowToolbarStyle(.unified)`, `.toolbar`, `MenuBarExtra`, `.onContinuousHover`) cleanly under `#if os(iOS)` / `#if os(macOS)`.
- **Schedule return to today**. Choosing Schedule while it is showing returns to today around now, also when today is shown but scrolled away: the Schedule tab on iPhone and iPad, the Schedule sidebar row on Mac. While a session is running, a scroll down shrinks the iPhone tab bar beside the mini timer; then the system spends the first tap on showing the tabs, and the next tap returns. Choosing Schedule again on the replay page closes the replay too. Opening Schedule from another page keeps the day and hours. The View menu Today command (Command-T) and Schedule links return the same way, immediately and without animation. Schedule has no Today button: iPhone keeps the title centered on every day with Time by Task at the trailing edge, and Mac shows the previous and next arrows as one native glass group with the title and date immediately after it. On a day that has ended, Replay Day stands alone at the top left on iPhone and iPad, and left of Show Breakdown on Mac.
- **Schedule timeline position**. The page first opens around now on today, or at the first block on another day. Changing the day by swipe, the day arrows and their shortcuts, or Go to Date keeps the same hours on screen, including a change back onto today. Choosing Schedule again, Command-T and Schedule links show the hours around now. Returning to the page from another page or a sheet keeps the hours where they were left.
- **Replay page at accessibility text sizes**. The label keeps two lines so playback does not move the page. When the text leaves the room under 200 points, the page scrolls and the room keeps 200 points, as Planning does.

## 2. Graphic-First, Minimize Text Interference

The Focus screen is a quiet execution surface, not a dashboard.

- **Single user-text budget on the Focus screen**: keep ONLY the active task title (preceded by a clean `○` completion check circle, with no redundant `⌄⌃` task-picker menu) as user text on the primary Focus view, alongside the dial numerals, one info line, and ribbon hour ticks and meeting titles.
- **No redundant status words**: never render state banners or text labels such as `READY`, `FOCUSING`, `PAUSED`, `OVERRUN`, or `BREAK` on the Focus canvas. Phase is communicated visually through dial geometry, color tokens, and SF Symbol controls, and exposed to VoiceOver via `.accessibilityLabel` and `.accessibilityValue`. When the break ends, the dial caption says Break over for ten minutes. Then the timer ends by itself and the list is normal again. The rule lives in `PomodoroEngine.timerProjection`, so the app, menu bar, widgets, and Live Activity agree.
- **No text-heavy action buttons & seamless Focus-to-Planning return loop**: primary Focus controls are pure SF Symbol circular glass buttons (`play.fill`, `pause.fill`, `stop.fill`, `cup.and.saucer`, `forward.end`).
  - Tapping the check circle (`○`) left of the task title completes the current task directly (finishing any active session first), moves the next task to the first place, and switches back to the Planning tab.
  - Tapping the stop square (`stop.fill` / `■`) ends the current Pomodoro session and persists its elapsed duration without completing the task, returning directly to the Planning tab with that just-focused task highlighted.
- **Long titles**. The timer page shows the task title on up to three lines, with the check circle beside the first line. The dial keeps its size and place while there is room below it.
- **Switching timers**. While a timer runs or is paused, Play on another task or queue item asks whether to switch and says how many minutes will be recorded. End and Start records the current block and starts the other timer at once, with the length the dial would have shown. Without a running timer, and during a break, Play opens the dial.
- **Space on Mac**. Space starts, pauses, and continues the timer on the timer page.
- **No `+` prefix on flow overrun digits**: display elapsed overrun time as clean `MM:SS` on Focus. Compact and Live Activity readouts use `H:MM:SS` after an hour.

## 2.5 Scrollable Liquid Glass Ribbon, Frameless Ghost Block, and Rotating Dial

The Focus screen integrates offline Apple Calendar (`EventKit`, reading Apple iCloud and system-synced Google/Exchange/CalDAV calendars) without modal expand/collapse states or background dimming:

- **Zero-Modal Native Liquid Glass Ribbon (harmonized with bottom `TabView`)**:
  - One persistent, directly scrollable native Liquid Glass capsule (`height: 46pt`, `.glassEffect(.regular.interactive(), in: Capsule())`). The calendar and Return to Now controls use circular `.buttonStyle(.glass)` with shared `.glassEffectID`s inside their own `GlassEffectContainer`. The ribbon gap exceeds the container spacing.
  - Backed by native inertial `ScrollView(.horizontal, showsIndicators: false)` with `.scrollEdgeEffectStyle(.soft, for: .horizontal)` at a comfortable `~4.4h` viewport scale (`Now` anchored at 30% from the leading edge) spanning `06:00` - `24:00` (expanding earlier if sessions/events precede `06:00`). Zero custom edge vignettes, blur wings, or hand-rolled glass gradients.
  - Responds to horizontal fling/scroll on the first millimeter of touch (and macOS trackpad/wheel scroll), single-tap to inspect a timestamp, and double-tap, double-click, the native return button or ⌘T to smoothly return to `Now`. The dial keeps a fixed vertical position during ribbon interactions.
- **Unified Borderless Track Grammar - Frameless Ghost Block (Option A)**:
  - **Zero bordered selection boxes or loupe frames** on the timeline strip.
  - Completed Pomodoros (left of `Now`): solid Matte Terracotta (`YishiPalette.focus`); interrupted sessions in subtle muted neutral.
  - Busy calendar events: subtle diagonal-hatched Cool Slate Blue blocks (`YishiPalette.calendarBusyFill` / `calendarBusyHatch` / `calendarBusyStroke`). Meeting titles sit above the ghost fill, conflict hatch and Now marker line. The ribbon keys each event by its calendar, source identifier, and occurrence start so recurring events render separately.
  - Timed calendar events marked free use a thin neutral dashed outline with the title above the track layers. VoiceOver identifies them as free. These events leave focus conflicts, conflict hatching, dial arcs, snap targets, and available focus time unchanged. The ribbon omits all-day, declined, and canceled events, along with events from hidden calendars.
  - **Planned / preview Pomodoro interval**: a **borderless**, translucent soft-filled ghost block (`YishiPalette.ghostFreeFill` when clear, `YishiPalette.ghostConflictFill` when colliding, `YishiPalette.caliperNeutralFill` when inspecting past) extending rightward from the inspection anchor for the active Pomodoro duration, with subtle Matte Terracotta diagonal hatching (`YishiPalette.conflictOverlapHatch`) rendered strictly on the exact overlap slice(s) intersecting busy events.
- **Now marker and return button**. A small accent dot marks the real Now, with a faint full-height guide behind the track when inspecting more than 180 seconds away. When scrolling and pointer glide settle, the native Return to Now circle splits from the calendar button. The ribbon narrows while the time scale and inspected timestamp stay fixed. At Now, the two glass circles merge and the ribbon expands.
- **Dial face**. Owner-approved SwiftUI `Canvas` content on the system background draws 60 ticks, major numbers every five minutes, and a fixed pointer at 12 o'clock. A terracotta annular band spans from zero to the pointer with a 3-point edge. The angle for a face value is `(value - remainingMinutes) * 6°`. The face rotates clockwise as the timer counts down on `TimelineView(.animation)`. The center holds a tabular `MM:SS` readout and a one-line caption.
- **Meeting arcs**. Draw slate hatching outside the ticks for busy intervals in the next 60 minutes. Before starting, the hour starts at the inspected time, and the arcs stay fixed while turning the dial. A meeting at offset `t` from the actual start begins at face value `plannedMinutes - t`. Rotate and clip the arcs using wall time so calendar times stay aligned with the pointer through pauses.
- **Duration**. A `DragGesture` turns the face and resizes the ribbon ghost block in real time, between 1 and 60 whole minutes. The dial locks when a session starts, including when paused. An AppKit scroll-wheel listener supports macOS trackpad and mouse input. Arrow keys and VoiceOver adjustment step by one minute. The duration is set directly on the dial.
- **Snap feedback**. Pointer and scroll adjustments align to the nearest meeting start or end within 1.2 minutes. For a fractional boundary, a start snaps down to the preceding whole minute and an end snaps up to the following whole minute. Use `.sensoryFeedback(.alignment)` on iOS and `NSHapticFeedbackManager` alignment feedback on macOS.
- **Dial info line**. Before starting, show `撞会 · <title>` in terracotta for the meeting with the largest overlap. A window straddling Now uses its full range. A clear or fully elapsed window away from Now shows its range in secondary text. Leave the line empty for a clear window at Now. During a session, show the current meeting as `<title> 进行中` or the next meeting before the planned end as `N 分钟后 <title>`.
- **Shorten to fit**. When the planned timer meets a meeting that starts later, a small terracotta button below the info line offers `缩短到 N 分钟`. N is the whole minutes before the first meeting in the way, which can be an earlier one than the red line names. A press sets the dial to N. Without a press, Play keeps the planned length. The button is hidden while a meeting is already running, when less than one minute is left, and after the timer starts. Its text grows up to the `xxLarge` size, because the room inside the ticks is fixed, and a long press shows it in the system's large content viewer.
- **Settings on one page**. Rows have a terracotta symbol, a short name, and a native control. Values are grey. A footer appears only when it says something the row does not: where sleep times are used, that equal times leave sleep out, and how to allow Health access after it was denied.
- **Settings pictures**. The round shows focus in `focus` and the break in `overrun`, in proportion to the minutes. With Keep Counting, the second part fades out because overtime has no planned end. The day runs from noon to noon, so a night stays in one piece, with ticks every six hours in the system's 12-hour or 24-hour style. Both pictures are display only and hidden from accessibility because the rows below say the same. They mirror in right-to-left layouts, and Reduce Motion turns off their animation. The hour ticks stop growing at the largest standard text size.
- **Schedule column headings**. 日历 and 计时 appear once each, as the heading of their column in the day, with the day's total and its bar on the same heading. The totals use the narrow units of the system (`6h 30m`), and VoiceOver reads full words. At large text sizes and on narrow screens the total moves below the name, and both headings use the same, largest text size that fits. That choice reserves room for `9h 59m` and never depends on the numbers of the day, so every day has the same heading height and changing the day does not move the timeline. A total from ten hours on, or the word Unavailable, shrinks a little where it does not fit. A future day has no timed total, so its 计时 heading shows only the name.
- **Schedule blocks**. A block shows its time range below the title when both lines fit whole at the current text size.
- **Lightweight Calendar Filter Sheet**. A native `.sheet` with a `NavigationStack`, a confirmation toolbar button, and grouped account `Toggle`s that persist `hiddenCalendarIDs`. Permission and System Settings actions use `.glassProminent`.

## 3. Flow Overrun Visual Contract

At zero, the default timer logs the planned focus duration and starts the configured break.
When the user chooses Keep counting, focus continues uninterrupted into flow overrun.

- **Focus dial**. Keep turning past zero. Draw a slate annular band from the fixed pointer clockwise to zero, up to one full circle. Negative tick values show their absolute values in slate. Display elapsed overrun as slate `MM:SS` and show `超时` below it.
- **Timer accent**. The dial sector and pointer, primary play or pause control, timeline Now marker, and compact timer use terracotta for idle and focus and slate for break, break over, and overrun. Animate accent changes over 0.5 seconds.
- **Compact timer ring**. The iPhone and iPad tab bar accessory and the Mac menu bar timer panel use a native SwiftUI circular capacity gauge. Focus and break empty as their remaining time decreases. The slate overrun arc fills over one planned focus duration. Pausing freezes and dims the ring. The empty slate ring breathes after a break with Reduce Motion off. VoiceOver reads the remaining time and includes elapsed overtime when applicable.
- **Live Activity**. The Lock Screen and Dynamic Island continue to use their single ring with system-driven countdown updates.
- **Overrun actions** (pure SF Symbols inside `GlassEffectContainer`):
  - `cup.and.saucer` (`.glassProminent`, tinted `YishiPalette.overrun`): log session as completed and start a break of the configured length.
  - `play.fill` (`.glass`): log session as completed and immediately begin the next focus block.
  - `stop.fill` (`.glass`): log session as completed and return to Planning.
  - The circle beside the title completes the task. No button here does it a second time.
- **Forgotten timer**. From 60 minutes past the plan, every action in the app that ends the session first asks `这次记多少时间？`: the planned length, all of it, a chosen end time, or Cancel. The numbers stay as they were when the question opened. Away from the timer the message starts with the name of the running task. It replaces the question about switching timers. A task completed in a widget opens the app for it. The view in front asks, so an open sheet and what was typed in it stay. The menu bar panel drops an open question when it closes. Mark Complete in a reminder does not ask and records all of the time. The iPhone and iPad use an alert, which takes its color from a tint around it so that the main button keeps white text. The Mac uses a confirmation dialog, because a Mac alert leaves out the fourth button.
- **Recorded session**. A press on a session in Schedule opens its details, a sheet on iPhone and iPad and a popover on Mac. Only the end can change, from one minute after the start to the next session or now. The day behind it follows at once, and the change is saved when the details close, when the app goes to the background, and when the Mac app quits. The running session has no controls there.

## 4. Effort Pips & Quiet Overridable AI

- **Effort pips**: represent task progress graphically in the Focus capsule, task rows, Mac inspector, and Live Activity.
  - Order: finished blocks, completed and interrupted, in the order they happened, then the active block, then the remaining estimate. `EffortPip` in `YishiCore` holds this rule for every place that shows the dots.
  - Completed block: a solid circle in `YishiPalette.focus` in the Focus capsule, task rows, and the inspector.
  - Interrupted block: each recorded interruption of at least one minute gets a terracotta outlined circle. Its sector fills clockwise from 12 o'clock for the fraction of a standard 25-minute block, capped at 99.9%.
  - Active block: an outlined circle in the timer accent, with a sector filled by elapsed active time divided by the planned block duration. The fill freezes on pause and caps at one full circle in overrun.
  - Remaining estimate: dashed circles, with one slot deducted for each displayed block. Interrupted and remaining circles use the same outline weight.
  - A task row shows its time until the task was started once, and only the dots after that. Time or dots stand on the same line as the due time.
  - Cap visible inline pips (10 on Focus screen, 8 in task rows) with an `ellipsis` symbol when exceeded. The first dots in the order stay visible.
- **Running task placement**. Keep the task in its list and show In progress on its row. On iPhone and iPad, the native tab bar accessory shows the ring and countdown, and its ring fits both expanded and inline placement. On Mac, the card or row shows the countdown in a glass capsule as tall as the play buttons and in line with their trailing edge, and the menu bar still shows the system timer.
- **Only the countdown while running**. The running row, card, and tab bar accessory have no pause or stop button. Pressing the countdown, or anywhere on the accessory, opens the timer page, where the person pauses or stops. While paused, the row's mark reads Paused, the ring dims, and VoiceOver says Paused before the time. The paused countdown is drawn at 75 percent opacity in light and at full strength in dark, because terracotta digits on dark glass measured as low as 2.8:1 before any dimming. The Mac capsule reserves the width of an hour-long readout, so the row keeps its layout when the timer pauses, resumes, or passes an hour. The Mac menu bar card keeps its own pause and stop buttons.
- **Native detail popover**: tapping the pips opens a native `.popover` showing actual minutes, session count, and estimate details (`P50` / `P80` and concise rationale once Phase 4 AI estimation lands) with a direct one-tap user override.
- **Quiet, overridable AI aesthetic**:
  - **No purple/magenta AI gradients, no sparkle icons (`sparkles`), no pulsing glow halos, and no conversational assistant chrome**.
  - AI estimates render as calm secondary tabular figures and plain, short prose rationale.
  - User overrides always win (`active_estimate = user_override_minutes ?? p80 ?? p50 ?? default`) and remain clearly reversible.

## 5. Label-Free 2D Quadrant Slack Radar & Anti-Slip List

The Planning ("规划") screen replaces cluttered quadrant boxes and manual urgency switches with a calm, label-free 2D radar paired with an independently scrollable prioritized task list:

- **Without an open task**: the radar and the header of the list wait for a task. Tasks shows only 还没有任务 (No tasks yet) and 新建任务, on a Mac over the whole width. When every task is completed, it says 任务都做完了 (All done) in the same style. Queue suggestions, Completed and the undo pill stay below. The radar appears with the first task and leaves with the last one.
- **100% label-free dots at rest**: every active task renders as a clean circle on both iOS and macOS with zero resting text labels. The first task uses Matte Terracotta (`YishiPalette.quadrantQ1Accent`) with a subtle halo regardless of quadrant; other dots match their quadrant's Palette A semantic accent (Q1 Terracotta, Q2 Muted Sage Green, Q3 Warm Sand Amber, Q4 Neutral Mist Gray).
- **Palette A 4-quadrant semantic tiles**: all four quadrants render as crisp `cornerRadius: 11` rounded tiles separated by a 3pt breathing gap around the horizontal midline and 37% vertical dashed guard line, with 重要 (Important) and 普通 (Normal) as micro-labels in the left corners at ~68% opacity. Q1 to Q4 name the quadrants in code and in this document, never on the Tasks page. 紧急 and 从容 carry their number of tasks, below the plot on iPad and Mac and above it on iPhone. The page shows no text on how to use the radar; VoiceOver gives it as the hint of each dot.
- **Classic Covey + timeline orientation (`slackRightward`)**: X represents remaining slack growing rightward (Q1 top-left, Q2 top-right, Q3 bottom-left, Q4 bottom-right), with the dashed anti-slip guard line at 37% width so tasks visibly drift right-to-left as deadlines tighten.
- **One word for each state**: 紧急 (Urgent) and 从容 (On track) are the only words for the two sides of the guard line, and 已逾期 (Overdue) for a passed deadline. The list, radar, widgets, menu bar, Live Activity, VoiceOver, and notifications use the same words. `PlanningFormatting.urgencyLabel` holds the first two.
- **Menu bar panel**: the next task has the line of its row on Tasks (`TaskDueSubtitle`), so a task with a session shows only its dots and one without shows 约 N 分钟. An overdue time is terracotta there too. After a completion the panel shows the undo pill of Tasks above the footer. The completed row stays struck through in its place for a moment, and undo makes it normal at once.
- **One line on iPhone**: the radar starts as one line with 紧急 on the left and 从容 on the right. Its dots use the time axis of the full radar. Dots that would overlap become one ringed dot with their number, and urgent and on-track tasks never share a dot. A tap opens the full radar, and a tap on the row of 紧急 and 从容 closes it. That row and its chevron stay in place. The device remembers the choice. iPad and Mac always show the full radar.
- **One picture while it opens**: the line grows into the four tiles, first down out of the row of words and then to the full width, while a numbered dot parts into its dots. `PlanningRadarOpening` gives every place and size from one progress value, so a tap, a finger and a spring show the same steps. A vertical drag on the card moves it in both directions and settles by position and speed. The vertical drag on a dot still sets its importance. With Reduce Motion the radar changes at once. At accessibility text sizes the row of words stays on top and there is no drag.
- **Single-axis user control (Y-axis only)**: users never set urgency manually. Dragging any dot vertically adjusts `importanceScore` (`0.0...1.0`) while showing a locked vertical dashed guide line through the App-computed slack X-coordinate and live tier feedback (`核心重要` / `重要` / `普通`).
- **Bidirectional radar-list linkage**:
  - Tapping a dot highlights it, reveals a compact frosted `.regularMaterial` callout (title, then importance, time and deadline), and smoothly scrolls the prioritized list to that exact row (`ScrollViewReader`).
  - Tapping the callout reveals its highlighted row again. Tapping a different dot replaces the callout. Tapping the selected dot again closes it.
  - Place the callout within the plot in the first position that clears the dot hit areas, checking below, above, left, then right. If all positions are blocked, the callout hides the covered dots and a tap on or outside it dismisses it.
  - At accessibility text sizes, increase the plot height to keep room for the selected dot and the full callout. The iPhone and iPad radar scrolls with the list at these sizes, so selecting a task outside Later keeps the radar and callout in place.
  - Tapping empty radar space (or the subtle `回到 Next` pill) clears selection and scrolls smoothly back to the first task.
  - Tapping elsewhere on the Planning page, scrolling the list by hand, or pressing Escape on Mac dismisses the callout and clears the selection in place.
  - Tapping a task row opens its details. Tapping Play binds and launches Focus immediately.
- **One list of tasks**: only the first task is a card of its own, with a terracotta border. The other tasks of a group share one card with native `Divider` separators. No row says its place in the order or its quadrant; VoiceOver reads importance and urgency as the value of the row.
- **Zero extra filter chrome**: do not add time-window chips (`25m / 1h / 2h+`) or Q1-Q4 filter pills to the Planning header.
- **Today order**: the Today header appears above due-today and overdue tasks, with the first task on its own card. On iPhone, touch and hold a Today row to lift it in place with the native list reorder: the other Today rows slide apart to open a slot, the drag stays inside Today, and the row has no context menu competing with the lift. On Mac, drag the row directly with the mouse. Newly eligible tasks append in automatic order after a manual move. A native `Restore automatic order` button appears while the manual order is active, and a new local day starts in automatic order. Undated tasks follow Today. When Today is empty, the Priority order header and automatic hero remain available. The Up Next widget uses the same Today count and manual order.
- **Quadrant widget**: the medium and large tasks widget shows the four tiles of the radar with their tasks. It uses the words of the Tasks page: no Q1 to Q4 and no numbers in the tiles, and one line below them says 紧急 N and 从容 N, with the counts and colors of the line below the radar. The large size writes 重要 and 普通 in the left tiles; the medium size leaves them out to keep the room for tasks. VoiceOver reads the importance and urgency of each tile.
- **Today widget**: a small, medium or large widget with today's completed focus sessions, focused time and a time strip. The strip covers 6:00 to 24:00 and starts at the hour of the earliest session when that is before 6:00. Each session is a `YishiPalette.focus` block with its overtime in `YishiPalette.overrun`, the running session is outlined, and a thin line marks now. The medium and large sizes list the open tasks of the Today group in Tasks order. Once today had tasks and all are done, a centered symbol, `All done` and one line that fits the time of day take the place of the list: `sun.max.fill` from 5:00, `cup.and.saucer.fill` from 12:00 and `sun.horizon.fill` from 17:00 in `YishiPalette.focus`, and `moon.stars.fill` from 21:00 in `YishiPalette.overrun`. While a timer runs or is paused, the line stays away, because it invites to rest. The circle and play button follow the Up Next rules, and a task with steps shows its step count beside the effort pips. The widget shows no countdown. The strip opens Schedule on today and a title opens its task.
- **Today widget on the Lock Screen** (iPhone and iPad): the rectangular shape shows the count with its unit, the short total time and the same time strip. The circle bends that strip into a 270-degree ring that opens at the bottom, with one bright segment per session, overtime at half strength, an outline for the running or paused session and a thin mark for now. It draws trimmed circles, because `Gauge` has no segments. The count is in the middle. The line above the clock shows the count and the time, and drops the time first when it is too narrow. All three open Schedule on today and have no countdown and no buttons.
- **Resume after a timer stops**. The most recently timed unfinished task moves first after an early stop or a finished focus block, once that visit has at least one minute of focus, also when it or other tasks are urgent, at risk or overdue. The other tasks keep their order after it. While a timer runs or is paused, the running task keeps its slot. Risk colors, quadrants and the radar position stay as computed. An undated resume task joins Today when that group exists and otherwise becomes Next under Priority order. The resume position expires at local midnight, and a manual Today order takes precedence.
- **Completed tasks have their own page**: completed tasks never appear as radar dots. The last row of Tasks is `已完成` with a trailing chevron, without a number, and is hidden while nothing was completed. It pushes a page with the system back button on iPhone and iPad. On Mac the page takes the whole content area, radar included, and has the app's own native toolbar back button, as the queue page does, because the system one leaves before the app can ask about unsaved changes. Going back leaves Tasks at the same scroll position with Later as it was. The page lists the newest first, grouped by the day of completion, and opens at the top. A row shows a Sage Green (`YishiPalette.quadrantQ2Accent`) `checkmark.circle.fill` that restores the task, the title without strikethrough, and the time of completion with the measured minutes when there are any. A click on the row opens the task detail. Search is the native `.searchable` over titles. Rows are lazy, and grouping reads the focus sessions once.
- **Undo a completion or a restore**: completing a task shows a frosted `.regularMaterial` pill (`已完成「...」· 撤销`) with a Matte Terracotta capsule action for exactly 3.5 seconds of wall-clock time. Restoring a task on the Completed page shows the same pill with `已恢复「...」`, and its undo returns the task to the state before.
- **Quick add**. The + button, and Command-N on Mac, opens a small sheet with the focus in the title. Native menus set the date, importance, and estimate, and a choice that differs from the default is tinted. After a title is typed, one line says where the list will show the task, computed by the rules of the list. Return adds the task. The new row scrolls into view, Later opens for it when needed, and the row is highlighted for a moment. More continues in the full form in the same sheet with everything entered so far.
- **Move or delete from the row**: a swipe to the left on iPhone and iPad offers `明天` and `删除`, and `今天` in place of `明天` for a row under Later. A full swipe does nothing, so nothing is deleted by accident. The context menu has the same two actions, on the Mac for every row. A move keeps the time, and gives a task without a date a whole day. For a repeating task both change only this occurrence, without a question. Both show the pill (`已改到明天「...」`, `已删除「...」`). The task of a running or paused timer offers neither. Deleting is system red (`YishiPalette.destructive`) in every swipe, because a swipe action otherwise takes the app's accent.
- **Undo a deletion**: deleting a task shows the same pill (`已删除「...」· 撤销`) in the same place for the same 3.5 seconds, and the task page still asks before it ends a repeating task. A queue shows the pill inside its own sheet on iPhone and its own page on Mac, for completing and deleting an item. Schedule shows it for a corrected session (`已改成 50 分钟`) and a deleted one (`已删除这次计时`). On Mac, Command-Z and Edit > Undo do the same while the pill shows, and inside a text field they undo typing first.
- **Leaving an editor**: a task form or queue item editor without changes closes at once. With changes it asks `要保存修改吗？` with `保存`, `放弃修改` and `继续编辑`, and then goes on to where the person wanted to go. Without a title only discarding and keeping on editing are offered. A new task uses its own add wording.
- **Discarding and deleting in a dialog**: iPhone uses the native destructive button. A Mac uses a plain button with Command-D, because macOS draws a destructive one in dark mode as red text on dark red, at a contrast below 2 to 1. Return never discards or deletes.
- **Data messages**: one quiet row above the tasks, only for a real problem: a failed save, a data file that was not read in full, or stopped sync. It says what happened, that the data is still there, and what helps. A missing network shows only as a state in Settings.
- **Touch feedback**. On iPhone, a light system impact (`.sensoryFeedback(.impact(weight: .light))`) answers a press that completes a task or queue item, or starts or stops a timer. Undo of a restore completes the task again and gives it too. One press gives one tap. A change from sync, a widget, a Live Activity or the clock gives none, and a Mac gives none.
- **Mac sidebar numbers**. Tasks shows the number of today's tasks and nothing at zero. The other rows show no number.
- **Task details**. Title is required. The native `Form` provides optional importance, due date and time, reminder, and duration override. It appears in an iOS sheet or in the macOS inspector when editing a task.
- **Task reminder**. The title of the notification is the task. Its text says when the task is due, in words that are right on the day of delivery: `今天 11:00 截止`, `明天截止`, `1月3日 11:00 截止`. The actions are Start Timer, `10 分钟后再提醒` and Mark Complete, and only Start Timer opens the app. The second reminder has the same text and actions. It does not come when the task is completed or deleted, or when its date or reminder changes. Reminders of several tasks at the same minute stay one notification without actions, also when one of them was postponed.

## 5.5 Budgeted Queues ("队列") & Quiet Soft Candidates

The Queue ("队列") tab governs ongoing recurring themes (reading, papers, listening, courses, music, fitness) with optional daily or weekly time budgets:

- **This week on one line**: the top of the Queue page shows `本周`, the focus time and the goal of all queues with a time budget (a daily budget counts seven times), and one progress bar. It has no card, and is hidden while no queue has a budget.
- **One order by name**: queues are sorted by first letter, for Chinese names by the pinyin initial, so both languages share one order. The page is one continuous list on every device, without letter headers or an index rail.
- **A card keeps three things**: the line with the name, its progress and a chevron (`今天 0 / 25分钟`, `本周 1小时15分钟 / 3小时`), one progress bar, and the first item with its circle and play button. The line with the name opens the queue. The goal, the conversion to a week, the time of the item and the number of further items are only in the queue itself. A queue that met its budget shows `✓ 今日达标` or `✓ 本周达标` instead of the bar, and a queue without a budget shows its focus time of this week. Finishing a focus block adds time to the item and the budget and does not complete the item. Completing the item brings the next one, with 3.5 seconds to undo.
- **Full Queue Detail Sheet (`QueueDetailSheet`)**: accessible from every Queue card AND directly from every soft candidate card on the Planning tab, providing the progress of the period, one-line quick-add (`输入标题回车入队`), the full ordered list without place numbers and with native `.onMove` reorder and swipe-to-delete, and collapsible completed history. An open item has the same grey `TaskCompletionCircle` as the card and the task list. The segmented `每周 / 每日 / 无` picker and the target stepper are in 队列设置, a sheet in the more menu on iPhone, iPad and Mac. Its first section has the name and the color, with the same rows as New Queue. A color applies at once, like the budget. The name is saved with Return, with Done and when the sheet closes, never on a key press, and an empty name keeps the old one. A running timer of the queue goes on.
- **Pure Planning Radar + Quiet Soft Candidates**: queue items stay outside the 2D 4-Quadrant Radar. Planning shows up to two queue heads below active tasks, respecting `DayTimelineEngine` free time when calendar access is granted. Unmet budgeted queues keep their existing priority. Queues without budgets fill spare slots in creation order. Each suggestion offers 1-tap Focus launch (`▶`) and opens the queue from its name.
- **Focus Tab Queue Binding**: launching Focus from a queue head item switches to the Focus tab, renders a calm queue accent pill alongside the head item title (keeping the Focus surface graphic-first and free of status words), logs real Pomodoro duration to the item and any enabled cycle budget, and returns cleanly without auto-completing the item.

## 6. Palette D Semantic Tokens (`YishiPalette`)

All custom brand colors are centralized in `apple/Sources/YishiUI/YishiPalette.swift` (with `apple/YishiAppHost/Assets.xcassets/AccentColor.colorset` mirroring `focus`). Direct color literals and raw SwiftUI/UIKit/AppKit palette colors are forbidden outside `YishiPalette.swift` and enforced by CI (`scripts/check-architecture.py`).

### Chroma Budget (<= 5%)

At least 95% of any screen stays in neutral Apple system surfaces and semantic grayscale ink. Accent color is reserved strictly for active focus state, live time markers, and the single primary action.

| Token | Light Mode | Dark Mode | Name & Usage |
| --- | --- | --- | --- |
| `YishiPalette.focus` | `#9E4B39` | `#C96F5B` | **Matte Terracotta** - remaining-time band, active 6h ribbon segment, "Now" `RuleMark`, active effort pip, `.glassProminent` primary button tint, app `.tint` |
| `YishiPalette.focusTrack` | `#9E4B39` @ 14% | `#C96F5B` @ 18% | **Terracotta Track** - subtle timer track |
| `YishiPalette.overrun` | `#4B5F75` | `#7D97B3` | **Cool Slate Blue** - clockwise second-lap flow overrun arc overlaid on `focus` |
| `YishiPalette.calendarBusyFill` / `calendarBusyStroke` / `calendarBusyHatch` / `calendarBusyInk` | `#4B5F75` @ 14%/36%/16% / `#384A5E` | `#7D97B3` @ 22%/46%/22% / `#B4CAE0` | **Calendar Busy Slate** - diagonal-hatched busy calendar blocks and short meeting labels on the focus ribbon |
| `YishiPalette.freeSlotFill` / `freeSlotStroke` | `#3B7A57` @ 10% / 46% | `#63B088` @ 15% / 54% | **Free Focus Sage** - dashed future free focus slots and `.free` Pomodoro caliper wash |
| `YishiPalette.ghostFreeFill` / `ghostConflictFill` | `#3B7A57` @ 20% / `#9E4B39` @ 20% | `#63B088` @ 26% / `#C96F5B` @ 26% | **Frameless Ghost Pomodoro (Option A)** - borderless translucent soft fill for clear (sage) and colliding (terracotta) focus intervals |
| `YishiPalette.conflictOverlapHatch` | `#9E4B39` @ 30% | `#C96F5B` @ 36% | **Conflict Overlap Slice** - subtle diagonal hatching rendered strictly on exact overlap slices |
| `YishiPalette.conflictFill` / `caliperNeutralFill` | `#9E4B39` @ 15% / `#8E8E93` @ 14% | `#C96F5B` @ 24% / `#8E8E93` @ 22% | **Readout & Past Ghost Washes** - conflict readout chip wash and neutral past-time ghost wash |
| `YishiPalette.quadrantQ1Fill` / `quadrantQ1Accent` | `#9E4B39` @ 13% / `#9E4B39` | `#C96F5B` @ 22% / `#C96F5B` | **Q1 Matte Terracotta (Palette A)** - top-left urgent tile wash, first task dot & halo, urgent count |
| `YishiPalette.quadrantQ2Fill` / `quadrantQ2Accent` | `#3B7A57` @ 11% / `#3B7A57` | `#5FA882` @ 18% / `#63B088` | **Q2 Muted Sage Green (Palette A)** - top-right calm healthy tile wash, Q2 dots, on-track count |
| `YishiPalette.quadrantQ3Fill` / `quadrantQ3Accent` | `#B5843B` @ 11% / `#B5843B` | `#D9AA62` @ 15% / `#D9AA62` | **Q3 Warm Sand Amber (Palette A)** - bottom-left urgent chore tile wash, Q3 dots |
| `YishiPalette.quadrantQ4Fill` / `quadrantQ4Accent` | `#8E8E93` @ 8% / `#9A9AA0` | `#787880` @ 12% / `#63636A` | **Q4 Neutral Mist Gray (Palette A)** - bottom-right quiet background tile wash, Q4 dots |

### Neutral & Break Semantics

- **Completed ribbon blocks**: `Color.primary` at restrained opacity (`0.68` resting, `0.88` hovered).
- **Interrupted ribbon blocks**: `Color.secondary` at subtle opacity (`0.28` resting, `0.45` hovered).
- **Break dial**: `.secondary` band and pointer.
- **Surfaces**: Apple system semantic backgrounds and Liquid Glass materials only; never hardcode pure black/white card fills that break Light/Dark mode parity.

### Typography & Tabular Numerals

- **Typeface**: Apple system SF Pro (`design: .default`) using semantic Dynamic Type text styles (`.title3`, `.headline`, `.body`, `.subheadline`, `.footnote`, `.caption`, `.caption2`).
- **Hero timer digits**: light weight SF Pro (`56pt` for `MM:SS`, `44pt` for `H:MM:SS`) with `.contentTransition(.numericText())`.
- **Mandatory `.monospacedDigit()`**: every timer display, duration readout, minute counter, and chart axis tick MUST apply `.monospacedDigit()` so live ticks never cause horizontal layout jitter.

## 7. PR Design Review Checklist

Both human reviewers and automated Claude Review verify every UI change against this checklist:

- [ ] **Apple-native only**: Uses official iOS/iPadOS 27+ / macOS 26+ SwiftUI components (`Swift Charts`, `Circle.trim`, `GlassEffectContainer`, native `TabView` / `.toolbar` / `MenuBarExtra` / `Menu` / `.popover` / `.sheet`, SF Symbols); zero unapproved `Canvas` or custom chrome.
- [ ] **Graphic-first Focus screen**: Use the active task title, dial readout and caption, and ribbon labels. Use icon-only circular glass action buttons.
- [ ] **Overrun contract preserved**: Focus shows elapsed `MM:SS` with no `+` prefix and a slate band that sweeps clockwise from 12 o'clock, capped at one lap.
- [ ] **Effort pips & quiet AI**: Task effort uses SwiftUI shapes or SF Symbols with a native Focus `.popover`. Any AI estimate surface is calm, overridable, and free of purple gradients or `sparkles` icons.
- [ ] **Palette D & chroma discipline**: All brand colors reference `YishiPalette` (`focus`, `focusTrack`, `overrun`); zero hardcoded `Color(red:)`, `.orange`, `.blue`, `UIColor(`, or `NSColor(` outside `YishiPalette.swift`; chroma stays <= 5%.
- [ ] **Tabular numerals**: `.monospacedDigit()` is applied to every timer, duration, minute count, and time-axis label.
- [ ] **Light/Dark & Accessibility**: Semantic system surfaces work in both appearances; every icon-only button and chart/ring has clear `accessibilityLabel` and `accessibilityValue`.
