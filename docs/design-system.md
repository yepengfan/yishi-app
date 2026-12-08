# Design System & Visual Constitution

This document is the authoritative visual and interaction specification for **Next - 一事** (`yepengfan/yishi-app`) across iOS 26+ and macOS 26+. Its purpose is to keep the product calm, unmistakable, and free from aesthetic or structural drift over long-term development.

## 1. Pure Apple-Native SwiftUI First

Build exclusively with official Apple-native iOS 26+ and macOS 26+ SwiftUI primitives so the app inherits platform ergonomics, Dynamic Type, Light/Dark adaptation, Liquid Glass optics, and accessibility for free:

| Surface / Pattern | Required Native Primitive | Current Implementation |
| --- | --- | --- |
| 6-hour rolling focus ribbon | `Swift Charts` (`Chart`, `RectangleMark`, `RuleMark`, `AxisMarks`) | `FocusRibbon6hView` |
| Circular focus & overrun ring | `TimelineView(.periodic)` + `Circle().trim(...)` | `AppleClockRingView` |
| Circular action controls | `GlassEffectContainer` + `.buttonStyle(.glassProminent)` / `.buttonStyle(.glass)` + `.buttonBorderShape(.circle)` | `FocusScreenView` |
| Primary navigation (iOS) | Native Liquid Glass `TabView` with `Tab(...)` | `YishiRootView` |
| Primary navigation (macOS) | Native `.toolbar` (`Picker` with `.segmented`) + `MenuBarExtra` | `YishiRootView`, `YishiMenuBarViews` |
| Pickers, summaries, quick capture | Native `Menu`, `.popover`, `.sheet`, `Form`, `List`, `ContentUnavailableView` | `FocusScreenView`, `NewTaskSheet`, `TasksListView` |
| Iconography | Apple SF Symbols only | All `YishiUI` views |

Hard constraints:

- **Zero custom `Canvas` or hand-rolled chrome**: do not introduce `Canvas`, custom glass/blur shaders, bespoke floating tab bars, custom segmented controls, or custom button press animations unless explicitly approved in a design review by the owner.
- **No cross-platform visual lowest-common-denominator**: adopt native iOS patterns (`TabView`, `.swipeActions`, `.navigationBarTitleDisplayMode(.inline)`) and native macOS patterns (`.windowToolbarStyle(.unified)`, `.toolbar`, `MenuBarExtra`, `.onContinuousHover`) cleanly under `#if os(iOS)` / `#if os(macOS)`.

## 2. Graphic-First, Minimize Text Interference

The Focus screen is a quiet execution surface, not a dashboard.

- **Single user-text budget on the Focus screen**: keep ONLY the active task title as user text on the primary Focus view, alongside tabular timer numerals, minimal ribbon hour ticks, and the unobtrusive preset pill (`15m` / `25m` / `45m`) while in `.ready`.
- **No redundant status words**: never render state banners or text labels such as `READY`, `FOCUSING`, `PAUSED`, `OVERRUN`, or `BREAK` on the Focus canvas. Phase is communicated visually through ring geometry, color tokens, and SF Symbol controls, and exposed to VoiceOver via `.accessibilityLabel` and `.accessibilityValue`.
- **No text-heavy action buttons**: primary Focus controls are pure SF Symbol circular glass buttons (`play.fill`, `pause.fill`, `checkmark`, `cup.and.saucer`, `forward.end`). Descriptive text lives inside native secondary disclosures (`Menu`, `.popover`, `MenuBarExtra`, `.sheet`).
- **No `+` prefix on flow overrun digits**: display elapsed overrun time as clean `MM:SS` (or `H:MM:SS` at >= 1 hour).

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

## 5. Palette D Semantic Tokens (`YishiPalette`)

All custom brand colors are centralized in `apple/Sources/YishiUI/YishiPalette.swift` (with `apple/YishiAppHost/Assets.xcassets/AccentColor.colorset` mirroring `focus`). Direct color literals and raw SwiftUI/UIKit/AppKit palette colors are forbidden outside `YishiPalette.swift` and enforced by CI (`scripts/check-architecture.py`).

