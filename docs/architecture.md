# Architecture

This document defines the system architecture for **一事** (`yepengfan/yishi-app`).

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
%%{init: {'flowchart': {'nodeSpacing': 36, 'rankSpacing': 42}}}%%
flowchart LR
    owner["<b>Owner</b><br/>[Person]<br/>Plans & tracks work"]:::person
    mcp_clients["<b>MCP Clients</b><br/>[External System]<br/>Claude & Orca agents"]:::external
    yishi["<b>一事</b><br/>[Software System]<br/>Planner, Pomodoro,<br/>AI & MCP"]:::system
    llm_provider["<b>LLM Provider</b><br/>[External System]<br/>P50/P80 & embeddings"]:::external
    icloud["<b>iCloud</b><br/>[External System]<br/>Private device sync"]:::external

    owner -->|"Apps / CLI"| yishi
    owner -->|"Delegates"| mcp_clients
    mcp_clients -->|"MCP"| yishi
    yishi -->|"HTTPS"| llm_provider
    yishi -->|"CloudKit"| icloud

    classDef person fill:#08427B,stroke:#052E56,color:#FFFFFF,stroke-width:1.5px
    classDef system fill:#1168BD,stroke:#0B4884,color:#FFFFFF,stroke-width:1.5px
    classDef external fill:#6B7280,stroke:#4B5563,color:#FFFFFF,stroke-width:1.5px
```

### Container Architecture (C4 Level 2)

```mermaid
%%{init: {'flowchart': {'nodeSpacing': 24, 'rankSpacing': 22, 'padding': 10}}}%%
flowchart LR
    owner["<b>Owner</b><br/>[Person]<br/>Daily work<br/>& evals"]:::person
    mcp_clients["<b>MCP Clients</b><br/>[External]<br/>Claude &<br/>Orca"]:::external

    subgraph yishi["一事 [Software System]"]
        direction LR
        apple_clients["<b>iOS & macOS</b><br/>[Container]<br/>SwiftUI cache<br/>& Pomodoro"]:::container
        api_gw["<b>API Gateway</b><br/>[Container]<br/>AWS HTTP API<br/>& auth"]:::container
        core_api_mcp["<b>Core API / MCP</b><br/>[Container]<br/>Python Lambda<br/>shared domain"]:::container
        dynamodb[("<b>Operational DB</b><br/>[Container]<br/>DynamoDB +<br/>Streams")]:::datastore
        cloudwatch["<b>Monitoring</b><br/>[Container]<br/>CloudWatch<br/>EMF & alarms"]:::container
        ai_worker["<b>Async AI</b><br/>[Container]<br/>Python Lambda<br/>P50/P80 & S3"]:::container
        s3_archive[("<b>Eval Archive</b><br/>[Container]<br/>Amazon S3<br/>logs & vectors")]:::datastore
        eval_harness["<b>Offline Evals</b><br/>[Container]<br/>Python CLI<br/>v0 vs AI v1"]:::container
    end

    llm_provider["<b>LLM Provider</b><br/>[External]<br/>P50/P80 &<br/>embeddings"]:::external
    cloudkit["<b>CloudKit</b><br/>[External]<br/>Private database"]:::external

    owner -->|"Apps"| apple_clients
    owner -->|"Agents"| mcp_clients
    apple_clients -->|"HTTPS"| api_gw
    apple_clients -->|"CKSyncEngine"| cloudkit
    mcp_clients -->|"MCP"| api_gw
    api_gw -->|"Proxy"| core_api_mcp

    core_api_mcp -->|"DynamoDB"| dynamodb
    core_api_mcp -->|"EMF"| cloudwatch

    dynamodb -->|"Streams"| ai_worker
    ai_worker -->|"Estimates"| dynamodb
    ai_worker -->|"EMF"| cloudwatch
    ai_worker -->|"S3"| s3_archive
    ai_worker -->|"HTTPS"| llm_provider

    eval_harness -->|"S3"| s3_archive
    eval_harness -->|"HTTPS"| llm_provider

    classDef person fill:#08427B,stroke:#052E56,color:#FFFFFF,stroke-width:1.5px
    classDef container fill:#438DD5,stroke:#2E6295,color:#FFFFFF,stroke-width:1.5px
    classDef datastore fill:#438DD5,stroke:#2E6295,color:#FFFFFF,stroke-width:1.5px
    classDef external fill:#6B7280,stroke:#4B5563,color:#FFFFFF,stroke-width:1.5px
    style yishi fill:none,stroke:#1168BD,stroke-width:1.5px,stroke-dasharray:6 4,color:#1168BD
