# AGENTS.md

Engineering and design guardrails for coding agents working in `yepengfan/yishi-app` (**Next - 一事**).

## Authoritative Docs

Read the relevant spec before changing architecture, UI, or phase scope:

- [docs/architecture.md](docs/architecture.md): C4 Level 1/2 architecture, domain entities, urgency slack math, AWS Serverless design, observability, and offline evals contract.
- [docs/design-system.md](docs/design-system.md): Locked iOS/iPadOS 27+ / macOS 26+ SwiftUI design constitution, Palette D tokens (`YishiPalette`), flow overrun contract, quiet AI rules, and PR Design Review Checklist.
- [docs/roadmap.md](docs/roadmap.md): What is shipped, the direction, and the next phases with exit criteria.

## Architecture Layering Rules

Preserve strict dependency boundaries (mechanically verified by `scripts/check-architecture.py`):

- **`apple/Sources/YishiCore/`**:
  - Foundation (and `Observation`) only. Never import `SwiftUI`, `Charts`, `UIKit`, or `AppKit`.
  - Keep domain state, timers, window math, and persistence deterministic: inject `FocusClock` (`SystemFocusClock` / `ManualFocusClock`) instead of reading `Date()` directly inside state transitions, and inject `FocusStoreProtocol` (`LocalFocusStore` / `InMemoryFocusStore`) for storage.
- **`apple/Sources/YishiUI/`**:
  - Thin, declarative SwiftUI views bound to `YishiCore`. Keep business logic and time math in `YishiCore`.
  - Never perform direct file I/O (`FileManager`) in views.
  - All brand colors MUST come from `YishiPalette` (`apple/Sources/YishiUI/YishiPalette.swift`); neutral surfaces and text use Apple system semantic colors (`.primary`, `.secondary`, system materials). Never hardcode `Color(red:)`, `Color(.sRGB, ...)`, `.orange`, `.blue`, `UIColor(`, or `NSColor(` outside `YishiPalette.swift`.
- **`apple/Sources/YishiReplayRoom/`**:
  - The RealityKit room behind Replay Day. Only the app targets link it. Modules that widgets link never import it or `RealityKit`.
- **`apple/Sources/YishiApp/` & `apple/YishiAppHost/`**:
  - Minimal platform host entry points only (`@main App`, `WindowGroup`, `MenuBarExtra`). Shared UI belongs in `YishiUI`; shared logic belongs in `YishiCore`.
- **Future `backend/` (Python)**:
  - Enforce inward dependencies `domain -> adapters -> handlers`.
  - Keep all business rules, validation, authorization, and budget/urgency math in one shared `domain` service layer called by both the REST API and `/mcp` handlers. Never duplicate domain rules in handlers.

## Design Guardrails

All UI work must follow [docs/design-system.md](docs/design-system.md):

- Use official Apple-native iOS/iPadOS 27+ / macOS 26+ SwiftUI primitives only (`Swift Charts`, `Circle.trim`, `GlassEffectContainer`, native `TabView` / `.toolbar` / `MenuBarExtra` / `Menu` / `.popover` / `.sheet`, SF Symbols). Do not add custom `Canvas` rendering or hand-rolled chrome without explicit approval.
- Keep the Focus screen graphic-first: task title only, no status words (`READY`/`FOCUSING`), pure SF Symbol glass buttons, and no `+` sign on flow overrun digits.
- Apply `.monospacedDigit()` to all timers, durations, minute readouts, and time ticks.
- Keep AI quiet and overridable: no purple AI gradients, no `sparkles` icons, and user overrides always take precedence.
- Make UI prototypes with the [design-prototype skill](.agents/skills/design-prototype/SKILL.md). Its SwiftUI `check` runs wait for the shared UI lane like every other UI run: hold `lane_lock` from `scripts/ui_lane.py` around them, because the `ios` and `mac` commands there only start `xcodebuild` tests.

## Testing & Verification (Strict TDD + BDD)

- **Strict TDD (`Red -> Green -> Refactor`)**: For every new domain behavior, state transition, or bug fix, write failing unit/BDD tests first and confirm they fail for the expected reason (Red), implement the minimal clean solution to pass (Green), then refactor while keeping all checks green.
- **BDD Specification-by-Example**: User-facing feature behaviors are specified in Gherkin `.feature` files under `specs/features/*.feature` and executed by the SwiftPM `YishiBDDTests` target (`apple/Tests/YishiBDDTests/`) during `swift test` and GitHub Actions CI. Every scenario step must remain bound with zero drift.
- Write deterministic unit tests in `apple/Tests/` (using `ManualFocusClock` and `InMemoryFocusStore`) for every new domain rule or state transition.
- Add a focused regression test for every bug fix.
- Run all automated UI tests on the shared Mac mini through `python3 scripts/ui_lane.py ios --label <label> -- <xcodebuild test args>` or the corresponding `mac` command. The lane serializes iOS and Mac UI runs across worktrees, chooses the destination, and deletes the iOS simulator after each run. Use the [UI test lane commands](docs/development.md#shared-mac-mini-ui-test-lane) for isolated cases, evidence, status and cleanup. Run each UI selection once.
- Run the local quality gates before opening or updating a PR:

```sh
python3 scripts/check-architecture.py
python3 scripts/check_localization.py
python3 -m unittest discover -s scripts -p 'test_*.py'
swiftlint lint --strict
swift test --build-system swiftbuild --package-path apple -Xswiftc -warnings-as-errors
set -o pipefail
xcodebuild -project apple/Yishi.xcodeproj -scheme Yishi -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO SWIFT_SUPPRESS_WARNINGS=NO SWIFT_TREAT_WARNINGS_AS_ERRORS=YES build 2>&1 | tee /tmp/yishi-ios-build.log
python3 scripts/check_build_warnings.py /tmp/yishi-ios-build.log
xcodebuild -project apple/Yishi.xcodeproj -scheme Yishi -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO SWIFT_SUPPRESS_WARNINGS=NO SWIFT_TREAT_WARNINGS_AS_ERRORS=YES build 2>&1 | tee /tmp/yishi-macos-build.log
python3 scripts/check_build_warnings.py /tmp/yishi-macos-build.log
```

## Engineering & PR Hygiene

- **Small, focused PRs**: keep each PR scoped to one cohesive slice or milestone.
- **Evolutionary architecture**: prefer C4 Level 1/2 clarity and simple direct designs; avoid speculative abstractions, wrappers, or premature infrastructure.
- **No em dashes**: never use the Unicode em dash (`U+2014`) in code, docs, or configs; use a plain hyphen `-` instead (enforced by CI).
- **No AI attribution trailers**: never add `Co-Authored-By`, `Claude-Session`, or "Generated with ..." trailers to commits or PR descriptions.
- **Protected files**: do not modify `.github/workflows/claude-review.yml`, auto-generated files, or `CHANGELOG.md` manually.
