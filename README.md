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
- [Development Roadmap](docs/roadmap.md): phased delivery plan (Phases 0-5) with goals, deliverables, exit criteria, and near-term Phase 0 breakdown.

## Apple App (`apple/`)

The native macOS 26+ / iOS 26+ SwiftUI Pomodoro vertical slice lives in `apple/` (`YishiCore`, `YishiUI`, the SwiftPM `YishiApp` executable, and the thin multiplatform `apple/Yishi.xcodeproj` host).

Run unit tests or launch on macOS from the command line:

```sh
swift test --package-path apple
swift run --package-path apple YishiApp
```

Run on a physical iPhone (or iOS Simulator / macOS) via Xcode:

1. Run `open apple/Yishi.xcodeproj`.
2. Select the `Yishi` target -> **Signing & Capabilities** -> pick your Apple ID / Team.
3. Choose your paired iPhone (or Simulator / My Mac) in the scheme destination bar and click **Run** (`Cmd+R`).

## Status

Repository bootstrap, CI/review foundation, architecture, Phase 0-5 roadmap, and the pure Apple-native SwiftUI Pomodoro v0 vertical slice (`apple/`) are in place.