```

### Component Responsibilities

- **Clients (`apple/`)**: Native SwiftUI applications for iOS and macOS built on a shared Swift Package. YishiCore owns canonical client models and local-first domain state. YishiSync owns CloudKit transport and an atomic snapshot and outbox so quick capture and Pomodoro timers can run offline.
- **Backend (`backend/`)**: Python AWS Lambda functions fronted by Amazon API Gateway HTTP API. Both the native client REST API and the Streamable HTTP MCP server (`/mcp`) invoke the same Python domain service layer so invariants, urgency rules, budget deductions, and audit logging never diverge.
- **Infrastructure (`infra/`)**: AWS CDK (TypeScript) defining compute, storage, event triggers, IAM roles, CloudWatch dashboards/alarms, and OIDC deployment roles.
- **Evaluations (`evals/`)**: Offline replay harness, baseline statistical estimators, prompt/model evaluation configs, and scoring reports driven by immutable S3 snapshots.
- **Documentation (`docs/`)**: Architecture, roadmap, and design records.

### End of a timer while the app is suspended

`PomodoroEngine.timerProjection` ends Break over ten minutes after the break. The app, menu bar, and widgets read that rule for any moment. A Live Activity changes only while the app runs or after a push, because [`end(_:dismissalPolicy:)`](https://developer.apple.com/documentation/activitykit/activity/end(_:dismissalpolicy:)) takes no future end. When the app goes to the background, `TimerCloseRefresh` therefore asks for a background app refresh no earlier than the end of Break over. iOS chooses the moment. Until then the Live Activity keeps showing Break over, and opening the app ends it at once.

### Apple client sync

```mermaid
flowchart LR
    subgraph client["iOS / macOS [Container]"]
        host["App host [Component]<br/>Wires service to UI"]
        core["YishiCore [Component]<br/>Pomodoro engine and store protocol"]
        sync["YishiSync [Component]<br/>Record mapping, replica, CKSyncEngine delegate"]
        local[("Local snapshot + outbox<br/>[Atomic JSON document]")]
        host --> core
        host --> sync
        sync -->|"Implements store protocol"| core
        sync <-->|"Atomic reads and writes"| local
    end
    sync <-->|"Incremental record and zone changes"| cloud[("CloudKit [External]<br/>Private database / Yishi zone")]
