# Design System & Visual Constitution

This document is the authoritative visual and interaction specification for **Next - 一事** (`yepengfan/yishi-app`) across iOS 26+ and macOS 26+. Its purpose is to keep the product calm, unmistakable, and free from aesthetic or structural drift over long-term development.

## 1. Pure Apple-Native SwiftUI First

Build exclusively with official Apple-native iOS 26+ and macOS 26+ SwiftUI primitives so the app inherits platform ergonomics, Dynamic Type, Light/Dark adaptation, Liquid Glass optics, and accessibility for free:

| Surface / Pattern | Required Native Primitive | Current Implementation |
| --- | --- | --- |
| Calendar-aware morphing focus ribbon | Native `GlassEffectContainer`, `.glassEffect(.regular.interactive(), ...)`, `.glassEffectID` + `.glassEffectTransition`, `GeometryReader`, inertial `ScrollView(.horizontal)` with `.scrollEdgeEffectStyle(.soft, for: .horizontal)`, native `.sheet` | `CalendarFocusRibbonView`, `CalendarRibbonExpandedBar`, `CalendarRibbonReadoutCapsule`, `CalendarFilterSheet` |
| Circular focus & overrun ring | `TimelineView(.periodic)` + `Circle().trim(...)` | `AppleClockRingView` |
| Circular action controls | `GlassEffectContainer` + `.buttonStyle(.glassProminent)` / `.buttonStyle(.glass)` + `.buttonBorderShape(.circle)` | `FocusScreenView` |
| Primary navigation (iOS) | Native Liquid Glass `TabView` with `Tab(...)` | `YishiRootView` |
| Primary navigation (macOS) | Native `.toolbar` (`Picker` with `.segmented`) + `MenuBarExtra` | `YishiRootView`, `YishiMenuBarViews` |
| 2D Quadrant Slack Radar & Next List | Native `GeometryReader` + `Circle`/`RoundedRectangle` shapes + `ScrollViewReader` | `PlanningRadarView`, `PlanningScreenView` |
| Pickers, summaries, quick capture | Native `Menu`, `.popover`, `.sheet`, `Form`, `List`, `ContentUnavailableView` | `FocusScreenView`, `NewTaskSheet`, `PlanningScreenView` |
| Iconography | Apple SF Symbols only | All `YishiUI` views |

Hard constraints:

- **Zero custom `Canvas` or hand-rolled chrome**: do not introduce `Canvas`, custom glass/blur shaders, bespoke floating tab bars, custom segmented controls, or custom button press animations unless explicitly approved in a design review by the owner.
- **No cross-platform visual lowest-common-denominator**: adopt native iOS patterns (`TabView`, `.swipeActions`, `.navigationBarTitleDisplayMode(.inline)`) and native macOS patterns (`.windowToolbarStyle(.unified)`, `.toolbar`, `MenuBarExtra`, `.onContinuousHover`) cleanly under `#if os(iOS)` / `#if os(macOS)`.

## 2. Graphic-First, Minimize Text Interference

The Focus screen is a quiet execution surface, not a dashboard.

- **Single user-text budget on the Focus screen**: keep ONLY the active task title (preceded by a clean `○` completion check circle, with no redundant `⌄⌃` task-picker menu) as user text on the primary Focus view, alongside tabular timer numerals, minimal ribbon hour ticks, and the unobtrusive preset pill (`15m` / `25m` / `45m`) while in `.ready`.
- **No redundant status words**: never render state banners or text labels such as `READY`, `FOCUSING`, `PAUSED`, `OVERRUN`, or `BREAK` on the Focus canvas. Phase is communicated visually through ring geometry, color tokens, and SF Symbol controls, and exposed to VoiceOver via `.accessibilityLabel` and `.accessibilityValue`.
- **No text-heavy action buttons & seamless Focus-to-Planning return loop**: primary Focus controls are pure SF Symbol circular glass buttons (`play.fill`, `pause.fill`, `stop.fill`, `checkmark`, `cup.and.saucer`, `forward.end`).
  - Tapping the check circle (`○`) left of the task title completes the current task directly (finishing any active session first), advances `Next #1`, and switches back to the Planning tab.
  - Tapping the stop square (`stop.fill` / `■`) ends the current Pomodoro session and persists its elapsed duration without completing the task, returning directly to the Planning tab with that just-focused task highlighted.
