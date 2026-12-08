# Architecture

This document defines the system architecture for **Next - 一事** (`yepengfan/yishi-app`).

## 1. Product & Engineering Goals

### Product Goals

- **Low-cognitive-load execution**: reduce planning friction to a single decision - what is the one right thing to do next?
- **Eisenhower quadrants backed by real time math**: separate explicit user importance from a derived urgency axis computed from deadlines and remaining effort.
- **Ground-truth Pomodoro tracking**: bind every focus session to a concrete task so actual effort is recorded passively during daily work.
- **AI duration estimation**: learn from personal historical task durations to estimate remaining effort (`P50` / `P80`) with clear rationale, while always letting the user override.
- **Priority + time-budget queues**: support ongoing recurring interests (such as reading) with daily or weekly time budgets that automatically deduct as Pomodoro sessions finish.
- **First-class agent interoperability**: expose tasks, focus sessions, and queues via Model Context Protocol (MCP) tools so external agents can inspect and act on the same source of truth.

### Engineering Goals

- **AI system design playground**: treat observability, online monitoring, offline replay evaluations, and feedback loops as core architecture rather than afterthoughts.
- **Zero-idle-cost personal operation**: use pure AWS Serverless primitives so idle infrastructure costs approach zero; avoid always-on clusters or managed vector databases.
- **Local-first responsiveness**: task capture and Pomodoro controls on iOS and macOS must feel instant even when offline.
- **Single domain service layer**: keep all business logic, validation, and authorization in one Python service layer shared by both the native client API and the MCP endpoint.
- **Explicit non-goals (v0-v1)**: multi-user collaboration, heavy project-management hierarchies (Gantt charts, sprint boards), and always-on search/vector clusters.

## 2. High-Level Architecture & Monorepo Layout

### System Context (C4 Level 1)

```mermaid
C4Context
    title System Context - Next - 一事

    Person(owner, "Owner", "Plans daily work, runs Pomodoro focus sessions, monitors metrics, and runs offline evals")
    System(yishi, "Next - 一事", "Personal low-cognitive-load planner with Pomodoro ground truth, AI duration estimation, budget queues, MCP tools, and evals")
    System_Ext(mcp_clients, "External MCP Clients", "AI agents such as Claude and Orca working with tasks, focus sessions, and queues")
    System_Ext(llm_provider, "External LLM Provider", "Generates structured P50/P80 duration estimates with rationale and task embeddings")

    Rel(owner, yishi, "Captures tasks, tracks Pomodoros, monitors metrics, runs evals", "iOS / macOS / AWS Console / CLI")
    Rel(owner, mcp_clients, "Delegates task lookup, capture, and queue workflows")
    Rel(mcp_clients, yishi, "Reads and mutates tasks, focus sessions, and queues", "Streamable HTTP / MCP")
    Rel(yishi, llm_provider, "Requests duration estimates, embeddings, and offline eval replays", "HTTPS / JSON")

    UpdateLayoutConfig($c4ShapeInRow="3", $c4BoundaryInRow="1")
```

### Container Architecture (C4 Level 2)

