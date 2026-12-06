# Anchor

A personal daily system tracker for iPhone. Built with SwiftUI and SwiftData, and **local-only**: no account, no server, no analytics. Everything stays on the phone.

## What it does

- **Today:** a timeline of what's planned now and next (sleep, work, gym, meals, routines, goal sessions, house tasks). You can mark a block done, move it, or skip it, and undo each of those. Quick capture turns a typed line into a plan change you confirm first.
- **Plan:** workout days and progression, nutrition, skincare rotation, and house tasks.
- **Goals:** weekly goals with sessions placed in free time, plus a week plan you approve.
- **Progress:** history and insights, built from what actually happened.
- **Suggestions:** one at a time, each with its evidence. Nothing changes until you accept it, and you can undo it afterwards.
- **Reminders:** local notifications within quiet hours, plus an optional wake alarm for the morning briefing (AlarmKit).

The engineering docs under [`engineering/`](engineering/README.md) describe the current, verified system. Start with [`architecture/SYSTEM.md`](engineering/architecture/SYSTEM.md).

## Requirements

- Xcode 26 and an iOS 26 simulator or iPhone. The deployment target is iOS 26.0 and the Swift version is 5.9 (`project.yml`).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen), only if you change `project.yml`.

## Build and run

1. Open `Anchor.xcodeproj` and pick your team under Signing & Capabilities. A free Apple ID works for your own phone; its builds expire after 7 days.
2. Run the `Anchor` scheme on a simulator or a device.

If you change `project.yml`, run `xcodegen generate`. It clears the signing team, so set the team again afterwards.

## Tests

```bash
xcodebuild test -project Anchor.xcodeproj -scheme Anchor \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -derivedDataPath /tmp/anchor-dd
```

- The scheme runs `AnchorTests` (unit tests) and then `AnchorUITests`. Add `-only-testing:AnchorTests` to run only the unit tests.
- The UI tests launch the app with `-ui-testing`, which uses an in-memory store, so they never touch your data.

## Your data

- The store is versioned (`AnchorSchemaV1`… and `AnchorMigrationPlan`), and every schema change ships with migration tests.
- If the store can't be opened, the app shows an error screen and leaves the data as it is. It never deletes or resets the store (ADR-001).
- Back up before installing a build with a new schema: in Xcode, open Devices and Simulators, select Anchor, and choose Download Container.

## Layout

```
Anchor/
  Domain/     Pure planning, suggestion and notification logic (Foundation only)
  Models/     SwiftData models and schema versions
  Services/   The store and its repositories, coordinators, schedulers
  Views/      SwiftUI screens
  Theme/      Colors, fonts and shared components
  Utilities/  Small helpers
AnchorTests/    Unit tests, including migration fixtures
AnchorUITests/  UI tests
docs/           Product context, design system, UI patterns
engineering/    Architecture, decisions (ADRs), plans, changes, debt register
project.yml     XcodeGen spec
```