```

The `Yishi` custom zone holds five record types. Stable, type-prefixed UUIDs identify records
across upgrades and retries. A `Task` has planning and completion fields. Each `TaskStep` stores
a reference to its owner (a task or a queue item), an optional parent step ID, title, notes,
completion flag, and order among its siblings, so steps nest at any depth. Checklist writes sync
independently. Deleting an owner, a queue item's queue, or a parent step tombstones every step
below it, and the replica repeats that sweep after each merge so sync conflicts never leave
orphans. A step whose parent has not arrived yet stays hidden until it does. A step with
child steps is checked exactly when all of them are. Checking the last open child checks
its parent, and checking a parent checks its children. Unchecking or adding an open child
reopens the parent. Deleting, indenting or outdenting a step re-applies the rule up to the
top level, and a step left without children keeps its own check. Undoing a check
re-applies the rule too, and adding, deleting, indenting or outdenting a step drops the
pending undo. A `Queue` stores
its configuration. A queue with its budget disabled keeps the saved daily or weekly
cadence and duration alongside a flag in the existing JSON payload. Older clients
display the saved budget and preserve the flag when patching the server record.
Each `QueueItem` stores its queue ID, order, title, notes, completion,
and any carried-over time. A `FocusSession` stores the settled interval, actual
duration, its pauses, and task or queue item IDs. Its end can be corrected later, which
syncs as a newer edit of the same record. Active sessions, selection, dial adjustments,
calendar filters, and the in-memory `--seed-demo` store stay on the current device.

The focus length, break length, and end-of-focus behavior sync through
`NSUbiquitousKeyValueStore`, with each field cached in local `UserDefaults`.
The bundle identifier and CloudKit environment namespace keep Dev and production
preferences isolated. An active focus block captures its end behavior and automatic
break length when it starts.

Task deadlines share the existing `deadline` field. Timed deadlines are absolute instants.
All-day deadlines use a UTC civil-day anchor and count as the end of that day in the device
calendar for urgency. The task payload adds `isDueAllDay` and an optional `reminder`; older
payloads keep their timed deadlines and have no reminder. Each device reconciles its own
local notification requests using a stable identifier derived from the task UUID.

A reminder can be postponed for 10 minutes from its notification. The pending system request is the only record of
this: it carries the task, its date and the new time, so it works while the app is not running and after a restart,
and nothing is written to the task or synced. Each reconciliation keeps the new time until the task is completed or
deleted, or its date or reminder changes.

The focus-over and break-over alerts are Time Sensitive notifications, so they can break through Focus
and Do Not Disturb where the system's own switches allow it. Task reminders keep the default `active`
level. The app has no setting for this. Do Not Disturb has its own Time Sensitive Notifications switch,
which is off on a new iOS 27.2 simulator. The alerts stay silent in Do Not Disturb until the person turns it on.

The Today task group reads an optional position from the existing Task payload. Each position
uses a local civil-day key and an index. The client applies positions for its current day,
then appends unpositioned due-today and overdue tasks in automatic order. Reordering updates
every task in the group so the existing timestamp and revision merge settles concurrent edits.
Restoring automatic order clears that day's positions. This uses the existing CloudKit schema.

The task that stands first derives from the task visits in existing sync history. A visit is a run of
blocks on one task on one day, and it counts only with at least one minute of focus in total, so a
wrong tap changes nothing. `PlanningListGroups.prioritizingResume(after:calendar:)` is the one rule
for the Tasks page, the widgets and the Mac menu bar. It leaves out visits to tasks that are in Later,
takes the calendar day of the newest visit left, and picks that day's newest visit to a task in the
main list. Visits to completed and deleted tasks count for the day, so the rule never looks at an
earlier one. `PlanningHistory` sorts the blocks once after each change, and each reading stops at the
start of that day. The widget snapshot carries the same visits, so its timeline applies the rule on
later days too, when a task leaves Later. It also carries the scheduled focus end and its current task
position, so a timeline refresh can reflect the stop while the app sleeps.

The snapshot also holds the last 48 hours of focus sessions and the active session. The Today widget
projects them with `ScheduleDay`, the model behind the Schedule page, so its blocks and totals match
the page for the same day. `ScheduleDay` splits time at midnight and gives the completion to the day a
session ends. A session that ends exactly at midnight belongs to the day before, and an earlier day
shows its own minutes as partial effort. One timeline runs to midnight with an entry every 15 minutes,
and every 5 minutes for the first hour of a running block. The all-done picture changes with these entries.
`FocusDayStrip` holds the geometry of the strip, which the Lock Screen circle bends into a ring.

A task completed in a widget keeps its row for 3 seconds (`TaskWidgetLeaving`). Another completion in that time
starts the 3 seconds again for all rows, and they leave together. The one snapshot written by a
tap holds the rows, the time they leave, the order of the list before the tap and the next date of a repeating task,
which stays hidden until then. So the timeline already contains the entry without the row, and no second reload is
needed for it. `tasks` holds only open tasks, as before, so an earlier version still reads the file. The engine keeps
the undo notice of the completion in memory for a second tap. Nothing of this syncs. The system needs over a second
to draw a full day of entries, so the Today timeline has the 15-minute entries for one hour only while a row is
leaving, and loads the rest of the day after that hour. This costs at most one more reload per completed task, and
completions within one hour share one.

Every changed snapshot is written to the shared file, but the widgets reload only for a change they show.
The radar position moves with time and the widget works it out itself, so it does not count. A new
order or quadrant does.

A repeating all-day task finds its next date from the day it was completed on the device, in the time zone
the device has at that moment. A timed task keeps the time zone in which its rule was made.

Stopping a paused timer records the block up to the pause, so the Schedule page, Replay Day and the queue
budget count it when the work happened. A pause that was resumed stays inside the recorded interval.

A session keeps the time span of each such pause in the optional key `pauses`, so a corrected end counts only the
time that ran before it. Records from before this key keep only the total of their pauses, and earlier versions ignore the key.

The store commits entity-level changes and their pending revisions with each local snapshot.
CKSyncEngine persists its cursor in the same document and fetches changes incrementally.
While the app is running, an incremental catch-up checks the private database every 45 seconds
for changes that missed a push. Its cursors are committed with the imported records.
First sync merges the union of UUIDs. For conflicting edits of the same UUID, the most recent
modification timestamp wins, with a revision UUID breaking ties. A tombstone wins against any
edit and stays in the zone to protect against devices that have been offline. Outbound saves
read and patch the current server record using its change tag. The mapping retains newer
fields and keeps the higher schema version. A disk-write failure pauses the sync engine so it can
retry from the last durable cursor. Sync resumes when the same iCloud account returns. The
local store stays available if iCloud is signed out or the active account changes.
Removing the iCloud zone clears synced entities, their pending changes, and every dated copy of a
damaged data file on the device.
An iCloud encrypted-data reset is recoverable, so it recreates the zone from the local replica.

#### Data file safety

`FocusStoreFile` is the only owner of a data file, for `LocalFocusStore` and for the sync store.
`FocusStorageStatus` reports what it found, and the host logs it with codes and counts only.

- **The file is there but cannot be opened**, for example before the first unlock: the engine takes no
  change, sync does not start, and widgets, reminders and the Live Activity stay as they are. The app
  tries again when protected data becomes available, when it is active, and on the next widget or
  reminder action. Only on an unlocked device with the app open, after three seconds, the closed file
  moves to a dated name and the app starts without it.
- **The content cannot be read in full**, because of damage or a value from a newer version: before
  the first write the original bytes are copied to `<name>.damaged-<UTC date>.json`. At most three
  copies stay. Every readable record is kept. Intact records with an unknown value stay in the file
  under `recovery` and are tried again at each launch, so an app update brings them back.
- **Sync after such a recovery** starts without a cursor and compares every record with the server. The
  snapshot and the replica fill each other's gaps, and a missing record is never a deletion. A record
  that only the snapshot still had loses against any version or tombstone on the server.
- **A save fails**: the change stays in memory, the failure stays in the status until a save works, and
  a fetched record cannot replace the unsaved change.

#### Undo of a deletion, and sync

A deleted task or queue item keeps its place in the file for 3.5 seconds under a mark,
`deletionInUndo`. The app hides it, and sync does not hear of the deletion. Undo only removes the
mark, so position, steps, notes, reminder and focus records were never touched and no device saw a
deletion. When the time is over the record leaves the snapshot and becomes a tombstone. The same
happens at once when another deletion or completion follows, when the iPhone app goes to the
background, and at the next launch when the app ended in between.

A deleted focus session waits in the same way under its own mark, `sessionDeletionInUndo`.

A corrected session syncs at once. Its undo puts the earlier time back as a newer change, unless the
session changed again in between.

A restored task does sync at once. Its undo puts back only what the restore changed, which is the
completion, its time and the place in a repeating series, and syncs as a newer change. A change to
the title or notes that arrives in between stays.

#### What the app tells the person

`DataNotice` picks at most one message for the top of the Tasks list: a failed save, then a file that
was not read in full, then stopped sync. `CloudFocusSync` reports to `SyncMonitor`, which gives the
state in Settings. "Up to Date" needs an empty outbox and a last fetch that worked. Sync counts as
stopped for another iCloud account, a full iCloud storage, or a record that failed three times for a
reason that does not go away by itself. A missing network and a signed-out account are states without a
message. A dismissed message stays away until that problem is solved and a new one starts.

Queue item totals are the sum of distinct settled session durations plus a one-time migration
baseline of `max(0, legacySpentSeconds - matchingSessionSeconds)`. This preserves time when
some or all old session history is absent and avoids counting sessions twice. The baseline
travels with the item. New focus time only travels as a session record. An existing production
macOS install imports its legacy snapshot into its App Sandbox storage on first use.

See [CloudKit release setup](cloudkit-release.md) for the Dev container and the owner action
required before the first TestFlight build can sync.

### Apple client localization

The SwiftUI clients share English and Simplified Chinese String Catalogs through the
`YishiUI` and `YishiLiveActivity` package bundles. `YishiCore` uses Foundation for localized
time descriptions, demo data, and locale-aware queue collation. The app host and widget
extension localize their system metadata in their own catalogs, with a separate catalog for
each Dev bundle. Apple resolves the system or per-app language and English fallback.
See [Localization](localization.md) for the catalog layout and translation workflow.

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

### Day replay

Replay Day plays an ended day from the Schedule page as a 3D room. It only reads.

- `YishiCore/DayReplay` turns the `ScheduleDay` that the page already shows into one gapless row of spans. Focus covers meetings, meetings cover sleep, and the rest is rest. Times are minutes since the day began, so daylight saving days keep their 23 or 25 hours and one second always plays one hour. The focus count is `ScheduleDay.completedPomodoros`, the same count as the page and the Today widget.
- `YishiUI/DayReplay` holds the page: clock, timeline, controls, spoken description and summary. It asks for the room through the `dayReplayRoom` environment value and shows a fallback when the room is missing or fails to load.
- The clock is large text over a moving picture. `DayReplayClockStyle` picks white or brown digits and a soft veil behind them, and `DayReplayClockTests` checks 3:1 at every minute against measured room pixels.
- `YishiReplayRoom` holds the RealityKit scene, its shader and assets. Only the app targets link it, because the widget extension links `YishiUI`.
- Usual sleep times are part of `FocusSettings` and sync through the same iCloud key-value store. CloudKit is unchanged.

Three RealityKit limits shape the room's code:

- Setting a post-processing effect inside the `RealityView` make closure crashes inside the renderer's own callbacks. The effect is set two frames later and the room stays hidden until then.
- The depth texture that RealityKit passes to an effect is empty when antialiasing is on, measured on the iOS simulator. The room draws its own distances from the same meshes.
- The effect's output is shown as Display P3 whatever the texture says. The last shader step converts its sRGB result so the colors match the approved picture.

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

### Urgency-Axis Slack Logic & Local Baseline (`baseline_v0`)

Instead of asking the user to manually tag urgency and maintain it as deadlines approach, urgency is derived continuously from available focus runway vs remaining estimated effort:

```text
active_estimate        = user_override_minutes ?? baseline_p80 ?? planned_or_default_50m
baseline_sample        = one completed task with >= 5 recorded minutes, or the median of one repeating series
baseline_p80           = P80 of the samples, filled up to 6 with the 50m default
active_estimate_source = user_override | historical_baseline (>= 3 samples) | default_prior
remaining_hours        = max(active_estimate - actual_minutes_spent, min(25, active_estimate)) / 60
knee_focus_hours       = min(4 * 0.65, daily_focus_capacity_hours * 0.5)
available_focus_hours  = hours_to_deadline <= 0  ? 0
                       : hours_to_deadline <= 4  ? hours_to_deadline * (knee_focus_hours / 4)
                       : hours_to_deadline <= 24 ? knee_focus_hours + ((hours_to_deadline - 4) / 20) * (daily_focus_capacity_hours - knee_focus_hours)
                                                 : (hours_to_deadline / 24) * daily_focus_capacity_hours (default 4.0h)