```mermaid
C4Container
    title Container Architecture - Next - 一事

    Person(owner, "Owner", "Plans daily work, tracks Pomodoros, monitors metrics, and runs evals")
    System_Ext(mcp_clients, "External MCP Clients", "AI agents such as Claude and Orca")
    System_Ext(llm_provider, "External LLM Provider", "LLM structured estimation and embedding API")

    System_Boundary(yishi, "Next - 一事") {
        Container(apple_clients, "iOS & macOS Clients", "SwiftUI, Shared Swift Package", "Offline-first task capture, quadrants, Next view, Pomodoro timer, local cache, and sync queue")
        Container(api_gw, "API Gateway", "Amazon API Gateway HTTP API", "Authenticated HTTPS ingress routing client API and Streamable HTTP /mcp traffic")
        Container(core_api_mcp, "Core API & MCP Lambda", "AWS Lambda / Python", "Client REST API and Streamable HTTP /mcp handlers sharing one Python domain service layer")
        ContainerDb(dynamodb, "Operational Store", "Amazon DynamoDB + Streams / EventBridge", "Zero-idle-cost tables and change-event streams for tasks, sessions, estimates, and queues")
        Container(ai_worker, "Async AI Estimator & Archival Lambda", "AWS Lambda / Python", "In-memory embedding retrieval, structured LLM P50/P80 estimation, and immutable S3 archival")
        ContainerDb(s3_archive, "Eval & Embedding Archive", "Amazon S3", "Immutable date-partitioned EstimateEvent/session snapshots and lightweight personal task embeddings")
        Container(cloudwatch, "Monitoring & Alarms", "Amazon CloudWatch (JSON Logs / EMF)", "Dashboards and alarms for API/MCP SLOs, AI spend, override rate, and estimation drift")
        Container(eval_harness, "Offline Eval Harness", "Python CLI (evals/)", "Point-in-time replay benchmarks (Baseline v0 vs. AI v1) for MAE/MAPE, P80 coverage, urgency P/R, latency, and cost")
    }

    Rel(owner, apple_clients, "Captures tasks, runs Pomodoros, views Next and queues", "iOS / macOS UI")
    Rel(owner, mcp_clients, "Delegates planning and task workflows")
    Rel(owner, cloudwatch, "Monitors SLOs, AI cost, and drift alarms", "AWS Console")
    Rel(owner, eval_harness, "Runs replay benchmarks and compares estimators", "CLI")

    Rel(apple_clients, api_gw, "Syncs tasks, sessions, and queues", "HTTPS / JSON")
    Rel(mcp_clients, api_gw, "Invokes MCP tools", "Streamable HTTP /mcp")
    Rel(api_gw, core_api_mcp, "Authenticates and routes requests", "Lambda Proxy")
    Rel(core_api_mcp, dynamodb, "Reads and writes domain entities", "DynamoDB API")
    Rel(dynamodb, ai_worker, "Triggers async estimation, embeddings, and archival", "Streams / EventBridge")
    Rel(ai_worker, dynamodb, "Writes EstimateEvents and updates task estimates", "DynamoDB API")
    Rel(ai_worker, s3_archive, "Reads/writes personal embeddings and archives snapshots", "S3 API")
    Rel(ai_worker, llm_provider, "Requests structured P50/P80 estimates and embeddings", "HTTPS / JSON")
    Rel(core_api_mcp, cloudwatch, "Emits structured logs, audit events, and EMF metrics", "CloudWatch Logs / EMF")
    Rel(ai_worker, cloudwatch, "Emits estimation latency, cost, and realized quality metrics", "CloudWatch Logs / EMF")
    Rel(eval_harness, s3_archive, "Reads immutable point-in-time replay datasets", "S3 API")
    Rel(eval_harness, llm_provider, "Replays candidate prompts, models, and embeddings", "HTTPS / JSON")

    UpdateLayoutConfig($c4ShapeInRow="3", $c4BoundaryInRow="1")
```

### Component Responsibilities

- **Clients (`apple/`)**: Native SwiftUI applications for iOS and macOS built on a shared Swift Package. The shared package owns canonical client models, slack-based urgency computation for instant UI updates, a local offline cache, and an idempotent outbound sync queue so quick-capture and Pomodoro timers never wait on network round-trips.
- **Backend (`backend/`)**: Python AWS Lambda functions fronted by Amazon API Gateway HTTP API. Both the native client REST API and the Streamable HTTP MCP server (`/mcp`) invoke the same Python domain service layer so invariants, urgency rules, budget deductions, and audit logging never diverge.
- **Infrastructure (`infra/`)**: AWS CDK (TypeScript) defining compute, storage, event triggers, IAM roles, CloudWatch dashboards/alarms, and OIDC deployment roles.
- **Evaluations (`evals/`)**: Offline replay harness, baseline statistical estimators, prompt/model evaluation configs, and scoring reports driven by immutable S3 snapshots.
- **Documentation (`docs/`)**: Architecture, roadmap, and design records.

### Monorepo Layout

```text
yishi-app/
├── apple/                  # Native iOS & macOS SwiftUI apps + shared core Swift Package
├── backend/                # Python domain service layer, client API, MCP endpoint, async workers
├── infra/                  # AWS CDK (TypeScript) stacks and environment config
├── evals/                  # Offline replay harness, baselines, metrics, and eval reports
├── docs/                   # Architecture, roadmap, and engineering design docs
└── .github/workflows/      # CI validation, Claude Review, and four-stage CDK deployment
```

## 3. Core Domain Entities & Urgency-Axis Slack Logic

### Core Domain Entities

All client, API, MCP, and eval layers share five canonical entities:

| Entity | Role | Key Fields |
| --- | --- | --- |
| `Task` | Unit of actionable work | `task_id`, `title`, `notes` (optional), `status` (`inbox`, `active`, `completed`, `archived`), `importance` (`high`, `normal`), `deadline_at` (optional), `user_override_minutes` (optional), `estimated_minutes_p50` (optional), `estimated_minutes_p80` (optional), `model_estimate_source` (optional: `ai_v1`, `baseline_v0`), `actual_minutes_spent`, `tags`, `version`, `created_at`, `updated_at`, `completed_at` (optional) |
| `FocusSession` | Task-bound Pomodoro record providing ground-truth duration | `session_id`, `task_id`, `queue_id` (optional), `started_at`, `ended_at` (optional while active), `planned_minutes`, `actual_minutes` (optional while active), `outcome` (optional while active: `completed`, `interrupted`, `abandoned`), `client_device`, `idempotency_key` |
| `EstimateEvent` | Immutable append-only record of every estimate or user override change | Common required: `event_id`, `task_id`, `created_at`, `event_type` (`estimate`, `override_set`, `override_cleared`). Optional/typed: `override_minutes`, `estimator_version`, `input_snapshot`, `predicted_p50_minutes`, `predicted_p80_minutes`, `rationale`, `retrieved_task_ids`, `model_id`, `prompt_version`, `latency_ms`, `input_tokens`, `output_tokens`, `estimated_cost_usd` |
| `BudgetQueue` | Recurring priority queue governed by a rolling time budget | `queue_id`, `name`, `budget_period` (`daily`, `weekly`), `budget_minutes`, `timezone`, `current_period_key` (optional until first session), `period_spent_minutes`, `active`, `created_at`, `updated_at` |
| `QueueItem` | Ordered entry linking a `Task` into a `BudgetQueue` | `item_id`, `queue_id`, `task_id`, `priority_rank`, `status` (`queued`, `active`, `completed`, `dropped`), `added_at`, `completed_at` (optional) |

Design notes:

- **Task-bound focus sessions & period-safe budget deduction**: Every `FocusSession` references a `Task`. When a `Task` belongs to a `BudgetQueue` via a `QueueItem`, finishing a `FocusSession` atomically rolls `actual_minutes` into `Task.actual_minutes_spent` and attributes budget deduction to the period key derived from `FocusSession.ended_at` in the queue's `timezone` (e.g., `YYYY-MM-DD` for `daily`, ISO week `YYYY-Www` for `weekly`) rather than server sync time. If `BudgetQueue.current_period_key` is null or older than the session's period key, the conditional DynamoDB write atomically rolls `current_period_key` forward and sets `period_spent_minutes` to that session's `actual_minutes`; if it matches, it increments `period_spent_minutes`; if an offline session syncs late for an already-closed prior period, it still updates `Task.actual_minutes_spent` without mutating the current period's counter. On read (in both the Python backend and the shared Swift Package), readers derive the active period key for `now` in the queue's `timezone`: whenever `current_period_key` is null or older than the active period key, effective spent minutes are treated as `0` (`remaining_budget_minutes = budget_minutes`) without requiring a write or scheduled reset job.
- **Immutable `EstimateEvent` log & explicit user overrides**: Estimates are never overwritten in place, and schema requirements are discriminated by `event_type`:
  - `estimate`: requires `estimator_version`, `input_snapshot`, `predicted_p50_minutes`, `predicted_p80_minutes`, and `rationale` (with `override_minutes = null`), and updates `Task.estimated_minutes_p50`, `Task.estimated_minutes_p80`, and `Task.model_estimate_source`. LLM telemetry fields (`retrieved_task_ids`, `model_id`, `prompt_version`, `latency_ms`, `input_tokens`, `output_tokens`, `estimated_cost_usd`) are populated only for LLM-backed estimators (e.g., `ai_v1`) and left `null` for `baseline_v0`.
  - `override_set`: requires `override_minutes` (leaving prediction and LLM telemetry fields `null`). Manual duration entry (including Phase 1 capture) sets `Task.user_override_minutes` and appends `override_set` without erasing `estimated_minutes_p50`, `estimated_minutes_p80`, or `model_estimate_source` - preserving exact provenance for offline replay and override-rate metrics.
  - `override_cleared`: requires only the common fields (`event_id`, `task_id`, `created_at`, `event_type`), with all optional payload fields `null`. An explicit "clear override" action sets `Task.user_override_minutes` to `null` and appends `override_cleared`. An explicit user-triggered AI re-estimation clears `Task.user_override_minutes` to `null` (appending `override_cleared` when an override was set) and enqueues the async estimation worker; while that async run is pending, `active_estimate` falls back deterministically to the existing model estimate (if present) or `default_minutes`, and switches to the new estimate once the worker writes the `estimate` event and updates `Task`.
