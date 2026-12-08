# CLAUDE.md

Follow [AGENTS.md](AGENTS.md) as the primary engineering rulebook for this repository.

Key references to enforce during implementation and PR review:

- [AGENTS.md](AGENTS.md): architecture layering (`YishiCore`, `YishiUI`, future `backend/`), testing requirements, and PR hygiene.
- [docs/design-system.md](docs/design-system.md): Apple-native iOS 26+ / macOS 26+ SwiftUI constitution, Palette D (`YishiPalette`), flow overrun contract, quiet AI rules, and the PR Design Review Checklist.
- [docs/architecture.md](docs/architecture.md): system architecture, canonical domain entities, urgency slack math, and observability/evals contract.
- [docs/roadmap.md](docs/roadmap.md): phased delivery plan (Phases 0-5).

When reviewing PRs, check architecture boundaries, every item in the PR Design Review Checklist in `docs/design-system.md`, deterministic test coverage for domain changes and bug fixes, and absence of em dashes (`U+2014`).