slack_hours            = available_focus_hours - remaining_hours
runway_ratio           = available_focus_hours / max(remaining_hours, 0.25)
```

Classification rules (implemented deterministically in `YishiCore.PlanningEngine` and `YishiCore.DurationEstimator`, with AI refining `P50` / `P80` in Phase 4):

- **No deadline (`noDeadline`)**: classified as `not_urgent` and placed calmly on the far right (`slackRightward`, `x` in `0.76...0.88`).
- **Overdue (`deadline <= now`, `overdue`)**: classified as `urgent` at the far left red-line edge (`x` in `0.04...0.06`).
- **Guard rail (`runway_ratio <= 2.0` or `slack_hours <= 2.0`, `guardRail`)**: classified as `urgent`; crosses leftward past the dashed anti-slip guard line (`x = 0.37`, `x` in `0.07...0.35`) so high-effort tasks surface before deadlines are missed.
- **Calm (`runway_ratio > 2.0` and `slack_hours > 2.0`, `calm`)**: classified as `not_urgent` (`x` in `0.42...0.84`), drifting right-to-left toward the guard line as runway tightens.

An open task that used up its estimate still needs one 25-minute block, or its whole estimate when that is shorter, so it stays urgent near its deadline. Filling the baseline up to six samples means that one very long task never sets the `P80` alone. `PlanningHistory` reads the sessions once after each change, and the ranking, the estimates and the effort dots share it.

Using `P80` (when >= 3 samples exist and `user_override_minutes` is unset) as the planning estimate protects deadlines against optimistic underestimation while letting user overrides take immediate precedence.

### Quadrants, Vertical Importance Drag & Anti-Slip "Next" Ranking

- **2D Quadrant Radar (`slackRightward`, classic Covey + timeline)**: plots explicit continuous `importanceScore` (`0.0...1.0`, `>= 0.5` = Important, `< 0.5` = Normal) on the Y-axis against App-derived slack runway growing rightward on the X-axis (Q1 top-left red line, Q2 top-right calm future, Q3 bottom-left, Q4 bottom-right, dashed guard line at `x = 0.37`). Vertical drag updates `importanceScore` only while keeping the slack-derived X coordinate strictly immutable.
- **Anti-Slip "Next" Ranking**: ranks active (incomplete) tasks deterministically so important work finishes calmly in Q2 before slipping into Q1:
  1. **Q1 (Important + Urgent / Guard Rail / Overdue)**: overdue tasks first, by higher importance and then the longest delay. Then the smallest `slack_hours`, higher importance and the earlier due date.
  2. **Q2 (Important + Calm)**: ordered by tighter slack and higher importance so important work progresses calmly before crossing the guard threshold.
  3. **Q3 (Normal + Urgent)**: the same order as Q1, so imminent chores are cleared cleanly.
  4. **Q4 (Normal + Calm)**: higher importance, then tighter slack.
- **Ties**: the creation time and then the task id decide, so the order is the same on every device. A small number made from the id moves only the radar dot, so that equal tasks do not cover each other. It never changes the order.
- Completed tasks exit the active radar and Next list immediately while preserving their recorded `FocusSession` durations as historical ground truth for `baseline_v0`.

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