- **Offline sync safety**: Client writes carry an `idempotency_key` and optimistic concurrency `version` so retries from the mobile/desktop sync queue are safe and conflicts are explicit.

### Urgency-Axis Slack Logic

Instead of asking the user to manually tag urgency and maintain it as deadlines approach, urgency is derived continuously from slack:

```text
active_estimate        = user_override_minutes ?? estimated_minutes_p80 ?? estimated_minutes_p50 ?? default_minutes
active_estimate_source = user_override_minutes != null
                         ? "user_override"
                         : ((estimated_minutes_p80 != null || estimated_minutes_p50 != null)
                            ? model_estimate_source
                            : "default")
remaining_minutes      = max(0, active_estimate - actual_minutes_spent)
time_to_deadline       = deadline_at - now
slack_minutes          = time_to_deadline - remaining_minutes
```

Classification rules (starting rule-based in Phase 1, with AI refining `estimated_minutes_p50` / `estimated_minutes_p80` in Phase 4):

- **No deadline**: defaults to `not_urgent`. Items can still surface into the focus view through explicit `high` importance or an active `BudgetQueue` with remaining period budget.
- **`slack_minutes <= 0` (critical / overdue)**: classified as `urgent` (critical tier); signals the task must start immediately or be re-scoped/rescheduled.
- **`0 < slack_minutes <= urgent_slack_threshold`**: classified as `urgent`. The threshold is configurable (for example, a rolling window such as 24-48 hours of calendar or working-hour slack).
- **`slack_minutes > urgent_slack_threshold`**: classified as `not_urgent`.

Using `P80` (when available and not overridden by `user_override_minutes`) as the default planning estimate biases urgency toward protecting deadlines against optimistic underestimation, while still displaying `P50` as expected effort.

### Quadrants & Single-Focus "Next" View

- **Eisenhower Quadrants**: plot explicit `importance` (`high` / `normal`) against derived `urgency` (`urgent` / `not_urgent`).
- **"Next" View**: surfaces one primary candidate at a time using a deterministic tier order:
  1. **Urgent + Important**: ordered by lowest `slack_minutes` (overdue/critical first).
  2. **Urgent + Normal**: ordered by lowest `slack_minutes` (ensuring overdue or soon-due normal-importance tasks are surfaced rather than silently dropped).
  3. **Important + Not Urgent & Active `BudgetQueue` Items**: important non-urgent tasks alongside top-priority queued items whose estimated effort fits the user's current available focus block and remaining period budget.
  4. **Not Urgent + Normal**: surfaced only when higher tiers are empty (or selected manually from the quadrant view).

## 4. AWS Serverless Design

### API & Compute Layer

- **Amazon API Gateway (HTTP API)**: low-cost, low-latency HTTPS ingress with scoped authentication for Apple clients and MCP clients.
- **AWS Lambda (Python)**:
  - **Core API & MCP Lambda**: hosts both the client REST API (task CRUD, Pomodoro lifecycle, queue management, delta sync) and the Streamable HTTP MCP endpoint (`/mcp`) over one shared Python domain service layer (deployable as a single Lambda or route-split Lambdas from the same codebase) so validation, authz, idempotency, and telemetry never diverge.
  - **Async AI Estimator & Archival Lambda**: processes DynamoDB Streams / EventBridge events for AI duration estimation, personal embedding updates, and immutable S3 archival without adding latency to interactive writes.

### Storage & Event-Driven Flow

- **Amazon DynamoDB (On-Demand)**: primary operational datastore with zero idle cost. Tables and GSIs are modeled for core access patterns: active tasks by status/deadline, focus sessions by task and time window, queue items by `queue_id` + `priority_rank`, and recent `EstimateEvent` lookups by `task_id`.
- **DynamoDB Streams + Amazon EventBridge**:
  - Task creation or meaningful edits trigger async AI duration estimation (skipped while `user_override_minutes` is set, unless the user explicitly clears the override or requests re-estimation).
  - Completed `FocusSession`s trigger budget/task rollups and completion events.
  - Every `EstimateEvent` and completed task/session outcome is archived asynchronously to **Amazon S3** (date-partitioned JSONL/Parquet) as the immutable source of truth for offline evaluations.

