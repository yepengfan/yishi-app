# Development Roadmap

This roadmap sequences **Next - 一事** (`yepengfan/yishi-app`) into six delivery phases (Phase 0 through Phase 5). The guiding principle is to get a fast, daily-usable execution loop running early so real task-bound Pomodoro ground truth accumulates before training, prompting, or evaluating AI duration estimation.

See [Architecture](architecture.md) for the locked system design and domain model.

## Phase Overview

| Phase | Focus | Primary Outcome |
| --- | --- | --- |
| Phase 0 | Foundation & Contracts | Shared domain schemas, monorepo layout, CDK four-stage deploy pipeline, telemetry baseline |
| Phase 1 | Core Execution Loop (v0 MVP) | Daily-usable iOS/macOS app + Serverless API collecting real Pomodoro duration data |
| Phase 2 | Budget Queues & Native Polish | Priority + time-budget queues with Pomodoro deduction, macOS menu bar & iOS Live Activity |
| Phase 3 | MCP Server Integration | Streamable HTTP MCP endpoint over the shared Python domain layer with auth & audit |
| Phase 4 | AI Duration Estimation & Offline Evals | Replay eval harness first, Baseline v0 vs. retrieval + LLM v1 (`P50`/`P80` + rationale) |
| Phase 5 | Online Monitoring & Feedback Loop | CloudWatch EMF dashboards/alarms and automated override/delta feedback into offline evals |

---

## Phase 0: Foundation, Domain Contracts & Deployment Pipeline

### Goals

- Lock canonical data contracts across Swift, Python, TypeScript CDK, and offline evals before writing feature code.
- Establish the monorepo structure, local quality gates, and secure AWS CDK deployment workflow.
- Put structured logging and CloudWatch EMF telemetry primitives in place from day one.

### Key Deliverables

- Canonical domain schemas and serialization contracts for `Task`, `FocusSession`, `EstimateEvent`, `BudgetQueue`, and `QueueItem`.
- Monorepo skeleton (`apple/`, `backend/`, `infra/`, `evals/`, `docs/`) with per-stack lint/test/typecheck entry points integrated into CI.
- AWS CDK (TypeScript) bootstrap and baseline stack following `yepengfan/.github-workflows/docs/cloud-deployment.md`: four-stage pipeline (`check-deployment-source` -> `check-deployment-trust` -> `plan` -> `apply`) with scoped GitHub OIDC trust and protected environment approval.
- Structured telemetry baseline: shared Python JSON logger with correlation IDs and CloudWatch EMF metric emission helpers.

### Exit Criteria

- All five domain schemas are versioned, documented, and validated by automated unit tests.
- CI runs lint/test checks cleanly across initialized packages.
- A non-production CDK stack completes a full `check-deployment-source` -> `check-deployment-trust` -> `plan` -> `apply` dry-run/deploy cycle using scoped OIDC without static AWS keys.
- Sample Lambda invocation emits verified structured JSON logs and CloudWatch EMF metrics.

---

## Phase 1: Daily-Usable Core Execution Loop (v0 MVP)

### Goals

- Deliver an end-to-end daily-usable planner and task-bound Pomodoro tracker on iOS and macOS.
- Replace manual urgency tagging with deterministic rule-based slack computation.
- Begin accumulating clean, real-world Pomodoro ground-truth duration data for every completed task.

### Key Deliverables

- AWS Serverless backend (API Gateway HTTP API + Python Lambda + DynamoDB) providing CRUD for `Task` and `FocusSession`, delta sync, and idempotent write handling.
- Shared Swift Package (`apple/`) implementing canonical models, rule-based urgency calculation (`(deadline - now) - remaining_estimate`), local offline cache, and durable outbound sync queue.
- Minimal native SwiftUI apps for iOS and macOS featuring:
  - Quick task capture with optional deadline, importance toggle, and manual duration estimate.
  - Eisenhower quadrant view and single-focus **"Next"** view.
  - Task-bound Pomodoro timer that logs `FocusSession` records and rolls `actual_minutes_spent` onto the task.

### Exit Criteria

- User can capture tasks, view quadrants and "Next", and run task-bound Pomodoro sessions smoothly on both iOS and macOS, including while offline with automatic sync on reconnect.
- Rule-based slack urgency calculation matches identically between the Python backend and the shared Swift Package (verified via shared test vectors).
- Completed Pomodoro sessions persist durably in DynamoDB and accurately roll up to task actual durations with zero duplicate writes under retry.

---

## Phase 2: Priority + Time-Budget Queues & Native Polish

### Goals

- Support recurring priority queues (such as reading) governed by daily or weekly time budgets.
- Elevate daily ergonomics with native Apple platform integrations that keep focus friction near zero.

### Key Deliverables

- Backend APIs and DynamoDB access patterns for `BudgetQueue` and `QueueItem`, including period rollover rules and atomic budget deduction when task-bound `FocusSession`s complete.
- Queue surfacing logic in the "Next" view that recommends top-priority queued items fitting the user's remaining period budget and available focus block.
- Native macOS polish: menu bar live Pomodoro timer and system-wide global quick-capture shortcut.
- Native iOS polish: Pomodoro Live Activity (Dynamic Island / Lock Screen) and Home/Lock Screen widgets showing the current "Next" task and budget progress.

### Exit Criteria

- A configured weekly or daily queue (e.g., Reading) automatically deducts completed Pomodoro durations from its active period budget and resets cleanly at period boundaries.
- macOS menu bar timer and global quick-capture work reliably without bringing the main window into focus.
- iOS Live Activity stays in sync with active Pomodoro state and completes/logs sessions cleanly across background transitions.

