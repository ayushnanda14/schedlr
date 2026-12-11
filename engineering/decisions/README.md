# Architecture Decision Records

ADRs record why important technical and product-architecture decisions were made.

## When to create an ADR

Create one for decisions that materially affect:
- Persistence models, relationships, or migrations.
- App architecture, state ownership, or navigation.
- Local data lifecycle, privacy, backup, or synchronization.
- Notification/background execution strategy.
- Third-party dependencies or platform integrations.
- Cross-feature contracts or shared abstractions.

Small implementation choices don't need an ADR.

## Lifecycle

`Proposed → Accepted → Superseded`. A proposal can also end up `Rejected`.

- A material architectural decision needs approval from the user or someone they have explicitly delegated it to.
- Keep rejected alternatives, along with the reason each was rejected.
- Never rewrite an accepted ADR without saying so.
- To replace a decision, write a new ADR and link the old one through `Superseded by`.

## Naming and authoring

- Files are named `ADR-NNN-short-title.md` and numbered in sequence.
- Start from `engineering/templates/ADR-TEMPLATE.md`.
- Draft with the `document-decision` skill. For an ADR that comes out of a design comparison, run `architecture-review` first.
- A new ADR always starts as **Proposed**. Only the user's explicit approval moves it to **Accepted**.

## How ADRs connect to plans

- Plans live in `engineering/plans/`. When a plan surfaces a material decision, it links a Proposed ADR, and implementation waits until that ADR is Accepted.
- An ADR does not authorize implementation by itself. The plan's approval does that.

## Index

| ADR | Title | Status | Date |
|---|---|---|---|
| [ADR-001](ADR-001-versioned-swiftdata-schema.md) | Versioned SwiftData schema and migration policy | Accepted | 2026-12-06 |
| [ADR-002](ADR-002-extensions-never-open-the-store.md) | Extensions never open the store; widgets read a snapshot | Accepted | 2026-12-11 |

## ADR candidates (not yet written)

These choices are already in the code (verified 2026-12-06 at `8da4ee3`), but nobody has recorded why they were made. Per the user's decision on 2026-12-06, none have been written up as ADRs yet. Write one only if the decision comes up for change, or if the user asks. Don't invent the rationale when you do; ask instead.

| ID | Existing choice | Evidence | Why it may need an ADR |
|---|---|---|---|
| C-01 | Soft delete only (`markDeleted`); no `context.delete` | `Models/SyncableRecord.swift`, every repository | Affects data lifecycle, filtering correctness and storage growth |
| C-02 | Records link by UUID field instead of `@Relationship` (only exception: `WorkoutSession.setLogs`, cascade) | `Models/*` | No referential integrity; shapes every future model |
| C-03 | Flat `Schema` with no `VersionedSchema`/`SchemaMigrationPlan` | `Models/AnchorSchema.swift` | The next breaking schema change has to decide this (see PERSISTENCE.md) |
| C-04 | Completion state is event-sourced; streak and last-completed fields are caches | `StreakMath`, completion events | Defines what the streak means and how undo works |
| C-05 | `SyncableRecord` fields and the `DataStore` protocol are kept for a possible future sync | `Services/DataStore.swift` comment | Conflicts with local-only unless sync is a deliberate, future, approved scope |
| C-06 | Pure Foundation-only `Domain/` layer with an injectable `AnchorClock` | `Anchor/Domain/` | Layering rule worth protecting |
| C-07 | `@Observable` store and coordinators injected through `.environment`; coordinator structs created per call | `RootView`, `ContentView`, `Services/*Coordinator.swift` | State ownership pattern |
| C-08 | Local notifications only, planned on refresh, with no background tasks | `NotificationScheduler`, `NotificationPlanner` | Reminders may go stale until the app next opens |
| C-09 | "Today" means a calendar day from midnight to midnight, with no custom rollover; late-night mode is a day-scoped flag | `TodayView`, `UserProfile`, `TodayGrouping` | Product semantics of day boundaries |