### Chroma Budget (<= 5%)

At least 95% of any screen stays in neutral Apple system surfaces and semantic grayscale ink. Accent color is reserved strictly for active focus state, live time markers, and the single primary action.

| Token | Light Mode | Dark Mode | Name & Usage |
| --- | --- | --- | --- |
| `YishiPalette.focus` | `#9E4B39` | `#C96F5B` | **Matte Terracotta** - active focus ring, overrun base ring, active 6h ribbon segment, "Now" `RuleMark`, active effort pip, `.glassProminent` primary button tint, app `.tint` |
| `YishiPalette.focusTrack` | `#9E4B39` @ 14% | `#C96F5B` @ 18% | **Terracotta Track** - subtle background ring track during `.ready`, `.focusing`, and `.paused` |
| `YishiPalette.overrun` | `#4B5F75` | `#7D97B3` | **Cool Slate Blue** - clockwise second-lap flow overrun arc overlaid on `focus` |

### Neutral & Break Semantics

- **Completed ribbon blocks**: `Color.primary` at restrained opacity (`0.68` resting, `0.88` hovered).
- **Interrupted ribbon blocks**: `Color.secondary` at subtle opacity (`0.28` resting, `0.45` hovered).
- **Break ring**: `.secondary` arc over `Color.secondary.opacity(0.16)` track (intentionally desaturated so breaks feel restful).
- **Surfaces**: Apple system semantic backgrounds and Liquid Glass materials only; never hardcode pure black/white card fills that break Light/Dark mode parity.

### Typography & Tabular Numerals

- **Typeface**: Apple system SF Pro (`design: .default`) using semantic Dynamic Type text styles (`.title3`, `.headline`, `.body`, `.subheadline`, `.footnote`, `.caption`, `.caption2`).
- **Hero timer digits**: light weight SF Pro (`56pt` for `MM:SS`, `44pt` for `H:MM:SS`) with `.contentTransition(.numericText())`.
- **Mandatory `.monospacedDigit()`**: every timer display, duration readout, minute counter, preset pill, and chart axis tick MUST apply `.monospacedDigit()` so live ticks never cause horizontal layout jitter.

## 6. PR Design Review Checklist

Both human reviewers and automated Claude Review verify every UI change against this checklist:

- [ ] **Apple-native only**: Uses official iOS 26+ / macOS 26+ SwiftUI components (`Swift Charts`, `Circle.trim`, `GlassEffectContainer`, native `TabView` / `.toolbar` / `MenuBarExtra` / `Menu` / `.popover` / `.sheet`, SF Symbols); zero unapproved `Canvas` or custom chrome.
- [ ] **Graphic-first Focus screen**: Primary Focus canvas shows only the active task title as user text; no redundant status words (`READY`/`FOCUSING`/`OVERRUN`); icon-only circular glass action buttons.
- [ ] **Overrun contract preserved**: Overrun displays elapsed `MM:SS` (or `H:MM:SS`) with no `+` prefix and sweeps `YishiPalette.overrun` clockwise at `min(1.0, overrun / planned)` over a full `YishiPalette.focus` ring.
- [ ] **Effort pips & quiet AI**: Task effort uses SF Symbol pips + native `.popover`; any AI estimate surface is calm, overridable, and free of purple gradients or `sparkles` icons.
- [ ] **Palette D & chroma discipline**: All brand colors reference `YishiPalette` (`focus`, `focusTrack`, `overrun`); zero hardcoded `Color(red:)`, `.orange`, `.blue`, `UIColor(`, or `NSColor(` outside `YishiPalette.swift`; chroma stays <= 5%.
- [ ] **Tabular numerals**: `.monospacedDigit()` is applied to every timer, duration, minute count, and time-axis label.
- [ ] **Light/Dark & Accessibility**: Semantic system surfaces work in both appearances; every icon-only button and chart/ring has clear `accessibilityLabel` and `accessibilityValue`.
