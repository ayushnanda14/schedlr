import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// What the Shortcuts intents write (PLAN-018 step 8). Thursday 10 September 2026, UTC.
@MainActor
final class ShortcutActionsTests: XCTestCase {
    private func seededContainer() throws -> ModelContainer {
        let container = try ModelContainer(for: AnchorSchema.make(), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        try SeedData.seedIfNeeded(context: container.mainContext)
        container.mainContext.insert(UserProfile(age: 30, currentMode: .normal))
        try container.mainContext.save()
        return container
    }

    private func store(_ container: ModelContainer, at date: Date) -> LocalSwiftDataStore {
        LocalSwiftDataStore(context: container.mainContext, clock: FixedAnchorClock(now: date, calendar: briefingCalendar))
    }

    func testGoingToBedLogsBedAndAnswersTonightsCue() throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        let store = store(container, at: briefingDate(10, 23, 0))

        XCTAssertEqual(ShortcutActions.goingToBed(store: store), "Logged. Sleep well.")
        XCTAssertEqual(store.currentStatus()?.kind, .asleep)
        XCTAssertTrue(store.bedtimeCueDaysAnswered(since: briefingDate(10, 0, 0)).contains(briefingDate(10, 0, 0)))
        XCTAssertEqual(ShortcutActions.goingToBed(store: store), "You're already in bed.")
    }

    func testImUpAnswersTheWakeCheckAndTheNextSyncDropsTheBackupAlarm() async throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        let context = container.mainContext
        let center = FakeNotificationCenter()
        let client = FakeAlarmClient(authorization: .authorized)
        await NotificationScheduler.refresh(context: context, center: center, now: briefingDate(10, 5, 0), calendar: briefingCalendar, alarmClient: client)
        XCTAssertNotNil(center.pending.first { $0.identifier == "anchor.wake.check.20260910" })
        XCTAssertTrue(client.alarms.values.contains(briefingDate(10, 7, 15)))

        // Up before the check fires.
        let now = briefingDate(10, 7, 5)
        XCTAssertEqual(ShortcutActions.imUp(store: store(container, at: now)), "Morning. Logged that you're up.")
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: briefingCalendar, alarmClient: client)

        XCTAssertNil(center.pending.first { $0.identifier == "anchor.wake.check.20260910" })
        XCTAssertFalse(client.alarms.values.contains(briefingDate(10, 7, 15)), "Today's backup alarm is cancelled")
        XCTAssertEqual(ShortcutActions.imUp(store: store(container, at: now)), "You're already marked up.")
    }

    func testImUpWithoutAWakeCheckDoesNothing() throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        let store = store(container, at: briefingDate(10, 7, 5))

        XCTAssertEqual(ShortcutActions.imUp(store: store), "No wake check this morning, so nothing to do.")
        XCTAssertTrue(try container.mainContext.fetch(FetchDescriptor<NotificationEvent>()).isEmpty)
    }

    func testLogStatusWithAndWithoutMinutes() throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        let store = store(container, at: briefingDate(10, 9, 0))

        XCTAssertEqual(ShortcutActions.logStatus(.working, minutes: 30, store: store), "Status set: Working, 30 min.")
        XCTAssertEqual(store.currentStatus()?.expectedEndAt, briefingDate(10, 9, 30))

        XCTAssertEqual(ShortcutActions.logStatus(.studying, minutes: nil, store: store), "Status set: Studying.")
        XCTAssertEqual(store.currentStatus()?.kind, .studying)
        XCTAssertEqual(store.currentStatus()?.expectedEndAt, briefingDate(10, 10, 0), "Not sure is an hour")

        XCTAssertEqual(ShortcutActions.logStatus(.onBreak, minutes: 15, store: store), "Status set: On a break.")
        XCTAssertNil(store.currentStatus()?.expectedEndAt)
    }

    func testStartWorkoutTwiceMakesOneSession() throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        let store = store(container, at: briefingDate(10, 18, 0))

        XCTAssertEqual(ShortcutActions.startWorkout(store: store), "Workout started.")
        XCTAssertEqual(ShortcutActions.startWorkout(store: store), "Workout started.")
        XCTAssertEqual(try container.mainContext.fetch(FetchDescriptor<WorkoutSession>()).count, 1)
    }
}
