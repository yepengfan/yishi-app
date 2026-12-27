# CLAUDE.md

Follow [AGENTS.md](AGENTS.md) as the primary engineering rulebook for this repository.

Key references to enforce during implementation and PR review:

- [AGENTS.md](AGENTS.md): architecture layering (`YishiCore`, `YishiUI`, future `backend/`), strict TDD (`Red -> Green -> Refactor`), BDD Gherkin specifications under `specs/features/*.feature` executed via `YishiBDDTests`, and PR hygiene.
- [docs/design-system.md](docs/design-system.md): Apple-native iOS/iPadOS 27+ / macOS 26+ SwiftUI constitution, Palette D (`YishiPalette`), flow overrun contract, quiet AI rules, and the PR Design Review Checklist.
- [docs/architecture.md](docs/architecture.md): system architecture, canonical domain entities, urgency slack math, and observability/evals contract.
- [docs/roadmap.md](docs/roadmap.md): what is shipped, the direction, and the next phases with exit criteria.

When reviewing PRs, check architecture boundaries, every item in the PR Design Review Checklist in `docs/design-system.md`, strict TDD/BDD coverage (`YishiCoreTests` and `specs/features/*.feature` bound in `YishiBDDTests`), and absence of em dashes (`U+2014`).
