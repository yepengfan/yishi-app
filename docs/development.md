# Development

## Engineering Goal

Serve as a hands-on AI system design playground with first-class observability, monitoring, and offline/online evaluations.

## Documentation

- [Architecture](architecture.md): locked iOS/macOS SwiftUI + AWS Serverless Python design, core domain entities, urgency slack logic, and observability/evals contract.
- [Design System](design-system.md): locked Apple-native iOS/iPadOS 27+ / macOS 26+ SwiftUI visual constitution, Palette D tokens (`YishiPalette`), flow overrun contract, quiet overridable AI rules, and PR Design Review Checklist.
- [Development Roadmap](roadmap.md): what is shipped, the direction, and the next phases with exit criteria.
- [Localization](localization.md): String Catalogs, adding a language, and testing on both Apple platforms.
- [Third-Party Notices](third-party-notices.md): adapted code, and the source of every bundled model and texture.
- [Agent & Engineering Guardrails](../AGENTS.md): architecture layering rules, testing standards, and PR hygiene (also referenced by [CLAUDE.md](../CLAUDE.md)).

## Apple App (`apple/`)

Next is a native SwiftUI task planner and focus timer for iOS/iPadOS 27+ and macOS 26+, with a calendar timeline, time-budgeted queues, and iCloud sync. The code lives in `apple/`, with shared domain logic in `YishiCore`, shared views in `YishiUI`, and entry points in the SwiftPM `YishiApp` executable and `apple/Yishi.xcodeproj`.

Run unit tests or launch on macOS from the command line:

```sh
swift test --build-system swiftbuild --package-path apple
swift run --build-system swiftbuild --package-path apple YishiApp
```

To run locally in Xcode, open `apple/Yishi.xcodeproj`, select the `Yishi` scheme, choose an iPhone simulator or My Mac, and click **Run** (`Cmd+R`). For physical iPhone testing, use [TestFlight](release.md).

Testing iOS Live Activity & Dynamic Island in Simulator:

1. Start a focus session in the app on an iPhone Simulator with Dynamic Island (such as `iPhone 18 Pro`).
2. Press `Shift+Cmd+H` to return to the Home Screen and inspect the compact Dynamic Island pill (long-press the pill to expand it).
3. Press `Cmd+L` to lock the Simulator and inspect the Lock Screen Live Activity banner. Tap it to reopen the active task's timer.

## Quality Gates

Every pull request and `main` push runs the required `verify` gate (`.github/workflows/ci.yml`), aggregating:

- **Repository & architecture checks (`repo-checks`)**: `actionlint`, repository hygiene, architecture boundaries, and complete English and Simplified Chinese catalog translations.
- **Apple native checks (`apple-checks`)**: strict SwiftLint, SwiftPM tests using Swift Build, and iOS and macOS builds with Swift warnings treated as errors. The macOS build compiles for Apple silicon and Intel, like the release archive. `scripts/check_build_warnings.py` also fails the build steps on any warning from other build tools, such as `appintentsmetadataprocessor` or `ld`.

Run the full local guardrail suite before opening a PR:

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

### Replay room shader and assets

`apple/Sources/YishiReplayRoom/DayReplay.metal` compiles with the app, so Xcode needs its Metal toolchain component. Run `scripts/ensure-metal-toolchain.sh` once per Xcode version. It downloads about 840 MB when the component is missing, taking the toolchain Apple serves for the selected Xcode, because Apple stops serving older toolchain builds. CI and the TestFlight workflow run the same script and fail when the download fails. The script logs the Xcode build and the installed toolchain version.

`scripts/day-replay/export.mjs` regenerates `apple/Sources/YishiReplayRoom/Assets` from the approved prototype page. The page is not in this repository.

### Shared Mac mini UI test lane

Run all local simulator and Mac UI automation through `scripts/ui_lane.py` from the repository root. The two platforms share one lock across worktrees. iOS runs require 30 GB free on the data volume and get a fresh iPhone 18 Pro on iOS 27.2. The lane waits for SpringBoard's initial notification source load before Xcode installs the app, then shuts down and deletes the simulator even when the run fails or is interrupted.

Waiting runs and `cleanup` get the lane in the order they joined. Add `--urgent` before `--` to put a run ahead of all normal waiters. It waits behind earlier urgent runs and never interrupts the run that holds the lane. A waiting command prints the holder, its own position and any hold each time one of them changes. `status` lists the queue in order.

Mac UI tests move the real pointer, so a `mac` run is on hold while a remote user is active on this Mac and for 10 minutes after that. It keeps its place, lets the runs behind it pass, and goes next once the hold ends. It also stays on hold when `pmset -g assertions` cannot be read. `--menu-bar-smoke` runs are not held. They fail while a remote user is active.

The full UI suites on the Mac mini and about how long they take:

| Suite | Tests | Time |
| --- | --- | --- |
| `iphone-full` | 142 | 63 min |
| `iphone-live-activity` | 4 | 9 min |
| `iphone-live-activity-zh` | 1 | 4 min |
| `iphone-health-denied` | 1 | 2 min |
| `mac-full` | 129 | 37 min |

These rules keep the suites at that length:

- A flow runs in full once, in English and light. Its Chinese and dark pass opens every page and state that the flow reaches and calls `attachPage` there. It does not repeat what the controls do. Other combinations of language and appearance need a reason of their own, such as a color rule for light only.
- `attachPage` keeps the picture and checks it. In Chinese it fails on English text, raw format strings and cut text. In dark mode it fails on flat light areas. Text that the test types itself goes to `writesOnPages`, and new Chinese demo titles go into the list in `YishiPageCheckUITests.swift`.
- Rules about time belong in `YishiCoreTests` or a Gherkin scenario with the manual clock. A UI test waits for a real timer only to prove delivery of a real alert, work in the background or recovery after the app ended. To show a timer state, start the app in it with `--demo-running-once=focus|paused|break|overrun|break-over`.
- `waitForExistence` and `waitForNonExistence` look at once in this target. The versions in XCTest wait a full second before their first look. `waitForExistence` also waits until the element stands still, because a press on a panel that is still sliding in is lost. `becomesTrue(within:_:)` does the same for other conditions.
- System questions and the zoom back into the app also lose a press during their animation, and the position of the element does not show it. Answer a system question with `answerIfAsked(within:)`, and call `letZoomEnd()` before the first press after the app comes back from the Home Screen, the Lock Screen or a banner.
- Checks that do not depend on each other share one app start. `YishiStepTestCase` names each step in its failures and gives the next step a fresh start after a failure.

Run the main iPhone UI suite with one test pass. The signed CloudKit suite uses a separate manual procedure. Run the isolated local cases below on fresh lane simulators.

```sh
python3 scripts/ui_lane.py ios --label iphone-full -- \
  -project apple/Yishi.xcodeproj -scheme YishiCloudSyncUITests \
  CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  -skip-testing:YishiCloudSyncUITests/YishiCloudSyncUITests \
  -skip-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testChineseLiveActivityWithLongTitle \
  -skip-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testLiveActivityShowsAutomaticBreakWhileBackgrounded \
  -skip-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testLiveActivityUpdatesOnTheLockScreen \
  -skip-testing:YishiCloudSyncUITests/YishiLiveActivityRecoveryUITests \
  -skip-testing:YishiCloudSyncUITests/YishiMindfulBreakUITests/testAuthorizationDenied test
```

Run the English Live Activity cases on a separate iPhone simulator. Lock Screen and Dynamic Island interactions can leave SpringBoard's animation wait pending across XCTest cases, allowing a subsequent task reminder banner to expire before XCTest presses it.

```sh
python3 scripts/ui_lane.py ios --label iphone-live-activity -- \
  -project apple/Yishi.xcodeproj -scheme YishiCloudSyncUITests \
  CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  -only-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testLiveActivityShowsAutomaticBreakWhileBackgrounded \
  -only-testing:YishiCloudSyncUITests/YishiFocusSettingsUITests/testLiveActivityUpdatesOnTheLockScreen \
  -only-testing:YishiCloudSyncUITests/YishiLiveActivityRecoveryUITests test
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

For menu bar evidence, build a dedicated Debug app with `YISHI_SEED_DEMO=MENU` and an isolated bundle suffix, then pass its path to `python3 scripts/ui_lane.py mac --label menu-bar --menu-bar-smoke APP`. The smoke test opens the native panel through the fixture command and captures the live status button's glyph and countdown offscreen. Set `YISHI_MENU_BAR_FOCUSED=1` for the English light fixtures and core interactions.

Each invocation prints its evidence path under `/tmp/yishi-evidence/<label>/<git short head>/`. Each run has its own folder with `xcodebuild.log`, its last 40 lines in `result-tail.log`, `summary.json`, and exported screenshots when XCTest produced them. The counts are null when Xcode supplies no readable test summary. The lane removes build products and the result bundle after extraction. Add `--keep-xcresult` before `--` to retain the bundle until cleanup.

```sh
python3 scripts/ui_lane.py status
python3 scripts/ui_lane.py cleanup --dry-run
python3 scripts/ui_lane.py cleanup
```

`status` reports data-volume space, the lane holder, simulators and evidence sizes. `cleanup` waits for the shared lane, shuts down and deletes leftover `Yishi*` simulators, and reports free space before and after. It skips bulk deletion of unavailable simulators when CoreSimulator lists any unavailable non-Yishi device. Both test runs and cleanup prune evidence older than three days, including bundles retained with `--keep-xcresult`. Place a `KEEP` marker file in a run directory to retain it, or in a label or Git head directory to retain all runs below it.

## Status

See the [development roadmap](roadmap.md) for delivery phases and exit criteria.
