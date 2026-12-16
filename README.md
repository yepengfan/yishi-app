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

### Shared Mac mini UI test lane

Run all local simulator and Mac UI automation through `scripts/ui_lane.py` from the repository root. The two platforms share one lock across worktrees. A waiting command prints the current holder's label, PID and start time. iOS runs require 30 GB free on the data volume and get a fresh iPhone 18 Pro on iOS 27.2. The lane waits for SpringBoard's initial notification source load before Xcode installs the app, then shuts down and deletes the simulator even when the run fails or is interrupted.

Run the main iPhone UI suite with one test pass. The signed CloudKit suite uses a separate manual procedure. Run the isolated local cases below on fresh lane simulators.

```sh
python3 scripts/ui_lane.py ios --label iphone-full -- \
  -project apple/Yishi.xcodeproj -scheme YishiCloudSyncUITests \
  CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  -skip-testing:YishiCloudSyncUITests/YishiCloudSyncUITests \
  -skip-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testChineseLiveActivityWithLongTitle \
  -skip-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testLiveActivityShowsAutomaticBreakWhileBackgrounded \
  -skip-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testLiveActivityUpdatesOnTheLockScreen \
  -skip-testing:YishiCloudSyncUITests/YishiMindfulBreakUITests/testAuthorizationDenied test
```

Run the English Live Activity cases on a separate iPhone simulator. Lock Screen and Dynamic Island interactions can leave SpringBoard's animation wait pending across XCTest cases, allowing a subsequent task reminder banner to expire before XCTest presses it.

```sh
python3 scripts/ui_lane.py ios --label iphone-live-activity -- \
  -project apple/Yishi.xcodeproj -scheme YishiCloudSyncUITests \
  CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  -only-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testLiveActivityShowsAutomaticBreakWhileBackgrounded \
  -only-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testLiveActivityUpdatesOnTheLockScreen test
```

Run the Chinese Live Activity and Mindful Minutes permission-denial cases separately. The language flag applies only to the fresh simulator.

```sh
python3 scripts/ui_lane.py ios --label iphone-live-activity-zh --language zh-Hans -- \
  -project apple/Yishi.xcodeproj -scheme YishiCloudSyncUITests \
  CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  -only-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testChineseLiveActivityWithLongTitle test

python3 scripts/ui_lane.py ios --label iphone-health-denied -- \
  -project apple/Yishi.xcodeproj -scheme YishiCloudSyncUITests \
  CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  -only-testing:YishiCloudSyncUITests/YishiMindfulBreakUITests/testAuthorizationDenied test
```

Run the Mac UI suite with the installed Apple Development certificate and the isolated notification-test bundle identifier. Clear the production entitlements and CloudKit container so this build can exercise local notification delivery without connecting to the owner's CloudKit account. The lane records `pmset -g log` remote-user activity before, during and after the run.

```sh
python3 scripts/ui_lane.py mac --label mac-full -- \
  -project apple/Yishi.xcodeproj -scheme YishiCloudSyncUITests \
  'CODE_SIGN_IDENTITY=Apple Development' CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=926CZZBG77 \
  CODE_SIGN_ENTITLEMENTS= YISHI_FLAVOR=Dev YISHI_CLOUDKIT_CONTAINER= \
  YISHI_SUFFIX_Dev=.merged-reminder-proof test
```

Pass test selectors and build settings after `--`. The lane sets the destination, disables parallel testing, and controls the result and build directories. It rejects retry options.

For menu bar evidence, build a dedicated Debug app with `YISHI_SEED_DEMO=MENU` and an isolated bundle suffix, then pass its path to `python3 scripts/ui_lane.py mac --label menu-bar --menu-bar-smoke APP`. Set `YISHI_MENU_BAR_FOCUSED=1` for the six English light fixtures and core interactions. If the fixture's status item is absent from the system accessibility tree, set `YISHI_MENU_BAR_DIRECT_OPEN=1` to open the same native panel through its fixture command. Status item checks and captures require the default launch route.

Each invocation prints its evidence path under `/tmp/yishi-evidence/<label>/<git short head>/`. Each run has its own folder with `xcodebuild.log`, its last 40 lines in `result-tail.log`, `summary.json`, and exported screenshots when XCTest produced them. The counts are null when Xcode supplies no readable test summary. The lane removes build products and the result bundle after extraction. Add `--keep-xcresult` before `--` to retain the bundle until cleanup.

```sh
python3 scripts/ui_lane.py status
python3 scripts/ui_lane.py cleanup --dry-run
python3 scripts/ui_lane.py cleanup
```

`status` reports data-volume space, the lane holder, simulators and evidence sizes. `cleanup` waits for the shared lane, shuts down and deletes leftover `Yishi*` simulators, and reports free space before and after. It skips bulk deletion of unavailable simulators when CoreSimulator lists any unavailable non-Yishi device. Both test runs and cleanup prune evidence older than three days, including bundles retained with `--keep-xcresult`. Place a `KEEP` marker file in a run directory to retain it, or in a label or Git head directory to retain all runs below it.

## Status

Repository bootstrap, CI/review foundation, architecture, design system & automated quality guardrails, Phase 0-5 roadmap, and the pure Apple-native SwiftUI Pomodoro v0 vertical slice (`apple/`) are in place.