- **No `+` prefix on flow overrun digits**: display elapsed overrun time as clean `MM:SS` (or `H:MM:SS` at >= 1 hour).

## 2.5 Calendar-Aware Morphing Liquid Glass Timeline Ribbon (Final v3 + Option A)

The Focus screen integrates offline Apple Calendar (`EventKit`, reading Apple iCloud and system-synced Google/Exchange/CalDAV calendars) into a single unified morphing ribbon:

- **Unified Native Liquid Glass family (harmonized with bottom `TabView`)**: the entire top ribbon family (idle 6-hour capsule, circular calendar button, expanded 3.5-hour magnifier ruler, and floating readout capsule) lives inside one native `GlassEffectContainer(spacing: 6)` (strictly below the `8pt` Band 3 readout gap and `10pt` idle button gap so sibling glass surfaces remain distinct at rest) using `@Namespace`, `.glassEffectID(..., in:)`, and `.glassEffectTransition(.matchedGeometry)` / `.materialize`. Zero custom gradients, vignettes, sheen overlays, blur wings, or hand-rolled drop shadows are allowed so top and bottom Liquid Glass surfaces share identical Apple refraction, specular rim, and Light/Dark adaptation.
- **Idle 6-hour minimalist Liquid Glass capsule (`36pt` + quiet hour labels)**: displays `~2h` past and `~4h` future around `Now` inside native `.glassEffect(.regular.interactive(), in: Capsule())` with completed/interrupted Pomodoro blocks, Cool Slate Blue diagonal-hatched busy calendar blocks, Muted Sage Green dashed future free slots, Matte Terracotta `Now` needle, an ultra-subtle ghost Pomodoro footprint at `Now`, and a trailing `36pt` native SF Symbol `calendar` button wrapped in `.glassEffect(.regular.interactive(), in: Circle())`.
- **Locked readout visibility ("仅拖动/冲突浮出")**: the floating readout capsule stays completely hidden at idle `Now` when `.free`. It surfaces automatically whenever the ribbon is expanded OR when the planned Pomodoro conflicts with an upcoming busy event (for example switching from `25m` to `45m` when a meeting starts in 35m).
- **Expanded 3.5-hour unified Liquid Glass magnifier ruler (`76pt`)**: touching, dragging, or tapping the idle capsule morphs the entire ribbon via Apple's native `.glassEffectID` + `.glassEffectTransition(.matchedGeometry)` into one continuous 3.5-hour scale wrapped in native `.glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))` backed by inertial `ScrollView(.horizontal)` with `.scrollEdgeEffectStyle(.soft, for: .horizontal)` across `06:00` - `24:00` (expanding earlier if sessions/events precede `06:00`), with zero optical seams, zero hard horizontal table dividers, and zero local floating loupe boxes.
- **Strict 3-band zero-overlap geometry**:
  - **Band 1 (`0...22pt`)**: pure unobstructed 15m/30m/hourly ruler ticks and tabular hour labels separated from Band 2 by clean whitespace hierarchy (no edge-to-edge divider line).
  - **Band 2 (`25...68pt`)**: calendar busy blocks (with short meeting titles when width permits), Pomodoro segments, free focus slots, `Now` needle, and the precision Pomodoro Caliper anchored at ~34% from the leading edge (Sage Green when `.free`, Matte Terracotta when `.conflict`, neutral when `.past`, with only a hairline caret at the `y = 22pt` Band 1/Band 2 boundary).
  - **Band 3 (`8pt` strictly below the bar)**: floating Liquid Glass Readout Capsule rendered as a top overlay inside the same `GlassEffectContainer` using `.glassEffect(.regular, in: Capsule())` + `.glassEffectTransition(.materialize)` so appearing/disappearing never shifts the centered Apple Clock ring vertically. Displays leading tinted duration chip (`25m` / `45m`), numbers-first single-line tabular text so overlap minutes never truncate, and a trailing `回 Now` or `收起` pill while expanded.
