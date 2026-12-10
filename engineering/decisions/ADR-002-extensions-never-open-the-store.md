# ADR-002: Extensions never open the store

- **Status:** Accepted (from PLAN-018 decisions P18-A and P18-C, approved 2026-12-11; spike passed on the user's phone 2026-12-11)
- **Date:** 2026-12-11
- **Decision owner:** User
- **Scope:** `AnchorWidgets` extension (widgets, Live Activity UI), the app's snapshot writer, `AnchorContainer`
- **Related:** PLAN-018 (M4), ADR-001, `Anchor/Services/AnchorContainer.swift`, `.superpowers/sdd/PLAN-018-experience-pass/progress.md` (spike log)

## Context

M4 adds a widget extension that needs today's Now/Next, goal progress and the current block. The data lives in the app's SwiftData store, in the app's own container (PERSISTENCE.md). Widgets run in a separate process with tight memory and time limits. Two processes writing one SQLite store need careful coordination, and a schema migration started from an extension could leave the store half migrated.

The spike on the user's phone (iPhone 14 Pro, free account) showed:
- The free team provisions the app group `group.com.ayushnanda.Anchor` and the extension's App ID. The widget wrote to the group folder.
- A Live Activity button (`LiveActivityIntent`) runs in the **app's** process. When the app isn't running, iOS launches it in the background.
- The existing store stayed where it was after the app gained the app-group entitlement.

## Decision

1. The extension never opens the SwiftData store. It links no model code.
2. The app writes a small JSON snapshot (Now, Next, goal progress, the current block's end) into the app-group folder after each reminder refresh and each change on Today. The extension reads only that file. Missing or unreadable means the empty state.
3. The store stays in the app's own container. `AnchorContainer` sets `groupContainer: .none` explicitly, so the new entitlement can never move it.
4. Lock-screen and Live Activity buttons are `LiveActivityIntent`s compiled into the app. They write through the same store functions as the in-app buttons, then rewrite the snapshot.
   - `LiveActivityController.sync` runs at the end of every reminder refresh, next to the snapshot writer, and starts, updates or ends the Live Activity (PLAN-018 step 13).

## Alternatives considered

### Option A — Snapshot file (chosen)
- Benefits: one writer to the store; the extension stays small; no migration risk from an extension; easy to test.
- Costs/risks: the widget may lag the store until the next snapshot write or timeline reload.
- Why accepted: safest for local data, and it was the approved P18-C option.

### Option B — Move the store to the app group and open it from the extension
- Benefits: the widget is always current.
- Costs/risks: moving the user's store (a data-loss risk under ADR-001); two processes writing; the extension loading the whole model graph; a migration could run from the extension.
- Why rejected: the risk to the user's data, for a small freshness gain.

## Consequences

### Positive
- The user's store never moves, and no extension can migrate it.
- The widget code is plain Codable plus SwiftUI, testable without SwiftData.

### Negative / trade-offs
- Freshness depends on the app writing the snapshot and on WidgetKit's reload budget (still being measured on the phone).
- One more file to keep in step with Today's rules. The snapshot is built from the same domain code Today uses, not re-derived.

### Operational and migration implications
- No schema change. The snapshot has its own `version` field. The extension treats an unknown version as empty.
- The app-group entitlement is now on the app. Signing on a free account must keep provisioning it; profiles expire every 7 days.

## Revisit conditions

- The reload budget makes widgets too stale to trust.
- A widget needs interactive writes that `LiveActivityIntent` or app intents in the app process can't serve.

## Verification

- `grep` finds no `ModelContainer`, `ModelContext` or `@Model` use under `AnchorWidgets/`.
- A unit test checks that the container configuration sets `groupContainer` to `.none`.
- Tests for snapshot encoding, decoding, staleness and the empty state.
