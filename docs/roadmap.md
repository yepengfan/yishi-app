# Development Roadmap

What **一事** (Next) does today, and what comes next. No phase has started, and the phases have no dates.

[Architecture](architecture.md) covers the current app and an earlier backend design. Where it disagrees with this page about the future, this page is newer.

## Today

Next is a native app for iPhone, iPad and Mac, in private testing on TestFlight. Shipped:

- **Tasks** with nested steps, notes, reminders and repeats
- **Focus timer** bound to a task or queue item, with breaks. It records the time really spent.
- **Quadrants radar and Next order**, from importance, deadline and remaining effort
- **Queues** with an optional daily or weekly time budget
- **Schedule page** with calendar events beside recorded focus time, and a replay of ended days
- **Widgets**, **Live Activity** on iPhone and **Mac menu bar** timer
- **Apple Health**: iPhone breaks can be saved as Mindful Minutes
- **iCloud sync** between one person's devices

There is no backend, login, MCP server or AI yet.

The time estimate is a simple statistic on the device. It uses the first of these that exists:

1. The person's own value for the task.
2. The 80th percentile of recorded focus time across completed tasks, once three of them have at least five minutes. A repeating task counts once, and with fewer than six the 50-minute default fills the rest.
3. The task's planned 25-minute blocks, or 50 minutes.

It does not look at what the task is, and no history of estimates is stored.

## Direction

Decided by the owner on 2026-12-28:

- **Audience**: the App Store, for other people too. First outside mainland China. Mainland China comes later, after its requirements are checked.
- **Data**: AWS becomes the one source of truth for signed-in people, with each person's data strictly isolated from the start. iCloud sync is retired after a checked move.
- **Offline**: signing in is optional. Without it, the app keeps working on one device. The device always keeps its own copy, so tasks and the timer work offline.
- **Login**: Sign in with Apple and Google first. The login service must stay replaceable.
- **MCP**: external tools such as Claude connect through this open standard. The product is not built around one tool or one model vendor.
- **Price**: core features are free. Sync, MCP and AI estimates are part of a subscription.
- **AI**: estimates and their evals run on AWS. Evals use the owner's own data first. Data of other people needs their consent.

## Phases

### Phase 1: Login check

**Goal**: find a login service that works for the app and for standard MCP tools. Amazon Cognito is the first candidate and WorkOS the second. Nothing is chosen.

- Trial with test accounts and made-up data: tools connect without typing in an ID, two accounts stay apart, and a person can see which tool asks for access and revoke it
- Then real Apple and Google login, and joining both to one account

**Exit**: one service is chosen on results from real runs.

### Phase 2: Backend and sync

**Goal**: move signed-in people from iCloud to AWS without losing a record.

- Multi-user backend on AWS, optional login in the app, and sync
- The move: upload a copy and compare it, then switch, with a backup and a way back
- Start to record estimates: the estimate, any change by the person, and the actual time

**Exit**: daily use runs on the new sync, and the comparison shows no lost record.

### Phase 3: MCP

**Goal**: let external tools work with tasks under the same rules as the app.

- Read only first, then writing
- A record of each change

**Exit**: at least two different MCP tools can read, add, change and complete tasks, and the changes reach the app.

### Phase 4: AI estimates

**Goal**: beat the current statistic. The work goes in this order:

1. Evals that replay history with no future data
2. Comparison of the current statistic, similar past tasks and a language model
3. Interface, after the owner approves a prototype
4. Monitoring of error, how often people change the estimate, and cost

**Exit**: it ships only if it beats the current estimate in the evals.

### Phase 5: App Store

**Goal**: offer the app to other people. Phase 4 does not block this: if there is not enough data yet, AI estimates can follow later.

- Subscription
- Deleting the account inside the app
- Privacy policy, and consent before personal data goes to an AI provider
- Store material

**Exit**: the app can be downloaded outside mainland China.

### Later

Mainland China, after its requirements are checked.
