# System Architecture

**Status:** Verified baseline
**Last verified:** 2026-12-06 against commit `8da4ee3` (source inspection only; build/tests not run — see "Build and test")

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
| The UI uses iOS 26 APIs (tab bottom accessory) behind `#available` checks, with fallbacks. | `Anchor/ContentView.swift:68-80` | V |

## Project and build configuration

- **XcodeGen spec:** `project.yml` is the source specification. `Anchor.xcodeproj` appears to be generated from it: the ID format, `LastUpgradeCheck = 1500` and matching settings point that way, but nothing in the file proves it. **V/U**
- **Targets:** `Anchor` (application) and `AnchorTests` (`bundle.unit-test`, XCTest, `@testable import Anchor`). There is no UI test target. **V**
- **Schemes:** one shared scheme, `Anchor` (`Anchor.xcodeproj/xcshareddata/xcschemes/Anchor.xcscheme`). Its test action runs `AnchorTests`. **V**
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

Results are in QUALITY.md.

**`xcodegen generate` drops the signing team.** It removes `DEVELOPMENT_TEAM = PT666Q93MX` from the app's Debug and Release configs, because `project.yml` leaves it empty. After regenerating, restore it in Xcode or by hand. Putting the team in `project.yml` would change signing settings, which needs approval.

## App shell and navigation (V)

```text
AnchorApp (@main)
 ├─ init: ModelContainer(AnchorSchema.make(), on disk)  → fatalError on failure
 ├─ NotificationCenterBridge(context: mainContext, deepLinks) → UNUserNotificationCenter.delegate
 ├─ NotificationScheduler.registerCategories(); AnchorTheme.install()
 ├─ WindowGroup { RootView().environment(deepLinks).modelContainer(...) }
 └─ .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) → reconcile reminders
      RootView
       ├─ @State store = LocalSwiftDataStore(context)    → .environment(store)
       ├─ @State undoCoordinator = UndoCoordinator()     → .environment(undoCoordinator)
       ├─ onAppear: SeedData.seedIfNeeded; onboarding gate; NotificationScheduler.refreshSoon
       ├─ scenePhase .active → NotificationScheduler.refreshSoon; .background → BackgroundRefresh.schedule
       ├─ fullScreenCover(OnboardingView) while no non-deleted UserProfile
       └─ ContentView
            ├─ @State capture = AnchorCapturePresentation → .environment(capture)
            ├─ TabView: Today · Workout · Tasks · Nutrition · Skincare (DeepLinkInbox can select a tab)
            ├─ sheet: SettingsView (→ NotificationSettingsView, InsightsView)
            └─ iOS 26+: tabViewBottomAccessory(TodayBottomBar) on Today
```

- Today's toolbar opens `HistoryView` (`TodayView.swift:149-165`).
- `PlaceholderTabView` was removed in PLAN-002.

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

The README describes "Phase 1 (current)": placeholder tabs and a Settings stub. The code is beyond that. All five tabs are implemented, and the app also has:
- quick capture
- schedule timeline with replan proposals and undo
- evidence-based suggestions and the Insights view
- History with a heatmap
- notification settings
- skincare routines
- workout logging with progression

The git log's latest feature commit is "Finalization of Phase 2.2". See TD-002.

## Open questions (U)

- Has a store created by an earlier build ever been opened by the current schema? `SeedData.swift:35` says SwiftData "applies one default UUID to every migrated row". That suggests at least one migration happened without a plan.
- Is main-context autosave relied on anywhere? `autosaveEnabled` is never set, and writes call `save()` explicitly.
- Do any suggestion or replan paths apply changes without user confirmation (autonomy level 3 in `docs/smart-scheduling.md`)? Not traced.