### Lightweight Personal Embedding Retrieval

To retrieve similar historical tasks for duration estimation without paying for an always-on vector cluster (such as OpenSearch Serverless or an idle vector database instance):

1. When a task completes with ground-truth Pomodoro duration, an async Lambda computes a compact embedding vector from the task's normalized text and metadata.
2. Personal task embeddings and compact summary metadata are stored in **Amazon S3** as a lightweight versioned index artifact.
3. During async estimation, the estimation Lambda loads the S3 embedding bundle (cached in memory / `/tmp` across warm invocations) and performs exact cosine similarity in-memory to select top-K similar completed tasks with their actual durations.
4. For personal task volumes (hundreds to tens of thousands of tasks), in-memory similarity search completes in milliseconds at negligible compute and storage cost, with a clean abstraction boundary if scale ever requires an external index later.

### Infrastructure & Deployment Standard (`infra/`)

- **AWS CDK (TypeScript)** defines all cloud resources, least-privilege IAM policies, DynamoDB schemas, event subscriptions, S3 lifecycle policies, and CloudWatch alarms.
- **Deployment Pipeline**: follows the organization standard in `yepengfan/.github-workflows/docs/cloud-deployment.md`:
  1. `check-deployment-source` - verify trusted branch/workflow source.
  2. `check-deployment-trust` - validate scoped OIDC role and deployment policy.
  3. `plan` - run CDK synth/diff with read-only planning permissions.
  4. `apply` - deploy changes through a protected GitHub environment requiring explicit approval.
- No long-lived AWS access keys are stored in GitHub; all CI/CD cloud access uses short-lived scoped OIDC tokens.

## 5. Observability & Evals Design

### Online Telemetry & Monitoring

- **Structured JSON Logging**: every Lambda invocation logs structured JSON with correlation fields (`request_id`, `trace_id`, `task_id`, `session_id`, `estimator_version`, `mcp_tool_name`).
- **CloudWatch Embedded Metric Format (EMF)**: emitted directly in Lambda logs to publish custom CloudWatch metrics with zero extra agent overhead:
  - **Service & MCP health**: request count, latency (`P50` / `P95` / `P99`), 4xx/5xx error rates, offline sync conflict count, MCP tool call latency and error rate, and audit trail events.
  - **AI estimation health**: estimation latency, prompt/completion token counts, estimated USD cost per call and per day, structured-output parse/validation failure rate, and user override rate.
  - **Realized estimation quality**: computed asynchronously when tasks complete - absolute error (`|actual - predicted_p50|`), percentage error, and `P80` coverage (`actual <= predicted_p80`).
- **Dashboards & Alarms**: CloudWatch dashboards track API/MCP SLOs and AI quality trends; alarms alert on error spikes, daily cost threshold breaches, rising user override rates, and estimation drift (degrading MAE/MAPE or `P80` coverage).

### Offline Replay & Evaluation Contract (`evals/`)

AI estimation changes are gated by an offline replay harness built before shipping LLM estimation to production:

- **Point-in-Time Replay Dataset**: constructed from S3-archived immutable `EstimateEvent`s joined with ground-truth completed `Task` + `FocusSession` durations. For any task evaluated at timestamp `T`, retrieval and baseline statistics are strictly restricted to tasks completed before `T` to prevent temporal data leakage.
- **Standard Evaluation Metrics**:
  - **Duration accuracy**: Mean Absolute Error (MAE in minutes) and Mean Absolute Percentage Error (MAPE).
  - **Uncertainty calibration**: `P80` empirical coverage (target: ~80% of tasks finish within `predicted_p80`, without trivial over-estimation).
  - **Downstream urgency quality**: precision and recall of urgent vs. not-urgent classification comparing slack computed from predicted duration against slack computed from actual duration.
  - **Operational efficiency**: end-to-end estimation latency (`P50` / `P95`) and average USD cost per estimate.
- **Baseline & Rollout Gate**: every prompt, retrieval, or model change is benchmarked against a deterministic statistical **Baseline v0** (historical percentiles grouped by queue/tag/global) and the current production estimator. Only candidates that beat the baseline on accuracy/calibration within latency and cost budgets are promoted.
- **Closed Feedback Loop**: production user overrides and realized Pomodoro deltas (`actual - predicted`) are continuously archived to S3 and promoted into versioned offline eval slices so recurring failure modes become permanent regression tests.
