# Next - 一事

A low-cognitive-load personal planner (`yepengfan/yishi-app`) built around doing one right thing next.

## Product Concept

- **To Do + Eisenhower quadrants**: organize work by importance and urgency without heavy project-management overhead.
- **Task-bound Pomodoro tracking**: tie focus sessions directly to tasks to record actual duration ground truth.
- **AI duration estimation**: learn from historical task durations to estimate remaining effort and derive the urgency axis.
- **Priority + time-budget queues**: maintain dedicated queues (such as reading) that surface the best item for the time available.
- **MCP integration**: expose tasks, focus sessions, and queues through Model Context Protocol tools for agent workflows.

## Engineering Goal

Serve as a hands-on AI system design playground with first-class observability, monitoring, and offline/online evaluations.

## Documentation

- [Architecture](docs/architecture.md): locked iOS/macOS SwiftUI + AWS Serverless Python design, core domain entities, urgency slack logic, and observability/evals contract.
- [Design System](docs/design-system.md): locked Apple-native iOS 26+ / macOS 26+ SwiftUI visual constitution, Palette D tokens (`YishiPalette`), flow overrun contract, quiet overridable AI rules, and PR Design Review Checklist.
- [Development Roadmap](docs/roadmap.md): phased delivery plan (Phases 0-5) with goals, deliverables, exit criteria, and near-term Phase 0 breakdown.
- [Agent & Engineering Guardrails](AGENTS.md): architecture layering rules, testing standards, and PR hygiene (also referenced by [CLAUDE.md](CLAUDE.md)).

## Apple App (`apple/`)

The native macOS 26+ / iOS 26+ SwiftUI Pomodoro vertical slice lives in `apple/` (`YishiCore`, `YishiUI`, the SwiftPM `YishiApp` executable, and the thin multiplatform `apple/Yishi.xcodeproj` host).

Run unit tests or launch on macOS from the command line:

```sh
swift test --package-path apple
swift run --package-path apple YishiApp
```

Run on a physical iPhone (or iOS Simulator / macOS) via Xcode:

1. Run `open apple/Yishi.xcodeproj`.
2. Select the `Yishi` target (and `YishiWidgetsExtension` for physical iPhone Live Activities) -> **Signing & Capabilities** -> pick your Apple ID / Team.
3. Choose your paired iPhone (or Simulator / My Mac) in the scheme destination bar and click **Run** (`Cmd+R`).

Install the ink-blue-icon **一事 Dev** build alongside the amber production app on the
registered test iPhone. Pass signing and bundle overrides at build time:

```sh
yishi_dev_build=$(mktemp -d)
xcodebuild -project apple/Yishi.xcodeproj -scheme Yishi -configuration Debug \
  -destination platform=iOS,id=00008120-000670D802D8C01E \
  -derivedDataPath "$yishi_dev_build/build" \
  DEVELOPMENT_TEAM=926CZZBG77 CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates \
  'PRODUCT_BUNDLE_IDENTIFIER=com.yepengfan.yishi.dev$(YISHI_DEV_SUFFIX_$(TARGET_NAME))' \
  YISHI_DEV_SUFFIX_YishiWidgetsExtension=.widgets \
  'INFOPLIST_KEY_CFBundleDisplayName=一事 Dev' \
  ASSETCATALOG_COMPILER_APPICON_NAME=AppIconDev build
xcrun devicectl device install app --device 00008120-000670D802D8C01E \
  "$yishi_dev_build/build/Build/Products/Debug-iphoneos/Yishi.app"
```

Testing iOS Live Activity & Dynamic Island in Simulator:

1. Start a focus session in the app on an iPhone Simulator with Dynamic Island (such as `iPhone 18 Pro`).
2. Press `Shift+Cmd+H` to return to the Home Screen and inspect the compact Dynamic Island pill (long-press the pill to expand it).
3. Press `Cmd+L` to lock the Simulator and inspect the Lock Screen Live Activity banner (tap it to jump straight back to the Focus tab).

## Quality Gates

Every pull request and `main` push runs the required `verify` gate (`.github/workflows/ci.yml`), aggregating:

- **Repository & architecture checks (`repo-checks`)**: `actionlint`, repository hygiene, and `scripts/check-architecture.py` (enforcing `YishiCore` UI-free isolation, `YishiUI` `YishiPalette`-only color discipline and no `FileManager` I/O, and zero Unicode em dashes).
- **Apple native checks (`apple-checks`)**: `swiftlint lint --strict` (`.swiftlint.yml`), `swift test --package-path apple -Xswiftc -warnings-as-errors`, and multiplatform `xcodebuild` builds (`generic/platform=iOS` and `platform=macOS`) with `SWIFT_TREAT_WARNINGS_AS_ERRORS=YES`.

Run the full local guardrail suite before opening a PR:

```sh
python3 scripts/check-architecture.py
swiftlint lint --strict
swift test --package-path apple -Xswiftc -warnings-as-errors
```

## Status

Repository bootstrap, CI/review foundation, architecture, design system & automated quality guardrails, Phase 0-5 roadmap, and the pure Apple-native SwiftUI Pomodoro v0 vertical slice (`apple/`) are in place.
