# System Architecture

**Status:** Verified baseline
**Last verified:** 2026-12-06. Baseline at commit `8da4ee3`. App shell, targets and the UI layer re-verified for PLAN-004 (Phase 2) on `phase-2-ui-foundation` after `7e279ae`.

Labels: **V** = Verified in source/config · **D** = Documented only · **P** = Proposed · **U** = Unknown

## Product and platform

| Fact | Evidence | Label |
|---|---|---|
| Anchor is a personal daily system tracker. | `README.md`, `docs/product-context.md` | D |
| iOS app, iPhone only, portrait only. | `project.yml` (`TARGETED_DEVICE_FAMILY: "1"`, `UISupportedInterfaceOrientations: Portrait`) | V |
| Deployment target iOS 17.0, Swift 5.9. | `project.yml` | V |
| UI is SwiftUI with Observation (`@Observable`). There is no `ObservableObject`. | grep across `Anchor/` | V |
| Persistence is SwiftData, with a store on disk at the default location. | `Anchor/AnchorApp.swift:11-18` | V |
| Data stays local: no networking, CloudKit, analytics, Keychain, App Groups, entitlements or third-party SDKs. | grep for `URLSession`, `CloudKit`, `cloudKitDatabase`, `http`, `Analytics`, `groupContainer`, and no `*.entitlements` | V |
| No SPM packages or other external dependencies. | `project.yml` and pbxproj | V |
| The app uses local notifications (`UNUserNotificationCenter`) and one background app refresh task (`com.ayushnanda.Anchor.refresh`, `UIBackgroundModes: fetch`, added by PLAN-003) that only reconciles reminders on the device. There are no App Intents and no location access. | `Services/BackgroundRefresh.swift`, `project.yml` info properties; grep for `AppIntent`, `CoreLocation` (empty) | V |
| The app uses AlarmKit (PLAN-007) for one Stop-only wake alarm per morning, behind `AlarmClient`. Permission (`NSAlarmKitUsageDescription`) is asked only when you tap Allow on the alarm offer (setup step or Today card); a denial leaves the briefing notification and everything else working. Alarms are local; Away mode schedules none. | `Services/AlarmClient.swift`, `Services/BriefingAlarmScheduler.swift`, `project.yml` | V |
| The UI uses iOS 26 APIs (tab bottom accessory) behind `#available` checks, with fallbacks. | `Anchor/ContentView.swift:68-80` | V |

## Project and build configuration

- **XcodeGen spec:** `project.yml` is the source specification. `Anchor.xcodeproj` appears to be generated from it: the ID format, `LastUpgradeCheck = 1500` and matching settings point that way, but nothing in the file proves it. **V/U**
- **Targets:**
  - `Anchor`: the application, iOS 26.0 since PLAN-004 step 1.
  - `AnchorTests`: `bundle.unit-test`, XCTest, `@testable import Anchor`.
  - `AnchorUITests`: `bundle.ui-testing`, added in PLAN-004 step 7. It launches the app with `-ui-testing`.
  **V**
- **Schemes:** one shared scheme, `Anchor` (`Anchor.xcodeproj/xcshareddata/xcschemes/Anchor.xcscheme`). Its test action runs `AnchorTests` and `AnchorUITests`. **V**
- **Signing:** `DEVELOPMENT_TEAM` is empty in `project.yml`. The README says to pick a team in Xcode, which has to be redone after every `xcodegen generate` (`AGENTS.md`). **V/D**
- **Resources:** four Lato fonts under `Anchor/Resources/Fonts/`, registered in `UIAppFonts`. **V**

### Build and test

The toolchain was checked on 2026-12-06: Xcode 26.6 (17F113), `xcodegen` at `/opt/homebrew/bin/xcodegen`, and iPhone 15 / 15 Pro / SE (3rd gen) simulators available. **V**

The test command below was verified by running it on 2026-12-06. The iPhone 15 simulators exist only on iOS 17 runtimes, so pin both the device and the OS. `.derivedData/` is untracked since PLAN-002, but a path outside the repo keeps builds separate.

```bash
xcodebuild test -project Anchor.xcodeproj -scheme Anchor \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -derivedDataPath /tmp/anchor-dd
```

The scheme runs `AnchorTests` and then `AnchorUITests`. The UI tests add about 65 s. To run the unit tests alone, add `-only-testing:AnchorTests`. The UI tests launch the app with `-ui-testing`, which uses an in-memory store, so the simulator's own Anchor data is never touched.

Results are in QUALITY.md.

**`xcodegen generate` drops the signing team.** It removes `DEVELOPMENT_TEAM = PT666Q93MX` from the app's Debug and Release configs, because `project.yml` leaves it empty. After regenerating, restore it in Xcode or by hand. Putting the team in `project.yml` would change signing settings, which needs approval.

## App shell and navigation (V)

The structure below was verified against source after PLAN-004, and the Goals tab after PLAN-006. The five tabs follow PLAN-001 D-06 and its amendment 1.