---

## Phase 3: MCP Server Integration

### Goals

- Enable external AI agents and workflows to read and act on `Next - 一事` safely through Model Context Protocol tools.
- Guarantee behavioral parity between native clients and MCP callers by routing through the same domain service layer.

### Key Deliverables

- Streamable HTTP MCP endpoint (`/mcp`) running on AWS Lambda (Python) over the shared domain service layer (no duplicated business rules).
- Scoped authentication and authorization for MCP clients with least-privilege tool access.
- Core MCP tools covering task lookup/capture/updates, "Next" task recommendation, focus session inspection/logging, and budget queue inspection/item management.
- End-to-end MCP tool call tracing, structured audit logging, and CloudWatch EMF metrics (per-tool call volume, latency, and error rates).

### Exit Criteria

- External MCP clients can authenticate and execute all core tools over Streamable HTTP against the live serverless backend.
- Mutations performed via MCP immediately reflect in iOS/macOS clients via normal sync with identical validation and concurrency guarantees.
- Every MCP tool invocation produces a correlated audit log entry and CloudWatch EMF metrics; unauthorized or malformed calls fail closed with clear diagnostics.

---

## Phase 4: AI Duration Estimation & Offline Evals

### Goals

- Build a rigorous offline replay evaluation harness *before* shipping LLM-based duration estimation.
- Ship personalized, grounded duration estimation (`P50`, `P80`, and rationale) using zero-idle-cost retrieval over personal task history.

### Key Deliverables

- Immutable archival pipeline writing `EstimateEvent` records and completed `Task`/`FocusSession` outcomes to S3.
- Offline replay eval harness (`evals/`) enforcing strict point-in-time evaluation (no future task leakage) and reporting:
  - Duration error: MAE and MAPE.
  - Uncertainty calibration: `P80` empirical coverage.
  - Downstream decision quality: urgency classification precision and recall against ground-truth actual durations.
  - Efficiency: latency (`P50`/`P95`) and cost per estimation.
- Statistical **Baseline v0** estimator (historical percentiles by queue/tag/global) benchmarked on the replay dataset.
- Event-driven **AI Estimator v1** (DynamoDB Streams / EventBridge -> async Python Lambda):
  - Lightweight personal task embeddings stored in S3 and searched in-memory in Lambda (no always-on vector DB).
  - Structured LLM output producing `predicted_p50_minutes`, `predicted_p80_minutes`, and concise rationale, recorded as an immutable `EstimateEvent`.
- Client UI surfacing `P50`/`P80` estimates, rationale, and one-tap user override.

### Exit Criteria

- Offline replay harness runs reproducibly from S3 snapshots and outputs full comparison reports (MAE, MAPE, `P80` coverage, urgency precision/recall, latency, cost).
- AI Estimator v1 demonstrably outperforms Baseline v0 on offline replay benchmarks within target latency and cost bounds before enabling in production.
- Async estimation never blocks interactive task capture, respects explicit user overrides, and archives every `EstimateEvent` immutably to S3.

---

## Phase 5: Online Monitoring & Feedback Loop

### Goals

- Maintain continuous visibility into production service health, AI cost, and estimation quality over time.
- Close the loop automatically so real-world user overrides and Pomodoro deltas improve future offline eval suites and estimator iterations.

### Key Deliverables

- CloudWatch EMF operational and ML quality metrics covering API/MCP latency and errors, AI token/USD spend, schema validation failures, user override rates, and realized post-completion accuracy (`MAE`, `MAPE`, `P80` coverage).
- CloudWatch Dashboards and Alarms for error/latency SLO breaches, daily AI cost limits, elevated override rates, and estimation quality drift.
- Automated feedback pipeline capturing user estimate overrides and completed Pomodoro actual-vs-estimated deltas into versioned S3 eval dataset slices.
- Documented review cadence and regression workflow for evaluating prompt, retrieval, or model updates against freshly accumulated slices.

### Exit Criteria

- CloudWatch dashboards display live operational and ML quality metrics, and test alerts fire correctly for cost, error, drift, and override-rate alarm conditions.
- New completed tasks and user overrides automatically appear in versioned S3 eval slices without manual data wrangling.
- At least one end-to-end model/prompt iteration is evaluated and verified through the closed offline-to-online loop.

---

## Near-Term Phase 0 Breakdown

Concrete, PR-sized milestones to kick off implementation cleanly:

1. **P0.1 - Domain Contracts & Shared Test Vectors**: Define canonical JSON schemas (and Pydantic/Swift contract definitions) for `Task`, `FocusSession`, `EstimateEvent`, `BudgetQueue`, and `QueueItem`, plus shared test vectors for slack-urgency classification, `active_estimate`/`active_estimate_source` precedence, and `BudgetQueue` period-rollover reads.
2. **P0.2 - Monorepo Skeleton & CI Checks**: Initialize minimal `apple/`, `backend/`, `infra/`, and `evals/` directories with reproducible local lint, typecheck, and unit test commands wired into `.github/workflows/ci.yml`.
3. **P0.3 - AWS CDK Bootstrap & Four-Stage Deployment Pipeline**: Scaffold `infra/` in TypeScript CDK with baseline stack resources and configure the `check-deployment-source` -> `check-deployment-trust` -> `plan` -> `apply` workflow with scoped OIDC trust and protected environment approval.
4. **P0.4 - Telemetry & EMF Baseline**: Implement the shared Python structured JSON logging, correlation context, and CloudWatch EMF metric utility with unit tests and a smoke-tested health Lambda.
