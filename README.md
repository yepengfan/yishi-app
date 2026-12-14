# 一事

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
- [Localization](docs/localization.md): String Catalogs, adding a language, and testing on both Apple platforms.
- [Agent & Engineering Guardrails](AGENTS.md): architecture layering rules, testing standards, and PR hygiene (also referenced by [CLAUDE.md](CLAUDE.md)).

## Apple App (`apple/`)

The native macOS 26+ / iOS 26+ SwiftUI Pomodoro vertical slice lives in `apple/` (`YishiCore`, `YishiUI`, the SwiftPM `YishiApp` executable, and the thin multiplatform `apple/Yishi.xcodeproj` host).

Run unit tests or launch on macOS from the command line:

```sh
swift test --build-system swiftbuild --package-path apple
swift run --build-system swiftbuild --package-path apple YishiApp
```

Run on a physical iPhone (or iOS Simulator / macOS) via Xcode:

1. Run `open apple/Yishi.xcodeproj`.
2. Select the `Yishi` target (and `YishiWidgetsExtension` for physical iPhone Live Activities) -> **Signing & Capabilities** -> pick your Apple ID / Team.
3. Choose your paired iPhone (or Simulator / My Mac) in the scheme destination bar and click **Run** (`Cmd+R`).

Install the ink-blue-icon Dev build alongside the amber production app on the registered
test iPhone. It appears as **Next Dev** in English and **一事 Dev** in Simplified Chinese.

```sh
yishi_dev_build=$(mktemp -d)
xcodebuild -project apple/Yishi.xcodeproj -scheme Yishi -configuration Debug \
  -destination platform=iOS,id=00008120-000670D802D8C01E \
  -derivedDataPath "$yishi_dev_build/build" \
  DEVELOPMENT_TEAM=926CZZBG77 CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates \
  YISHI_FLAVOR=Dev build
xcrun devicectl device install app --device 00008120-000670D802D8C01E \
  "$yishi_dev_build/build/Build/Products/Debug-iphoneos/Yishi.app"
```

Testing iOS Live Activity & Dynamic Island in Simulator:

1. Start a focus session in the app on an iPhone Simulator with Dynamic Island (such as `iPhone 18 Pro`).
2. Press `Shift+Cmd+H` to return to the Home Screen and inspect the compact Dynamic Island pill (long-press the pill to expand it).
3. Press `Cmd+L` to lock the Simulator and inspect the Lock Screen Live Activity banner. Tap it to reopen the active task's timer.

## Quality Gates

Every pull request and `main` push runs the required `verify` gate (`.github/workflows/ci.yml`), aggregating:

- **Repository & architecture checks (`repo-checks`)**: `actionlint`, repository hygiene, architecture boundaries, and complete English and Simplified Chinese catalog translations.
- **Apple native checks (`apple-checks`)**: strict SwiftLint, SwiftPM tests using Swift Build, and iOS and macOS builds with Swift warnings treated as errors.

Run the full local guardrail suite before opening a PR:

```sh
python3 scripts/check-architecture.py
python3 scripts/check_localization.py
python3 -m unittest discover -s scripts -p 'test_*.py'
swiftlint lint --strict
swift test --build-system swiftbuild --package-path apple -Xswiftc -warnings-as-errors
```

Use the project scheme for iPhone UI tests that exercise native notification delivery. Set `yishi_simulator_id` to the UDID of a dedicated iPhone simulator. CoreSimulator can report boot completion before SpringBoard starts observing app installs for notifications. Wait for SpringBoard's initial notification source load before Xcode installs the app.

```sh
xcrun simctl bootstatus "$yishi_simulator_id" -b &&
python3 scripts/wait_for_ios_notifications.py "$yishi_simulator_id" &&
xcodebuild -project apple/Yishi.xcodeproj -scheme YishiCloudSyncUITests \
  -destination "platform=iOS Simulator,id=$yishi_simulator_id" \
  -parallel-testing-enabled NO CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  -skip-testing:YishiCloudSyncUITests/YishiCloudSyncUITests \
  -skip-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testChineseLiveActivityWithLongTitle \
  -skip-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testLiveActivityShowsAutomaticBreakWhileBackgrounded \
  -skip-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testLiveActivityUpdatesOnTheLockScreen \
  -skip-testing:YishiCloudSyncUITests/YishiMindfulBreakUITests/testAuthorizationDenied test
```

Run the English Live Activity cases on a separate iPhone simulator. Lock Screen and Dynamic Island interactions can leave SpringBoard's animation wait pending across XCTest cases, allowing a subsequent task reminder banner to expire before XCTest presses it.

```sh
xcrun simctl bootstatus "$yishi_live_activity_simulator_id" -b &&
python3 scripts/wait_for_ios_notifications.py "$yishi_live_activity_simulator_id" &&
xcodebuild -project apple/Yishi.xcodeproj -scheme YishiCloudSyncUITests \
  -destination "platform=iOS Simulator,id=$yishi_live_activity_simulator_id" \
  -parallel-testing-enabled NO CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  -only-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testLiveActivityShowsAutomaticBreakWhileBackgrounded \
  -only-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testLiveActivityUpdatesOnTheLockScreen test
```

Run the Chinese Live Activity case on an iPhone simulator with Simplified Chinese as its system language. Use a separate simulator for the Mindful Minutes permission-denial case so the denial stays isolated from the authorization cases. Select only the corresponding case in each run.

## Status

Repository bootstrap, CI/review foundation, architecture, design system & automated quality guardrails, Phase 0-5 roadmap, and the pure Apple-native SwiftUI Pomodoro v0 vertical slice (`apple/`) are in place.
