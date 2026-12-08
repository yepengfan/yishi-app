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

## Status

Repository bootstrap, CI/review foundation, architecture, and Phase 0-5 roadmap are in place. Phase 0 planning and foundation setup (domain contracts, monorepo skeleton, CDK deployment pipeline, and telemetry baseline) are underway.