```text
AnchorApp (@main)
 ├─ init: ModelContainer(AnchorSchema.make(), AnchorMigrationPlan,
 │        isStoredInMemoryOnly: LaunchMode.isUITesting)
 │        on failure → StoreUnavailableView (no delete or reset, ADR-001)
 ├─ NotificationCenterBridge(context: mainContext, deepLinks) → UNUserNotificationCenter.delegate
 ├─ NotificationScheduler.registerCategories(); AnchorTheme.install()
 ├─ WindowGroup { RootView().environment(deepLinks).modelContainer(...) }
 │    (DEBUG only: -anchor-gallery <page> opens ComponentGallery instead)
 └─ .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) → reconcile reminders
      RootView
       ├─ @State store = LocalSwiftDataStore(context)    → .environment(store)
       ├─ @State undoCoordinator = UndoCoordinator()     → .environment(undoCoordinator)
       ├─ onAppear: SeedData.seedIfNeeded; onboarding gate; NotificationScheduler.refreshSoon
       ├─ scenePhase .active → NotificationScheduler.refreshSoon; .background → BackgroundRefresh.schedule
       ├─ fullScreenCover(OnboardingView) while there is no non-deleted UserProfile
       └─ ContentView
            ├─ @State capture = AnchorCapturePresentation → .environment(capture)
            ├─ TabView (AppTab)
            │   ├─ Today    TodayView (own NavigationStack; capture, editor, proposal and suggestion sheets)
            │   ├─ Plan     NavigationStack(path: [PlanRoute]) → PlanHomeView
            │   │            → Workout · Nutrition · Skincare · House tasks (PlanRouteDestination)
            │   ├─ Goals    NavigationStack → GoalsHomeView → GoalDetailView (GoalRoute; fitness → WorkoutView)
            │   │            sheets: GoalEditorView, GoalWeekPlanSheet (PLAN-006)
            │   ├─ Progress NavigationStack → ProgressHomeView = HistoryView("Progress", showsGoals) → Insights
            │   └─ Settings SettingsView (own NavigationStack) → NotificationSettingsView
            │                (DEBUG: → ComponentGallery)
            └─ tabViewBottomAccessory(TodayBottomBar), shown only on Today
```

- Deep links: `DeepLinkInbox.requestedRoute` selects Plan and pushes the requested `PlanRoute` (`ContentView.consumeDeepLink`).
- Today's reminders-off banner pushes `NotificationSettingsView`.
- `LaunchMode.isUITesting` is true only in DEBUG builds launched with `-ui-testing`. It makes the store in-memory and skips reminder scheduling (`NotificationScheduler.refresh`), so UI tests never open the on-device store (PLAN-004 P2-C).
- Design and component kit: `Anchor/Theme/` (`AnchorColor`, `AnchorFont`, `AnchorChrome`, `AnchorComponents`). See `docs/design-system.md` and `docs/ui-patterns.md`.

## Layering (V)

| Layer | Path | Rule observed in code |
|---|---|---|
| Domain | `Anchor/Domain/` | Imports Foundation only. Pure engines and value types that are not `@Model`. Time comes in as parameters or through `AnchorClock`. |
| Models | `Anchor/Models/` | SwiftData `@Model` classes. Each conforms to `SyncableRecord`. Enums are stored as `*Raw: String`. |
| Services | `Anchor/Services/` | `LocalSwiftDataStore` and its repository extensions handle persistence. Coordinators are structs created per call. Also composers and math helpers. |
| Views | `Anchor/Views/` | SwiftUI screens. They read with `@Query` and write through the `LocalSwiftDataStore` they get from the environment. A few direct `modelContext.save()` calls remain. |
| Theme | `Anchor/Theme/` | Color, font, spacing and motion tokens, plus UIKit appearance setup. |
| Utilities | `Anchor/Utilities/` | Calendar helpers, `GymDay`, `DayScopedFlag` (legacy), haptics, preview container, Today grouping. |

How the layers depend on each other (V, from imports and type references):
- Views depend on Services, Models, Domain and Theme.
- Services depend on Models and Domain.
- Domain depends on Foundation only.
- No cycles between layers were found.
- `TodayComposer` and `StreakMath` use `@Model` types without importing SwiftData. This works because the module is the same.

See `MODULES.md` for each component, `PERSISTENCE.md` for the model graph and `DATA_FLOWS.md` for the end-to-end flows.

## Product scope actually implemented (V) vs README (D)

The README describes "Phase 1 (current)": placeholder tabs and a Settings stub. The code is beyond that. The original five areas (Today, Workout, Tasks, Nutrition, Skincare) are implemented. Since PLAN-004 they sit under four tabs: Today, Plan, Progress and Settings; PLAN-006 adds Goals between Plan and Progress. The app also has:
- quick capture
- schedule timeline with replan proposals and undo
- evidence-based suggestions and the Insights view
- History with a heatmap
- notification settings
- skincare routines
- workout logging with progression
- goals with weekly targets, proposed sessions, interview-preparation topics and revision, and a fitness goal from the gym schedule (PLAN-006)

The git log's latest feature commit is "Finalization of Phase 2.2". See TD-002.

## Open questions (U)

- Has a store created by an earlier build ever been opened by the current schema? `SeedData.swift:35` says SwiftData "applies one default UUID to every migrated row". That suggests at least one migration happened without a plan.
- Is main-context autosave relied on anywhere? `autosaveEnabled` is never set, and writes call `save()` explicitly.
- Do any suggestion or replan paths apply changes without user confirmation (autonomy level 3 in `docs/smart-scheduling.md`)? Not traced.
