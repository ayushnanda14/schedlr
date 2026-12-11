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

    func testGoingToBedBeforeWindDownWritesNothing() throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        let store = store(container, at: briefingDate(10, 18, 0))

        XCTAssertEqual(ShortcutActions.goingToBed(store: store), "It's before wind down. Open Anchor to go to bed early.")
        XCTAssertNil(store.currentStatus())
    }

    func testGoingToBedAfterMidnightIsAllowedAndLogsBedtime() throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        let store = store(container, at: briefingDate(11, 0, 30))

        XCTAssertEqual(ShortcutActions.goingToBed(store: store), "Logged. Sleep well.")
        XCTAssertEqual(store.currentStatus()?.kind, .asleep)
    }

    /// PLAN-019 P19-A: after a night up, before noon, it counts as last night's bedtime.
    func testGoingToBedAfterANightUpLogsLastNight() throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        let store = store(container, at: briefingDate(11, 7, 30))

        XCTAssertEqual(ShortcutActions.goingToBed(store: store), "Logged. Sleep well.")
        XCTAssertTrue(store.bedLoggedNights(since: briefingDate(10, 0, 0)).contains(briefingDate(10, 0, 0)))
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
        XCTAssertEqual(ShortcutActions.imUp(store: store(container, at: now)), "You're already up.")
    }

    /// Today's wake check (alarm 7:00, check 7:10, backup 7:15) and tomorrow's, planned at 4:30.
    private func plannedWakeChecks(_ container: ModelContainer) async -> (FakeNotificationCenter, FakeAlarmClient) {
        let center = FakeNotificationCenter()
        let client = FakeAlarmClient(authorization: .authorized)
        await NotificationScheduler.refresh(context: container.mainContext, center: center, now: briefingDate(10, 4, 30), calendar: briefingCalendar, alarmClient: client)
        return (center, client)
    }

    private func answers(_ container: ModelContainer) throws -> [NotificationEvent] {
        try container.mainContext.fetch(FetchDescriptor<NotificationEvent>()).filter { $0.outcome == .completed }
    }

    func testImUpMoreThanTwoHoursBeforeTheAlarmRecordsNothing() async throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        _ = await plannedWakeChecks(container)

        XCTAssertEqual(ShortcutActions.imUp(store: store(container, at: briefingDate(10, 4, 59))), "Too early. Your wake check is still on.")
        XCTAssertTrue(try answers(container).isEmpty)
    }

    func testImUpWithinTwoHoursOfTheAlarmCountsAndLeavesTomorrowAlone() async throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        let (center, client) = await plannedWakeChecks(container)
        XCTAssertTrue(client.alarms.values.contains(briefingDate(11, 7, 15)))

        let now = briefingDate(10, 5, 1)
        XCTAssertEqual(ShortcutActions.imUp(store: store(container, at: now)), "Morning. Logged that you're up.")
        XCTAssertEqual(try answers(container).map(\.requestIdentifier), ["anchor.wake.check.20260910"])
        await NotificationScheduler.refresh(context: container.mainContext, center: center, now: now, calendar: briefingCalendar, alarmClient: client)

        XCTAssertNil(center.pending.first { $0.identifier == "anchor.wake.check.20260910" })
        XCTAssertFalse(client.alarms.values.contains(briefingDate(10, 7, 15)), "Today's backup alarm is cancelled")
        XCTAssertNotNil(center.pending.first { $0.identifier == "anchor.wake.check.20260911" }, "Tomorrow's wake check stays")
        XCTAssertTrue(client.alarms.values.contains(briefingDate(11, 7, 15)), "Tomorrow's backup alarm stays")
    }

    func testImUpWithoutAWakeCheckDoesNothing() throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        let store = store(container, at: briefingDate(10, 7, 5))

        XCTAssertEqual(ShortcutActions.imUp(store: store), "No wake check this morning.")
        XCTAssertTrue(try container.mainContext.fetch(FetchDescriptor<NotificationEvent>()).isEmpty)
    }

    func testLogStatusWithAndWithoutMinutes() throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        let store = store(container, at: briefingDate(10, 9, 0))

        XCTAssertEqual(ShortcutActions.logStatus(.working, minutes: 30, store: store), "Working since \(briefingDate(10, 9, 0).formatted(date: .omitted, time: .shortened))")
        XCTAssertEqual(store.currentStatus()?.expectedEndAt, briefingDate(10, 9, 30))

        XCTAssertEqual(ShortcutActions.logStatus(.studying, minutes: nil, store: store), "Studying since \(briefingDate(10, 9, 0).formatted(date: .omitted, time: .shortened))")
        XCTAssertEqual(store.currentStatus()?.kind, .studying)
        XCTAssertEqual(store.currentStatus()?.expectedEndAt, briefingDate(10, 10, 0), "Not sure is an hour")

        XCTAssertEqual(ShortcutActions.logStatus(.onBreak, minutes: 15, store: store), "On a break since \(briefingDate(10, 9, 0).formatted(date: .omitted, time: .shortened))")
        XCTAssertNil(store.currentStatus()?.expectedEndAt)
    }

    /// Sets Thursday 10 September's split.
    private func setTodaysSplit(_ split: SplitDay, in container: ModelContainer) throws {
        let context = container.mainContext
        let weekday = briefingCalendar.component(.weekday, from: briefingDate(10, 0, 0))
        try context.fetch(FetchDescriptor<GymScheduleDay>()).filter { $0.weekday == weekday }.forEach(context.delete)
        context.insert(GymScheduleDay(weekday: weekday, splitDay: split))
        try context.save()
    }

    private func sessionCount(_ container: ModelContainer) throws -> Int {
        try container.mainContext.fetch(FetchDescriptor<WorkoutSession>()).count
    }

    func testStartWorkoutTwiceMakesOneSession() throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        try setTodaysSplit(.upperA, in: container)
        let store = store(container, at: briefingDate(10, 18, 0))

        XCTAssertEqual(ShortcutActions.startWorkout(store: store).line, "Workout started.")
        XCTAssertTrue(ShortcutActions.startWorkout(store: store).started)
        XCTAssertEqual(try sessionCount(container), 1)
    }

    func testStartWorkoutOnARestDayWritesNothing() throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        try setTodaysSplit(.rest, in: container)

        let result = ShortcutActions.startWorkout(store: store(container, at: briefingDate(10, 18, 0)))
        XCTAssertEqual(result.line, "Rest day today.")
        XCTAssertFalse(result.started)
        XCTAssertEqual(try sessionCount(container), 0)
    }

    func testStartWorkoutInAwayModeWritesNothing() throws {
        let container = try seededContainer()
        defer { withExtendedLifetime(container) {} }
        try setTodaysSplit(.upperA, in: container)
        try container.mainContext.fetch(FetchDescriptor<UserProfile>()).forEach { $0.currentMode = .away }
        try container.mainContext.save()

        let result = ShortcutActions.startWorkout(store: store(container, at: briefingDate(10, 18, 0)))
        XCTAssertEqual(result.line, "You're in away mode. No workout planned.")
        XCTAssertFalse(result.started)
        XCTAssertEqual(try sessionCount(container), 0)
    }
}