- **Option A release & dismiss behavior**: releasing a drag/scroll within `<= 3m` (`180s`) of `Now` auto-collapses back to the idle 6h bar; releasing farther away keeps the ribbon expanded for calm reading while dimming the clock area (`opacity ~0.38`) as a one-tap dismiss backdrop alongside `回 Now` / `收起`.
- **Lightweight Calendar Filter Sheet**: tapping the `calendar` button requests `EventKit` full access (`NSCalendarsFullAccessUsageDescription`), guides to System Settings if denied/restricted, or presents native grouped account toggles persisting `hiddenCalendarIDs` immediately to `LocalFocusStore`.

## 3. Flow Overrun Visual Contract

When a planned Pomodoro completes, focus continues uninterrupted into flow overrun rather than cutting off deep work:

- **Numerals**: centered elapsed overrun duration formatted via `TimerFormatter.formatOverrun` as `MM:SS` (or `H:MM:SS` once >= 1 hour) with **no `+` sign** (`00:00`, `05:00`, `1:02:10`).
- **Two-lap circular ring**:
  - Base lap: full 360-degree `Circle().stroke(YishiPalette.focus, ...)` (Matte Terracotta) representing the completed planned block.
  - Second lap: `Circle().trim(from: 0, to: clampedOverrunProgress)` rotated `-90` degrees (starting at 12 o'clock and sweeping clockwise) in `YishiPalette.overrun` (Cool Slate Blue), where `overrunProgress = min(1.0, overrunSeconds / plannedSeconds)`.
- **Overrun actions** (pure SF Symbols inside `GlassEffectContainer`):
  - `cup.and.saucer` (`.glass`): log session as completed and start 5-minute break.
  - `checkmark` (`.glassProminent`, tinted `YishiPalette.focus`): log session as completed and finish the task.
  - `play.fill` (`.glass`): log session as completed and immediately begin the next focus block.

## 4. Effort Pips & Quiet Overridable AI

- **Effort pips**: represent task progress graphically with compact SF Symbol dots instead of verbose estimate strings (`"2 of 4 pomodoros ~100m"`):
  - Completed Pomodoro: `circle.fill` in `.primary`.
  - Active Pomodoro: `circle.fill` in `YishiPalette.focus`.
  - Remaining estimated Pomodoro: `circle.dashed` in `.secondary` (reduced opacity).
  - Cap visible inline pips (10 on Focus screen, 8 in task rows) with an `ellipsis` symbol when exceeded.
- **Native detail popover**: tapping the pips opens a native `.popover` showing actual minutes, session count, and estimate details (`P50` / `P80` and concise rationale once Phase 4 AI estimation lands) with a direct one-tap user override.
- **Quiet, overridable AI aesthetic**:
  - **No purple/magenta AI gradients, no sparkle icons (`sparkles`), no pulsing glow halos, and no conversational assistant chrome**.
  - AI estimates render as calm secondary tabular figures and plain, short prose rationale.
  - User overrides always win (`active_estimate = user_override_minutes ?? p80 ?? p50 ?? default`) and remain clearly reversible.

## 5. Label-Free 2D Quadrant Slack Radar & Anti-Slip List

The Planning ("规划") screen replaces cluttered quadrant boxes and manual urgency switches with a calm, label-free 2D radar paired with an independently scrollable prioritized task list:

- **100% label-free dots at rest**: every active task renders as a clean circle on both iOS and macOS with zero resting text labels. `Next #1` uses Matte Terracotta (`YishiPalette.quadrantQ1Accent`) with a subtle halo regardless of quadrant; other dots match their quadrant's Palette A semantic accent (Q1 Terracotta, Q2 Muted Sage Green, Q3 Warm Sand Amber, Q4 Neutral Mist Gray).
- **Palette A 4-quadrant semantic tiles**: all four quadrants render as crisp `cornerRadius: 11` rounded tiles separated by a 3pt breathing gap around the horizontal midline and 37% vertical dashed guard line, with restrained corner micro-labels (`Q1`, `Q2`, `Q3`, `Q4` at ~68% opacity).
- **Classic Covey + timeline orientation (`slackRightward`)**: X represents remaining slack growing rightward (Q1 top-left red line, Q2 top-right calm future, Q3 bottom-left, Q4 bottom-right), with the dashed anti-slip guard line at 37% width so tasks visibly drift right-to-left toward the red line as deadlines tighten.
- **Single-axis user control (Y-axis only)**: users never set urgency manually. Dragging any dot vertically adjusts `importanceScore` (`0.0...1.0`) while showing a locked vertical dashed guide line through the App-computed slack X-coordinate and live tier feedback (`核心重要` / `重要` / `常规`).
- **Bidirectional radar-list linkage**:
  - Tapping a dot highlights it, reveals a compact frosted `.regularMaterial` callout (`Title` + `Qx · 约 Xm · DDL`), and smoothly scrolls the prioritized list to that exact row (`ScrollViewReader`).
  - Tapping empty radar space (or the subtle `回到 Next` pill) clears selection and scrolls smoothly back to `Next #1`.
  - Tapping any task row highlights its dot and reveals its callout on the radar; tapping Play binds and launches Focus immediately.
- **Zero extra filter chrome**: do not add time-window chips (`25m / 1h / 2h+`) or Q1-Q4 filter pills to the Planning header.
- **Completed tasks inline bottom disclosure & 3.5s Undo pill**: completed tasks never appear as radar dots and add zero navigation bar icons. Instead, they live inside a default-collapsed `已完成 · N 项` disclosure at the bottom of the prioritized list (shown even when active tasks are empty), with leading Sage Green (`YishiPalette.quadrantQ2Accent`) `checkmark.circle.fill` 1-tap restore buttons and tabular completion/actual-duration readouts. Completing a task in Planning (or returning to Planning after completing from Focus) surfaces a frosted `.regularMaterial` Undo pill (`已完成「...」· 撤销`) with a Matte Terracotta capsule action that expires strictly after 3.5 seconds of wall-clock time.
- **Minimal Add/Edit Task Sheet**: only Title is required, with optional Importance chips, Deadline chips + native `DatePicker`, optional Manual Duration Override (`userOverrideMinutes`), and a live `自动落位：Qx` preview badge (no manual urgency control).

## 6. Palette D Semantic Tokens (`YishiPalette`)

All custom brand colors are centralized in `apple/Sources/YishiUI/YishiPalette.swift` (with `apple/YishiAppHost/Assets.xcassets/AccentColor.colorset` mirroring `focus`). Direct color literals and raw SwiftUI/UIKit/AppKit palette colors are forbidden outside `YishiPalette.swift` and enforced by CI (`scripts/check-architecture.py`).

### Chroma Budget (<= 5%)

At least 95% of any screen stays in neutral Apple system surfaces and semantic grayscale ink. Accent color is reserved strictly for active focus state, live time markers, and the single primary action.

| Token | Light Mode | Dark Mode | Name & Usage |
| --- | --- | --- | --- |
| `YishiPalette.focus` | `#9E4B39` | `#C96F5B` | **Matte Terracotta** - active focus ring, overrun base ring, active 6h ribbon segment, "Now" `RuleMark`, active effort pip, `.glassProminent` primary button tint, app `.tint` |
| `YishiPalette.focusTrack` | `#9E4B39` @ 14% | `#C96F5B` @ 18% | **Terracotta Track** - subtle background ring track during `.ready`, `.focusing`, and `.paused` |
| `YishiPalette.overrun` | `#4B5F75` | `#7D97B3` | **Cool Slate Blue** - clockwise second-lap flow overrun arc overlaid on `focus` |
| `YishiPalette.calendarBusyFill` / `calendarBusyStroke` / `calendarBusyHatch` / `calendarBusyInk` | `#4B5F75` @ 14%/36%/16% / `#384A5E` | `#7D97B3` @ 22%/46%/22% / `#B4CAE0` | **Calendar Busy Slate** - diagonal-hatched busy calendar blocks and short meeting labels on the focus ribbon |
| `YishiPalette.freeSlotFill` / `freeSlotStroke` | `#3B7A57` @ 10% / 46% | `#63B088` @ 15% / 54% | **Free Focus Sage** - dashed future free focus slots and `.free` Pomodoro caliper wash |
| `YishiPalette.conflictFill` / `caliperNeutralFill` | `#9E4B39` @ 15% / `#8E8E93` @ 12% | `#C96F5B` @ 24% / `#8E8E93` @ 20% | **Conflict & Past Caliper Washes** - `.conflict` caliper/ghost wash and `.past` neutral caliper wash (idle/expanded ribbon surfaces use native Liquid Glass) |
| `YishiPalette.quadrantQ1Fill` / `quadrantQ1Accent` | `#9E4B39` @ 13% / `#9E4B39` | `#C96F5B` @ 22% / `#C96F5B` | **Q1 Matte Terracotta (Palette A)** - top-left red-line tile wash, `Next #1` dot & halo, Q1 micro-label, footer & list badge |
| `YishiPalette.quadrantQ2Fill` / `quadrantQ2Accent` | `#3B7A57` @ 11% / `#3B7A57` | `#5FA882` @ 18% / `#63B088` | **Q2 Muted Sage Green (Palette A)** - top-right calm healthy tile wash, Q2 dots, micro-label, footer & list badge |
| `YishiPalette.quadrantQ3Fill` / `quadrantQ3Accent` | `#B5843B` @ 11% / `#B5843B` | `#D9AA62` @ 15% / `#D9AA62` | **Q3 Warm Sand Amber (Palette A)** - bottom-left urgent chore tile wash, Q3 dots, micro-label & list badge |
| `YishiPalette.quadrantQ4Fill` / `quadrantQ4Accent` | `#8E8E93` @ 8% / `#9A9AA0` | `#787880` @ 12% / `#63636A` | **Q4 Neutral Mist Gray (Palette A)** - bottom-right quiet background tile wash, Q4 dots, micro-label & list badge |

### Neutral & Break Semantics

- **Completed ribbon blocks**: `Color.primary` at restrained opacity (`0.68` resting, `0.88` hovered).
- **Interrupted ribbon blocks**: `Color.secondary` at subtle opacity (`0.28` resting, `0.45` hovered).
- **Break ring**: `.secondary` arc over `Color.secondary.opacity(0.16)` track (intentionally desaturated so breaks feel restful).
- **Surfaces**: Apple system semantic backgrounds and Liquid Glass materials only; never hardcode pure black/white card fills that break Light/Dark mode parity.

### Typography & Tabular Numerals

- **Typeface**: Apple system SF Pro (`design: .default`) using semantic Dynamic Type text styles (`.title3`, `.headline`, `.body`, `.subheadline`, `.footnote`, `.caption`, `.caption2`).
- **Hero timer digits**: light weight SF Pro (`56pt` for `MM:SS`, `44pt` for `H:MM:SS`) with `.contentTransition(.numericText())`.
- **Mandatory `.monospacedDigit()`**: every timer display, duration readout, minute counter, preset pill, and chart axis tick MUST apply `.monospacedDigit()` so live ticks never cause horizontal layout jitter.

## 7. PR Design Review Checklist

Both human reviewers and automated Claude Review verify every UI change against this checklist:

- [ ] **Apple-native only**: Uses official iOS 26+ / macOS 26+ SwiftUI components (`Swift Charts`, `Circle.trim`, `GlassEffectContainer`, native `TabView` / `.toolbar` / `MenuBarExtra` / `Menu` / `.popover` / `.sheet`, SF Symbols); zero unapproved `Canvas` or custom chrome.
- [ ] **Graphic-first Focus screen**: Primary Focus canvas shows only the active task title as user text; no redundant status words (`READY`/`FOCUSING`/`OVERRUN`); icon-only circular glass action buttons.
- [ ] **Overrun contract preserved**: Overrun displays elapsed `MM:SS` (or `H:MM:SS`) with no `+` prefix and sweeps `YishiPalette.overrun` clockwise at `min(1.0, overrun / planned)` over a full `YishiPalette.focus` ring.
- [ ] **Effort pips & quiet AI**: Task effort uses SF Symbol pips + native `.popover`; any AI estimate surface is calm, overridable, and free of purple gradients or `sparkles` icons.
- [ ] **Palette D & chroma discipline**: All brand colors reference `YishiPalette` (`focus`, `focusTrack`, `overrun`); zero hardcoded `Color(red:)`, `.orange`, `.blue`, `UIColor(`, or `NSColor(` outside `YishiPalette.swift`; chroma stays <= 5%.
- [ ] **Tabular numerals**: `.monospacedDigit()` is applied to every timer, duration, minute count, and time-axis label.
- [ ] **Light/Dark & Accessibility**: Semantic system surfaces work in both appearances; every icon-only button and chart/ring has clear `accessibilityLabel` and `accessibilityValue`.
