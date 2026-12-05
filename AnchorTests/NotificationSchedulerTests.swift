import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// Scheduler and bridge behaviour against an in-memory notification center (PLAN-003 step 1).
@MainActor
final class NotificationSchedulerTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var center: FakeNotificationCenter!
    private let now = NotificationSchedulerTests.date(year: 2026, month: 9, day: 10, hour: 9, minute: 0)

    override func setUpWithError() throws {
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        center = FakeNotificationCenter()
    }

    // MARK: - Payload

    func testPayloadRoundTripsThroughUserInfo() {
        let payload = NotificationPayload(
            kind: .gym,
            reason: "Thursday is Upper A.",
            relatedIDs: [UUID(), UUID()],
            plannedAt: now,
            categoryID: NotificationCategoryID.actionable.rawValue
        )
        let decoded = NotificationPayload(userInfo: payload.userInfo, fallbackCategoryID: "other")
        XCTAssertEqual(decoded, payload)
    }

    func testUnknownKindAndMissingFieldsDecodeSafely() {
        let decoded = NotificationPayload(
            userInfo: ["kind": "somethingNewer", "relatedIDs": "not-a-uuid"],
            fallbackCategoryID: NotificationCategoryID.viewable.rawValue
        )
        XCTAssertEqual(decoded.kind, .unknown)
        XCTAssertEqual(decoded.relatedIDs, [])
        XCTAssertNil(decoded.plannedAt)
        XCTAssertEqual(decoded.categoryID, NotificationCategoryID.viewable.rawValue)
    }

    func testStoredUnknownKindReadsAsUnknown() {
        let event = NotificationEvent(requestIdentifier: "x", kind: .gym, title: "", body: "", plannedFireAt: now, outcome: .delivered)
        event.kindRaw = "somethingNewer"
        XCTAssertEqual(event.kind, .unknown)
    }

    // MARK: - Refresh

    func testScheduledRequestsCarryKindCategoryAndPlannedTime() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        context.insert(GymScheduleDay(weekday: 2, splitDay: .upperA))
        try context.save()

        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)

        let gym = try XCTUnwrap(center.pending.first { $0.payload.kind == .gym })
        XCTAssertEqual(gym.payload.categoryID, NotificationCategoryID.actionable.rawValue)
        XCTAssertEqual(gym.payload.plannedAt, gym.fireAt)
        XCTAssertNotNil(gym.fireAt)
        XCTAssertTrue(center.categoryIdentifiers.contains(NotificationCategoryID.actionable.rawValue))
    }

    /// Scenario 7: pending requests persist across app launches, so a second refresh adds nothing.
    func testSecondRefreshWithUnchangedPlanAddsNothing() async throws {
        try insertProfileAndPreferences()
        context.insert(GymScheduleDay(weekday: 2, splitDay: .upperA))
        try context.save()

        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        let firstAdds = center.addCount
        let firstPending = center.pending.map(\.identifier)
        await NotificationScheduler.refresh(context: context, center: center, now: now.addingTimeInterval(60), calendar: Self.calendar)

        XCTAssertGreaterThan(firstAdds, 0)
        XCTAssertEqual(center.addCount, firstAdds)
        XCTAssertEqual(center.pending.map(\.identifier), firstPending)
        XCTAssertLessThanOrEqual(center.pending.count, NotificationPlanner.pendingCap)
    }

    func testDisablingAllRemindersRemovesPlannedButKeepsSnoozes() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        context.insert(GymScheduleDay(weekday: 2, splitDay: .upperA))
        try context.save()
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        try await center.add(ScheduledNotification(
            identifier: "anchor.snooze.anchor.gym.day.20260914", title: "", body: "", threadIdentifier: "snooze",
            payload: NotificationPayload(kind: .gym, reason: "", relatedIDs: [], plannedAt: now, categoryID: ""),
            fireAt: now.addingTimeInterval(600)
        ), calendar: Self.calendar)

        let preferences = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
        preferences.gymEnabled = false
        try context.save()
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)

        XCTAssertEqual(center.pending.map(\.identifier), ["anchor.snooze.anchor.gym.day.20260914"])
    }

    /// D9: due state comes from the injected clock, not the device clock.
    func testRefreshUsesInjectedClockForTaskDueState() async throws {
        try insertProfileAndPreferences(tasksOnly: true)
        let pastNow = Self.date(year: 2020, month: 1, day: 10, hour: 7, minute: 0)
        let task = PeriodicTask(title: "Laundry", cadenceDays: 3, activeInModes: [.normal])
        task.lastCompletedDate = pastNow
        context.insert(task)
        try context.save()

        await NotificationScheduler.refresh(context: context, center: center, now: pastNow, calendar: Self.calendar)

        // On the device clock this task is years overdue and would fire at 08:00 today. At `pastNow`
        // it was just done, so it fires on the morning it falls due, three days later.
        let reminder = try XCTUnwrap(center.pending.first { $0.payload.kind == .periodicTask })
        XCTAssertEqual(reminder.fireAt, Self.date(year: 2020, month: 1, day: 13, hour: 8, minute: 0))
    }

    // MARK: - Snooze (D4)

    func testSnoozeKeepsKindRelatedIDsCategoryAndPlannedTime() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let taskID = UUID()
        let plannedAt = Self.date(year: 2026, month: 9, day: 10, hour: 8, minute: 0)
        let bridge = NotificationCenterBridge(context: context, center: center)

        let result = await bridge.handle(
            actionIdentifier: NotificationActionID.snooze.rawValue,
            delivered: delivered(
                identifier: "anchor.task.key-1",
                kind: .periodicTask,
                relatedIDs: [taskID],
                category: .actionable,
                plannedAt: plannedAt
            ),
            now: now,
            calendar: Self.calendar
        )

        guard case .snoozed = result else { return XCTFail("Expected a snooze") }
        let snooze = try XCTUnwrap(center.pending.first { $0.identifier == "anchor.snooze.anchor.task.key-1" })
        XCTAssertEqual(snooze.payload.kind, .periodicTask)
        XCTAssertEqual(snooze.payload.relatedIDs, [taskID])
        XCTAssertEqual(snooze.payload.categoryID, NotificationCategoryID.actionable.rawValue)
        XCTAssertEqual(snooze.payload.plannedAt, plannedAt)
        XCTAssertEqual(snooze.fireAt, Self.date(year: 2026, month: 9, day: 10, hour: 9, minute: 30))
    }

    func testSnoozingASnoozeReplacesIt() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let bridge = NotificationCenterBridge(context: context, center: center)
        let original = delivered(identifier: "anchor.gym.5", kind: .gym, category: .actionable, plannedAt: now)

        await bridge.handle(actionIdentifier: NotificationActionID.snooze.rawValue, delivered: original, now: now, calendar: Self.calendar)
        let first = try XCTUnwrap(center.pending.first { $0.identifier.hasPrefix(NotificationPlanner.snoozePrefix) })
        let redelivered = try XCTUnwrap(center.deliver(first.identifier, at: now.addingTimeInterval(1800)))
        await bridge.handle(
            actionIdentifier: NotificationActionID.snooze.rawValue,
            delivered: redelivered,
            now: now.addingTimeInterval(1800),
            calendar: Self.calendar
        )

        let snoozes = center.pending.filter { $0.identifier.hasPrefix(NotificationPlanner.snoozePrefix) }
        XCTAssertEqual(snoozes.map(\.identifier), ["anchor.snooze.anchor.gym.5"])
        XCTAssertEqual(snoozes.first?.payload.plannedAt, now)
    }

    /// D4: a snoozed periodic task can still be completed with Done.
    func testDoneOnASnoozedTaskCompletesIt() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let task = PeriodicTask(title: "Laundry", cadenceDays: 2, activeInModes: [.normal])
        context.insert(task)
        try context.save()
        let bridge = NotificationCenterBridge(context: context, center: center)

        await bridge.handle(
            actionIdentifier: NotificationActionID.snooze.rawValue,
            delivered: delivered(identifier: "anchor.task.k", kind: .periodicTask, relatedIDs: [task.id], category: .actionable, plannedAt: now),
            now: now,
            calendar: Self.calendar
        )
        let snoozed = try XCTUnwrap(center.deliver("anchor.snooze.anchor.task.k", at: now.addingTimeInterval(1800)))
        let result = await bridge.handle(
            actionIdentifier: NotificationActionID.done.rawValue,
            delivered: snoozed,
            now: now.addingTimeInterval(1800),
            calendar: Self.calendar
        )

        XCTAssertEqual(result, .completed(title: "Reminder"))
        let completions = try context.fetch(FetchDescriptor<PeriodicTaskCompletionEvent>())
        XCTAssertEqual(completions.filter { $0.periodicTaskID == task.id }.count, 1)
    }

    // MARK: - Planned time (D5) and unknown kinds

    func testOutcomeRecordsPlannedTimeNotActionTime() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let plannedAt = Self.date(year: 2026, month: 9, day: 10, hour: 7, minute: 0)
        let bridge = NotificationCenterBridge(context: context, center: center)

        await bridge.handle(
            actionIdentifier: NotificationActionID.view.rawValue,
            delivered: delivered(identifier: "anchor.gym.5", kind: .gym, category: .actionable, plannedAt: plannedAt),
            now: now,
            calendar: Self.calendar
        )

        let event = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationEvent>()).first)
        XCTAssertEqual(event.plannedFireAt, plannedAt)
        XCTAssertEqual(event.kind, .gym)
        XCTAssertEqual(event.outcome, .opened)
    }

    func testRequestWithoutPlannedTimeFallsBackToDeliveryTime() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let deliveredAt = Self.date(year: 2026, month: 9, day: 10, hour: 7, minute: 2)
        var legacy = delivered(identifier: "anchor.gym.5", kind: .gym, category: .actionable, plannedAt: nil)
        legacy.deliveredAt = deliveredAt
        let bridge = NotificationCenterBridge(context: context, center: center)

        await bridge.handle(actionIdentifier: NotificationActionID.view.rawValue, delivered: legacy, now: now, calendar: Self.calendar)

        let event = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationEvent>()).first)
        XCTAssertEqual(event.plannedFireAt, deliveredAt)
    }

    func testDoneOnUnknownKindWritesNoCompletion() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let task = PeriodicTask(title: "Laundry", cadenceDays: 2, activeInModes: [.normal])
        context.insert(task)
        try context.save()
        var item = delivered(identifier: "anchor.future.1", kind: .periodicTask, relatedIDs: [task.id], category: .actionable, plannedAt: now)
        item.payload = NotificationPayload(
            userInfo: ["kind": "somethingNewer", "relatedIDs": task.id.uuidString],
            fallbackCategoryID: NotificationCategoryID.actionable.rawValue
        )
        let bridge = NotificationCenterBridge(context: context, center: center)

        let result = await bridge.handle(actionIdentifier: NotificationActionID.done.rawValue, delivered: item, now: now, calendar: Self.calendar)

        XCTAssertEqual(result, .ignored)
        XCTAssertTrue(try context.fetch(FetchDescriptor<PeriodicTaskCompletionEvent>()).isEmpty)
    }

    // MARK: - Authorization and status (D7)

    func testDeniedPermissionAddsNothingAndReportsDenied() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        context.insert(GymScheduleDay(weekday: 2, splitDay: .upperA))
        try context.save()
        center.status = .denied

        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        let status = await NotificationScheduler.status(context: context, center: center, now: now)

        XCTAssertEqual(center.addCount, 0)
        XCTAssertEqual(center.authorizationRequests, 0)
        XCTAssertEqual(status, NotificationStatus(state: .deniedInSettings, nextReminderAt: nil))
    }

    func testNotDeterminedAsksOnceThenSchedules() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        context.insert(GymScheduleDay(weekday: 2, splitDay: .upperA))
        try context.save()
        center.status = .notDetermined

        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)

        XCTAssertEqual(center.authorizationRequests, 1)
        XCTAssertFalse(center.pending.isEmpty)
    }

    func testAddFailureDoesNotStopRefresh() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        context.insert(GymScheduleDay(weekday: 2, splitDay: .upperA))
        try context.save()
        center.failAdds = true

        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)

        XCTAssertTrue(center.pending.isEmpty)
    }

    func testStatusReportsNextReminderAndAllOff() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        context.insert(GymScheduleDay(weekday: 2, splitDay: .upperA))
        try context.save()
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)

        let on = await NotificationScheduler.status(context: context, center: center, now: now)
        XCTAssertEqual(on.state, .on)
        XCTAssertEqual(on.nextReminderAt, center.pending.compactMap(\.fireAt).min())

        let preferences = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
        preferences.gymEnabled = false
        try context.save()
        let off = await NotificationScheduler.status(context: context, center: center, now: now)
        XCTAssertEqual(off, NotificationStatus(state: .allRemindersOff, nextReminderAt: nil))
    }

    func testStatusIgnoresPastAndForeignRequests() {
        let past = ScheduledNotification(
            identifier: "anchor.gym.1", title: "", body: "", threadIdentifier: "",
            payload: NotificationPayload(kind: .gym, reason: "", relatedIDs: [], plannedAt: nil, categoryID: ""),
            fireAt: now.addingTimeInterval(-60)
        )
        var foreign = past
        foreign.identifier = "other.app"
        foreign.fireAt = now.addingTimeInterval(60)
        let status = NotificationStatus.make(authorization: .authorized, remindersEnabled: true, pending: [past, foreign], now: now)
        XCTAssertEqual(status, NotificationStatus(state: .on, nextReminderAt: nil))
    }

    // MARK: - Helpers

    private func insertProfileAndPreferences(gymOnly: Bool = false, tasksOnly: Bool = false) throws {
        context.insert(UserProfile(currentMode: .normal))
        let preferences = NotificationPreferences()
        preferences.gymEnabled = !tasksOnly
        preferences.periodicTasksEnabled = !gymOnly
        preferences.movementEnabled = !(gymOnly || tasksOnly)
        preferences.bedtimeEnabled = !(gymOnly || tasksOnly)
        context.insert(preferences)
        try context.save()
    }

    private func delivered(
        identifier: String,
        kind: NotificationKind,
        relatedIDs: [UUID] = [],
        category: NotificationCategoryID,
        plannedAt: Date?
    ) -> DeliveredNotification {
        DeliveredNotification(
            identifier: identifier,
            deliveredAt: plannedAt ?? now,
            title: "Reminder",
            body: "Body",
            payload: NotificationPayload(
                kind: kind,
                reason: "Because",
                relatedIDs: relatedIDs,
                plannedAt: plannedAt,
                categoryID: category.rawValue
            )
        )
    }

    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    private static func date(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        calendar.date(from: DateComponents(calendar: calendar, year: year, month: month, day: day, hour: hour, minute: minute))!
    }
}
