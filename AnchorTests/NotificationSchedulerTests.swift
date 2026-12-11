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
        XCTAssertEqual(gym.payload.categoryID, NotificationCategoryID.gym.rawValue)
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

        let event = try XCTUnwrap(try actionEvents().first)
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

        let event = try XCTUnwrap(try actionEvents().first)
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

    // MARK: - Plan inputs from the store

    func testTimelineBlocksMapRolesTitlesAndDoneState() throws {
        let start = Self.date(year: 2026, month: 9, day: 11, hour: 10, minute: 0)
        let gym = Activity(title: "Gym", kind: .exercise)
        let sleep = Activity(title: "Sleep", kind: .sleep)
        let meeting = Activity(title: "Standup", kind: .work)
        let closed = PlanTask(title: "Taxes", estimatedDurationMinutes: 60)
        closed.statusRaw = PlanTaskStatus.completed.rawValue
        [gym, sleep, meeting].forEach(context.insert)
        context.insert(closed)
        let gymBlock = TimeBlock(startAt: start, endAt: start.addingTimeInterval(3600), kind: .commitment, activityID: gym.id)
        let sleepBlock = TimeBlock(startAt: start.addingTimeInterval(7200), endAt: start.addingTimeInterval(9000), kind: .commitment, activityID: sleep.id)
        let meetingBlock = TimeBlock(startAt: start.addingTimeInterval(10800), endAt: start.addingTimeInterval(12600), kind: .commitment, activityID: meeting.id)
        let skippedBlock = TimeBlock(startAt: start.addingTimeInterval(14400), endAt: start.addingTimeInterval(16200), kind: .commitment, activityID: meeting.id)
        let taskBlock = TimeBlock(startAt: start.addingTimeInterval(18000), endAt: start.addingTimeInterval(19800), kind: .task, planTaskID: closed.id)
        let buffer = TimeBlock(startAt: start.addingTimeInterval(21600), endAt: start.addingTimeInterval(22500), kind: .buffer)
        [gymBlock, sleepBlock, meetingBlock, skippedBlock, taskBlock, buffer].forEach(context.insert)
        context.insert(ActivityCompletionEvent(kind: .completed, timeBlockID: gymBlock.id, plannedTitle: "Gym", actualTitle: "Gym"))
        let skip = NotificationEvent(
            requestIdentifier: "anchor.block.x", kind: .timeBlock, title: "", body: "", plannedFireAt: start,
            relatedRecordID: skippedBlock.id, outcome: .skipped
        )
        context.insert(skip)
        try context.save()

        let blocks = NotificationScheduler.timelineBlocks(
            in: DateInterval(start: Self.date(year: 2026, month: 9, day: 10, hour: 0, minute: 0), duration: 7 * 86400),
            context: context,
            skipEvents: [skip]
        )
        let byID = Dictionary(uniqueKeysWithValues: blocks.map { ($0.id, $0) })
        XCTAssertEqual(byID[gymBlock.id]?.role, .exercise)
        XCTAssertEqual(byID[gymBlock.id]?.isDone, true)
        XCTAssertEqual(byID[sleepBlock.id]?.role, .sleep)
        XCTAssertEqual(byID[meetingBlock.id]?.title, "Standup")
        XCTAssertEqual(byID[meetingBlock.id]?.isDone, false)
        XCTAssertEqual(byID[skippedBlock.id]?.isDone, true)
        XCTAssertEqual(byID[taskBlock.id]?.title, "Taxes")
        XCTAssertEqual(byID[taskBlock.id]?.isDone, true)
        XCTAssertEqual(byID[buffer.id]?.role, .buffer)
    }

    func testGymSuppressedDaysComeFromLoggedSetsAndSkips() throws {
        let trained = WorkoutSession(date: Self.date(year: 2026, month: 9, day: 10, hour: 18, minute: 0), splitDay: .upperA, notes: nil)
        let empty = WorkoutSession(date: Self.date(year: 2026, month: 9, day: 11, hour: 18, minute: 0), splitDay: .lowerA, notes: nil)
        context.insert(trained)
        context.insert(empty)
        let set = SetLog(exerciseName: "Bench Press", weightKg: 60, reps: 8, setNumber: 1, session: trained)
        context.insert(set)
        let skip = NotificationEvent(
            requestIdentifier: "anchor.gym.day.20260914", kind: .gym, title: "", body: "",
            plannedFireAt: Self.date(year: 2026, month: 9, day: 14, hour: 7, minute: 0), outcome: .skipped
        )
        try context.save()

        let days = NotificationScheduler.gymSuppressedDays(context: context, skipEvents: [skip], calendar: Self.calendar)

        XCTAssertEqual(days, [
            Self.date(year: 2026, month: 9, day: 10, hour: 0, minute: 0),
            Self.date(year: 2026, month: 9, day: 14, hour: 0, minute: 0)
        ])
    }

    func testRefreshPlansBlockReminderFromTheTimeline() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let meeting = Activity(title: "Standup", kind: .work)
        context.insert(meeting)
        let start = Self.date(year: 2026, month: 9, day: 10, hour: 11, minute: 0)
        context.insert(TimeBlock(startAt: start, endAt: start.addingTimeInterval(1800), kind: .commitment, activityID: meeting.id))
        try context.save()

        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)

        let block = try XCTUnwrap(center.pending.first { $0.payload.kind == .timeBlock })
        XCTAssertEqual(block.title, "Standup")
        XCTAssertEqual(block.fireAt, Self.date(year: 2026, month: 9, day: 10, hour: 10, minute: 50))
    }

    /// PLAN-005 P3-D: the bedtime reminder fires at the start of wind-down (bedtime − wind-down).
    func testBedtimeReminderFiresAtSleepWindDown() async throws {
        context.insert(UserProfile(currentMode: .normal))
        let preferences = NotificationPreferences()
        preferences.gymEnabled = false
        preferences.movementEnabled = false
        preferences.periodicTasksEnabled = false
        preferences.blockRemindersEnabled = false
        preferences.bedtimeEnabled = true
        context.insert(preferences)
        let sleep = SleepSchedule()
        sleep.bedtimeHour = 23
        sleep.bedtimeMinute = 0
        sleep.windDownMinutes = 60
        context.insert(sleep)
        try context.save()

        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)

        let bedtime = try XCTUnwrap(center.pending.filter { $0.payload.kind == .bedtime }.min { ($0.fireAt ?? now) < ($1.fireAt ?? now) })
        XCTAssertEqual(bedtime.fireAt, Self.date(year: 2026, month: 9, day: 10, hour: 22, minute: 0))
    }

    // MARK: - Actions with effects (D1, scenario 10)

    func testCategoriesOfferThePlannedActions() {
        NotificationScheduler.registerCategories(center: center)
        XCTAssertEqual(center.categoryIdentifiers, Set(NotificationCategoryID.allCases.map(\.rawValue)))
        let byID = Dictionary(uniqueKeysWithValues: NotificationScheduler.categories().map { ($0.identifier, $0.actions.map(\.identifier)) })
        XCTAssertEqual(byID["anchor.gym"], ["anchor.start", "anchor.plus15", "anchor.skip"])
        XCTAssertEqual(byID["anchor.block"], ["anchor.done", "anchor.plus15", "anchor.skip"])
        XCTAssertEqual(byID["anchor.bedtime"], ["anchor.winddown", "anchor.plus15"])
        XCTAssertEqual(byID["anchor.actionable"], ["anchor.done", "anchor.snooze", "anchor.view"])
        XCTAssertEqual(byID["anchor.wakecheck"], ["anchor.up", "anchor.more10"])
        XCTAssertEqual(byID["anchor.sleepcheck"], ["anchor.slept.ontime", "anchor.slept.late", "anchor.slept.at"])
        XCTAssertEqual(byID["anchor.walk"], ["anchor.done", "anchor.later", "anchor.skiptoday"])
        XCTAssertEqual(byID["anchor.walk.again"], ["anchor.done", "anchor.skiptoday"])
    }

    // MARK: - Walks (PLAN-016)

    private var walkDay: Date { Self.date(year: 2026, month: 9, day: 10, hour: 0, minute: 0) }

    private func walkNudge(_ identifier: String, at hour: Int, _ minute: Int) async throws -> DeliveredNotification {
        try insertProfileWithWalksOnly()
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        XCTAssertNotNil(center.pending.first { $0.identifier == "anchor.walk.second.20260910" })
        return try XCTUnwrap(center.deliver(identifier, at: Self.date(year: 2026, month: 9, day: 10, hour: hour, minute: minute)))
    }

    private func walkDays() throws -> [WalkDay] {
        try context.fetch(FetchDescriptor<WalkDay>(predicate: #Predicate { $0.isDeleted == false }))
    }

    func testWalkDoneWritesTheDayAndDropsTheEveningNudge() async throws {
        let nudge = try await walkNudge("anchor.walk.first.20260910", at: 13, 30)
        let after = Self.date(year: 2026, month: 9, day: 10, hour: 13, minute: 31)
        let result = await NotificationCenterBridge(context: context, center: center)
            .handle(actionIdentifier: NotificationActionID.done.rawValue, delivered: nudge, now: after, calendar: Self.calendar)

        XCTAssertEqual(result, .completed(title: nudge.title))
        XCTAssertEqual(try walkDays().map(\.date), [walkDay])
        XCTAssertEqual(try walkDays().map(\.status), [.done])
        XCTAssertFalse(center.pending.contains { $0.identifier.hasSuffix(".20260910") && $0.payload.kind == .walk })
        XCTAssertTrue(center.pending.contains { $0.identifier == "anchor.walk.first.20260911" })
    }

    func testWalkSkipTodayWritesASkippedDay() async throws {
        let nudge = try await walkNudge("anchor.walk.first.20260910", at: 13, 30)
        let after = Self.date(year: 2026, month: 9, day: 10, hour: 13, minute: 31)
        let result = await NotificationCenterBridge(context: context, center: center)
            .handle(actionIdentifier: NotificationActionID.skipToday.rawValue, delivered: nudge, now: after, calendar: Self.calendar)

        XCTAssertEqual(result, .skipped)
        XCTAssertEqual(try walkDays().map(\.status), [.skipped])
        XCTAssertEqual(try walkDays().map(\.date), [walkDay])
        XCTAssertFalse(center.pending.contains { $0.identifier == "anchor.walk.second.20260910" })
    }

    func testWalkLaterRepostsOnceIn30Minutes() async throws {
        let nudge = try await walkNudge("anchor.walk.first.20260910", at: 13, 30)
        let after = Self.date(year: 2026, month: 9, day: 10, hour: 13, minute: 31)
        let bridge = NotificationCenterBridge(context: context, center: center)
        _ = await bridge.handle(actionIdentifier: NotificationActionID.later.rawValue, delivered: nudge, now: after, calendar: Self.calendar)

        let again = try XCTUnwrap(center.pending.first { $0.identifier == "anchor.walk.first.20260910.later" })
        XCTAssertEqual(again.fireAt, Self.date(year: 2026, month: 9, day: 10, hour: 14, minute: 1))
        XCTAssertEqual(again.payload.categoryID, NotificationCategoryID.walkAgain.rawValue)
        XCTAssertTrue(try walkDays().isEmpty)

        // Later on the nudge it brought back (only possible from an older category) doesn't repeat it.
        let repost = try XCTUnwrap(center.deliver(again.identifier, at: again.fireAt ?? after))
        let later = Self.date(year: 2026, month: 9, day: 10, hour: 14, minute: 2)
        _ = await bridge.handle(actionIdentifier: NotificationActionID.later.rawValue, delivered: repost, now: later, calendar: Self.calendar)
        XCTAssertFalse(center.pending.contains { $0.identifier.hasSuffix(".later") })
    }

    // MARK: Steps (PLAN-016 task 5)

    private func stepsPreferences(countSteps: Bool = true) throws {
        try insertProfileWithWalksOnly()
        let preferences = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
        preferences.stepCountEnabled = countSteps
        try context.save()
    }

    func testReachingTheStepTargetWritesTheDayDoneWithItsCountOnce() async throws {
        try stepsPreferences()
        let counter = FakeStepCounter(steps: 8200)
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar, stepCounter: counter)

        XCTAssertEqual(counter.reads, 1)
        XCTAssertEqual(try walkDays().map(\.status), [.done])
        XCTAssertEqual(try walkDays().map(\.stepCount), [8200])
        XCTAssertEqual(try walkDays().map(\.date), [walkDay])
        XCTAssertFalse(center.pending.contains { $0.identifier.hasSuffix(".20260910") && $0.payload.kind == .walk })

        counter.steps = 8900
        await NotificationScheduler.refresh(context: context, center: center, now: now.addingTimeInterval(600), calendar: Self.calendar, stepCounter: counter)
        XCTAssertEqual(try walkDays().count, 1)
        XCTAssertEqual(try walkDays().map(\.stepCount), [8900])
    }

    func testUnderTheTargetStepsAreStoredOnlyOnAnAnsweredDay() async throws {
        try stepsPreferences()
        let counter = FakeStepCounter(steps: 5200)
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar, stepCounter: counter)
        XCTAssertTrue(try walkDays().isEmpty)
        let evening = try XCTUnwrap(center.pending.first { $0.identifier == "anchor.walk.second.20260910" })
        XCTAssertEqual(evening.title, "About 2,800 steps to go")

        let store = LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: now, calendar: Self.calendar))
        store.setWalk(.skipped, on: now)
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar, stepCounter: counter)
        XCTAssertEqual(try walkDays().map(\.status), [.skipped])
        XCTAssertEqual(try walkDays().map(\.stepCount), [5200])
    }

    func testStepCountingOffOrNoStepsKeepsTheNudgesAsTheyWere() async throws {
        try stepsPreferences(countSteps: false)
        let counter = FakeStepCounter(steps: 9000)
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar, stepCounter: counter)
        XCTAssertEqual(counter.reads, 0)
        XCTAssertTrue(try walkDays().isEmpty)
        XCTAssertEqual(center.pending.first { $0.identifier == "anchor.walk.second.20260910" }?.title, "Evening walk")

        // On, but no steps (denied, no pedometer, or an error): as before.
        let preferences = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
        preferences.stepCountEnabled = true
        try context.save()
        counter.steps = nil
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar, stepCounter: counter)
        XCTAssertEqual(counter.reads, 1)
        XCTAssertTrue(try walkDays().isEmpty)
        XCTAssertEqual(center.pending.first { $0.identifier == "anchor.walk.second.20260910" }?.title, "Evening walk")
    }

    /// Fix 1: a refresh never makes the first read, which would show the iOS prompt.
    func testRefreshReadsNoStepsBeforeMotionAndFitnessIsAllowed() async throws {
        try stepsPreferences()
        let counter = FakeStepCounter(steps: 9000)
        for access in [StepCountAccess.notDetermined, .denied, .unavailable] {
            counter.access = access
            await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar, stepCounter: counter)
        }
        XCTAssertEqual(counter.reads, 0)
        XCTAssertTrue(try walkDays().isEmpty)
        XCTAssertEqual(center.pending.first { $0.identifier == "anchor.walk.second.20260910" }?.title, "Evening walk")
    }

    func testTheWalkRowShowsStepsUnlessTheAnswerSaysMore() {
        let cases: [(WalkDayStatus?, Int?, WalkTodayRow.Content)] = [
            (nil, nil, .answer),
            (.done, nil, .answer),
            (.skipped, nil, .answer),
            (nil, 5200, .steps(5200, reached: false)),
            (nil, 8000, .steps(8000, reached: true)),
            (.done, 5200, .answer),
            (.done, 8400, .steps(8400, reached: true)),
            (.skipped, 5200, .answer),
            (.skipped, 8400, .answer)
        ]
        for (status, steps, expected) in cases {
            XCTAssertEqual(WalkTodayRow.content(status: status, steps: steps, target: 8000), expected, "\(String(describing: status)), \(String(describing: steps))")
        }
    }

    func testGymSkipStopsTodaysGymReminder() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let exercise = try insertBlock("Gym", kind: .exercise, hour: 11)
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        let gym = try XCTUnwrap(center.pending.first { $0.identifier == "anchor.gym.day.20260910" })
        XCTAssertEqual(gym.payload.relatedIDs, [exercise.id])
        XCTAssertEqual(gym.payload.categoryID, NotificationCategoryID.gym.rawValue)

        let delivered = try XCTUnwrap(center.deliver(gym.identifier, at: now))
        let result = await NotificationCenterBridge(context: context, center: center)
            .handle(actionIdentifier: NotificationActionID.skip.rawValue, delivered: delivered, now: now, calendar: Self.calendar)

        XCTAssertEqual(result, .skipped)
        XCTAssertFalse(center.pending.contains { $0.identifier == "anchor.gym.day.20260910" })
        let events = try context.fetch(FetchDescriptor<NotificationEvent>())
        XCTAssertTrue(events.contains { $0.kind == .gym && $0.outcome == .skipped })
    }

    func testGymStartOpensWorkoutAndRecordsStarted() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let inbox = DeepLinkInbox()
        let bridge = NotificationCenterBridge(context: context, center: center, deepLinks: inbox)

        let result = await bridge.handle(
            actionIdentifier: NotificationActionID.start.rawValue,
            delivered: delivered(identifier: "anchor.gym.day.20260910", kind: .gym, category: .gym, plannedAt: now),
            now: now,
            calendar: Self.calendar
        )

        XCTAssertEqual(result, .openWorkout)
        XCTAssertEqual(inbox.requestedRoute, .workout)
        let event = try XCTUnwrap(try actionEvents().first)
        XCTAssertEqual(event.outcome, .started)
    }

    /// PLAN-019 P19-D: at home, Log workout opens the Workout screen, which is the workout log.
    func testLogWorkoutAtHomeOpensTheWorkoutLog() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let inbox = DeepLinkInbox()
        let bridge = NotificationCenterBridge(context: context, center: center, deepLinks: inbox)

        let result = await bridge.handle(
            actionIdentifier: NotificationActionID.logWorkout.rawValue,
            delivered: delivered(identifier: "anchor.gym.day.20260910", kind: .gym, category: .gymHome, plannedAt: now),
            now: now,
            calendar: Self.calendar
        )

        XCTAssertEqual(result, .openWorkout)
        XCTAssertEqual(inbox.requestedRoute, .workout)
        XCTAssertEqual(try actionEvents().first?.outcome, .started)
        let category = try XCTUnwrap(NotificationScheduler.categories().first { $0.identifier == "anchor.gym.home" })
        XCTAssertEqual(category.actions.map(\.title), ["Log workout"])
        XCTAssertTrue(category.actions[0].options.contains(.foreground))
    }

    func testBlockDoneCompletesTheBlockWithoutOpeningTheApp() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let block = try insertBlock("Standup", kind: .work, hour: 11)
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        let reminder = try XCTUnwrap(center.pending.first { $0.payload.kind == .timeBlock })
        XCTAssertEqual(reminder.payload.categoryID, NotificationCategoryID.block.rawValue)

        let delivered = try XCTUnwrap(center.deliver(reminder.identifier, at: now))
        let result = await NotificationCenterBridge(context: context, center: center)
            .handle(actionIdentifier: NotificationActionID.done.rawValue, delivered: delivered, now: now, calendar: Self.calendar)

        XCTAssertEqual(result, .completed(title: "Standup"))
        let completions = LocalSwiftDataStore(context: context).activeActivityEvents()
        XCTAssertEqual(completions.filter { $0.kind == .completed }.compactMap(\.timeBlockID), [block.id])
        XCTAssertFalse(center.pending.contains { $0.payload.kind == .timeBlock })
    }

    // MARK: - Follow-up (PLAN-012)

    private func pendingFollowUps() -> [String] {
        center.pending.map(\.identifier).filter { $0.hasSuffix(".again") }
    }

    func testDoneOnABlockReminderRemovesItsFollowUp() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        _ = try insertBlock("Standup", kind: .work, hour: 11)
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        let reminder = try XCTUnwrap(center.pending.first { $0.payload.kind == .timeBlock && !$0.identifier.hasSuffix(".again") })
        XCTAssertEqual(pendingFollowUps(), [reminder.identifier + ".again"])

        let delivered = try XCTUnwrap(center.deliver(reminder.identifier, at: now))
        await NotificationCenterBridge(context: context, center: center)
            .handle(actionIdentifier: NotificationActionID.done.rawValue, delivered: delivered, now: now, calendar: Self.calendar)

        XCTAssertTrue(pendingFollowUps().isEmpty)
    }

    func testAnIgnoredReminderKeepsItsFollowUpAndTheFollowUpIsNotRepeated() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        _ = try insertBlock("Standup", kind: .work, hour: 11)
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        let reminder = try XCTUnwrap(center.pending.first { $0.payload.kind == .timeBlock && !$0.identifier.hasSuffix(".again") })
        let fire = try XCTUnwrap(reminder.fireAt)
        _ = center.deliver(reminder.identifier, at: fire)

        let later = fire.addingTimeInterval(5 * 60)
        await NotificationScheduler.refresh(context: context, center: center, now: later, calendar: Self.calendar)
        XCTAssertEqual(pendingFollowUps(), [reminder.identifier + ".again"])

        let followUpFire = fire.addingTimeInterval(20 * 60)
        _ = center.deliver(reminder.identifier + ".again", at: followUpFire)
        await NotificationScheduler.refresh(context: context, center: center, now: followUpFire, calendar: Self.calendar)
        XCTAssertTrue(center.pending.filter { $0.payload.kind == .timeBlock }.isEmpty)
    }

    func testDismissingTheReminderRemovesItsFollowUp() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        _ = try insertBlock("Standup", kind: .work, hour: 11)
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        let reminder = try XCTUnwrap(center.pending.first { $0.payload.kind == .timeBlock && !$0.identifier.hasSuffix(".again") })
        let delivered = try XCTUnwrap(center.deliver(reminder.identifier, at: now))

        _ = await NotificationCenterBridge(context: context, center: center)
            .handle(actionIdentifier: "com.apple.UNNotificationDismissActionIdentifier", delivered: delivered, now: now, calendar: Self.calendar)

        XCTAssertTrue(pendingFollowUps().isEmpty)
        XCTAssertNotNil(container)
    }

    func testBlockSkipStopsItsReminder() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        _ = try insertBlock("Standup", kind: .work, hour: 11)
        _ = try insertBlock("Review", kind: .work, hour: 15)
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        let first = try XCTUnwrap(center.pending.filter { $0.payload.kind == .timeBlock }.min { ($0.fireAt ?? now) < ($1.fireAt ?? now) })

        let delivered = try XCTUnwrap(center.deliver(first.identifier, at: now))
        await NotificationCenterBridge(context: context, center: center)
            .handle(actionIdentifier: NotificationActionID.skip.rawValue, delivered: delivered, now: now, calendar: Self.calendar)
        // Re-plan from earlier in the day: the skipped block must not come back.
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)

        XCTAssertEqual(center.pending.filter { $0.payload.kind == .timeBlock }.map(\.title), ["Review", "Still on for Review?"])
    }

    func testPlus15KeepsActionsAndBedtimeIgnoresQuietHours() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let bridge = NotificationCenterBridge(context: context, center: center)
        let bedtimeAt = Self.date(year: 2026, month: 9, day: 10, hour: 22, minute: 30)

        await bridge.handle(
            actionIdentifier: NotificationActionID.plus15.rawValue,
            delivered: delivered(identifier: "anchor.bedtime.night.20260910", kind: .bedtime, category: .bedtime, plannedAt: bedtimeAt),
            now: bedtimeAt,
            calendar: Self.calendar
        )
        await bridge.handle(
            actionIdentifier: NotificationActionID.plus15.rawValue,
            delivered: delivered(identifier: "anchor.block.x.20260910", kind: .timeBlock, category: .block, plannedAt: now),
            now: now,
            calendar: Self.calendar
        )

        let bedtime = try XCTUnwrap(center.pending.first { $0.identifier == "anchor.snooze.anchor.bedtime.night.20260910" })
        XCTAssertEqual(bedtime.fireAt, Self.date(year: 2026, month: 9, day: 10, hour: 22, minute: 45))
        XCTAssertEqual(bedtime.payload.categoryID, NotificationCategoryID.bedtime.rawValue)
        let block = try XCTUnwrap(center.pending.first { $0.identifier == "anchor.snooze.anchor.block.x.20260910" })
        XCTAssertEqual(block.fireAt, Self.date(year: 2026, month: 9, day: 10, hour: 9, minute: 15))
        XCTAssertEqual(block.payload.categoryID, NotificationCategoryID.block.rawValue)
    }

    func testWindDownIsAcknowledgedOnly() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let result = await NotificationCenterBridge(context: context, center: center).handle(
            actionIdentifier: NotificationActionID.windDown.rawValue,
            delivered: delivered(identifier: "anchor.bedtime.night.20260910", kind: .bedtime, category: .bedtime, plannedAt: now),
            now: now,
            calendar: Self.calendar
        )
        XCTAssertEqual(result, .completed(title: "Reminder"))
        let event = try XCTUnwrap(try actionEvents().first)
        XCTAssertEqual(event.kind, .bedtime)
        XCTAssertEqual(event.outcome, .completed)
    }

    func testOnlyGymAndBlockRemindersAreTimeSensitive() {
        let sensitive = NotificationKind.allCases.filter(\.isTimeSensitive)
        XCTAssertEqual(Set(sensitive), [.gym, .timeBlock])
    }

    func testTodayBannerShowsOnlyWhenIOSBlocksReminders() {
        let states: [(NotificationStatus.State, Bool)] = [
            (.on, false), (.allRemindersOff, false), (.notAskedYet, true), (.deniedInSettings, true)
        ]
        for (state, expected) in states {
            XCTAssertEqual(NotificationStatus(state: state, nextReminderAt: nil).needsAttention, expected, "\(state)")
        }
    }

    // MARK: - Review fixes

    func testAutomaticRefreshIsOffInUnitTests() {
        XCTAssertFalse(NotificationScheduler.automaticRefreshEnabled)
    }

    /// Review H2: overlapping refreshes run one after another, so the last settings win.
    func testOverlappingRefreshesEndWithTheLatestPlan() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let preferences = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
        preferences.gymEnabled = false
        preferences.bedtimeEnabled = true
        preferences.bedtimeMinute = 45
        try context.save()
        let first = Task { await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar) }
        preferences.bedtimeHour = 23
        preferences.bedtimeMinute = 0
        try context.save()
        let second = Task { await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar) }
        await first.value
        await second.value
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)

        let tonight = try XCTUnwrap(center.pending.first { $0.identifier == "anchor.bedtime.night.20260910" })
        XCTAssertEqual(tonight.fireAt, Self.date(year: 2026, month: 9, day: 10, hour: 23, minute: 0))
        XCTAssertEqual(center.pending.filter { $0.payload.kind == .bedtime }.count, NotificationPlanner.horizonDays)
    }

    func testBackgroundRefreshNeverAsksForPermission() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        context.insert(GymScheduleDay(weekday: 2, splitDay: .upperA))
        try context.save()
        center.status = .notDetermined

        await NotificationScheduler.refresh(
            context: context, center: center, now: now, calendar: Self.calendar, mayRequestAuthorization: false
        )

        XCTAssertEqual(center.authorizationRequests, 0)
        XCTAssertEqual(center.addCount, 0)
    }

    /// Review M4: a snooze whose reason has gone is removed on the next refresh.
    func testSnoozesAreRemovedOnceTheirReasonIsGone() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let block = try insertBlock("Standup", kind: .work, hour: 11)
        let bridge = NotificationCenterBridge(context: context, center: center)
        await bridge.handle(
            actionIdentifier: NotificationActionID.plus15.rawValue,
            delivered: delivered(identifier: "anchor.gym.day.20260910", kind: .gym, category: .gym, plannedAt: now),
            now: now, calendar: Self.calendar
        )
        await bridge.handle(
            actionIdentifier: NotificationActionID.plus15.rawValue,
            delivered: delivered(identifier: "anchor.block.b.20260910", kind: .timeBlock, relatedIDs: [block.id], category: .block, plannedAt: now),
            now: now, calendar: Self.calendar
        )
        XCTAssertEqual(center.pending.filter { $0.identifier.hasPrefix(NotificationPlanner.snoozePrefix) }.count, 2)

        let session = WorkoutSession(date: now, splitDay: .upperA, notes: nil)
        context.insert(session)
        context.insert(SetLog(exerciseName: "Bench Press", weightKg: 60, reps: 8, setNumber: 1, session: session))
        context.insert(ActivityCompletionEvent(kind: .completed, timeBlockID: block.id, plannedTitle: "Standup", actualTitle: "Standup"))
        try context.save()
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)

        XCTAssertTrue(center.pending.filter { $0.identifier.hasPrefix(NotificationPlanner.snoozePrefix) }.isEmpty)
    }

    // MARK: - Delivery history (D6)

    func testDeliveredNotificationsAreRecordedOnceAcrossRefreshes() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let plannedAt = Self.date(year: 2026, month: 9, day: 10, hour: 7, minute: 0)
        center.delivered = [
            delivered(identifier: "anchor.gym.day.20260910", kind: .gym, category: .gym, plannedAt: plannedAt),
            DeliveredNotification(
                identifier: "other.app.1", deliveredAt: plannedAt, title: "", body: "",
                payload: NotificationPayload(userInfo: [:], fallbackCategoryID: "")
            )
        ]

        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)

        let events = try context.fetch(FetchDescriptor<NotificationEvent>())
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.requestIdentifier, "anchor.gym.day.20260910")
        XCTAssertEqual(events.first?.outcome, .delivered)
        XCTAssertEqual(events.first?.plannedFireAt, plannedAt)
        XCTAssertEqual(events.first?.kind, .gym)
    }

    func testForegroundDeliveryAndSyncDoNotDuplicate() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        let item = delivered(identifier: "anchor.bedtime.night.20260910", kind: .bedtime, category: .bedtime, plannedAt: now)
        XCTAssertTrue(NotificationScheduler.recordDeliveryIfMissing(item, context: context))
        center.delivered = [item]

        await NotificationScheduler.syncDeliveredHistory(context: context, center: center)

        let delivered = try context.fetch(FetchDescriptor<NotificationEvent>()).filter { $0.outcome == .delivered }
        XCTAssertEqual(delivered.count, 1)
    }

    func testActingOnANotificationAlsoRecordsItsDelivery() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        await NotificationCenterBridge(context: context, center: center).handle(
            actionIdentifier: NotificationActionID.view.rawValue,
            delivered: delivered(identifier: "anchor.gym.day.20260910", kind: .gym, category: .gym, plannedAt: now),
            now: now,
            calendar: Self.calendar
        )
        let outcomes = try context.fetch(FetchDescriptor<NotificationEvent>()).map(\.outcome)
        XCTAssertEqual(Set(outcomes), [.delivered, .opened])
    }

    // MARK: - Ledger (PLAN-008 M3)

    func testRefreshRecordsWhatItSchedulesOnce() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        context.insert(GymScheduleDay(weekday: 2, splitDay: .upperA))
        try context.save()
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        let first = try ledger()
        XCTAssertEqual(Set(first.filter { $0.outcome == .scheduled }.map(\.requestIdentifier)),
                       Set(center.pending.map(\.identifier)))
        await NotificationScheduler.refresh(context: context, center: center, now: now.addingTimeInterval(60), calendar: Self.calendar)
        XCTAssertEqual(try ledger().count, first.count, "An unchanged plan adds nothing to the ledger")
    }

    func testAReminderThatFiredAndWasClearedStillCountsAsDelivered() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        context.insert(GymScheduleDay(weekday: 2, splitDay: .upperA))
        try context.save()
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        let gym = try XCTUnwrap(center.pending.filter { $0.payload.kind == .gym }.min { $0.fireAt! < $1.fireAt! })
        let fireAt = try XCTUnwrap(gym.fireAt)
        _ = center.deliver(gym.identifier, at: fireAt)
        center.delivered = [] // cleared from Notification Center before Anchor ran
        let after = fireAt.addingTimeInterval(3_600)
        await NotificationScheduler.refresh(context: context, center: center, now: after, calendar: Self.calendar)
        let inferred = NotificationLedger.inferredDeliveries(try entries(), now: after)
        XCTAssertEqual(inferred.map(\.identifier), [gym.identifier])
        XCTAssertEqual(inferred.first?.kind, .gym)
    }

    func testAReminderTakenBackBeforeItsTimeDoesNotCount() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        context.insert(GymScheduleDay(weekday: 2, splitDay: .upperA))
        try context.save()
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        let fireAt = try XCTUnwrap(center.pending.compactMap(\.fireAt).max())
        let prefs = try XCTUnwrap(context.fetch(FetchDescriptor<NotificationPreferences>()).first)
        prefs.gymEnabled = false
        prefs.periodicTasksEnabled = false
        try context.save()
        await NotificationScheduler.refresh(context: context, center: center, now: now.addingTimeInterval(60), calendar: Self.calendar)
        XCTAssertTrue(center.pending.filter { $0.payload.kind == .gym }.isEmpty)
        XCTAssertFalse(try ledger().filter { $0.outcome == .withdrawn }.isEmpty)
        XCTAssertTrue(NotificationLedger.inferredDeliveries(try entries(), now: fireAt.addingTimeInterval(60)).isEmpty)
    }

    func testNothingCountsWhileNotificationsAreOff() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        context.insert(GymScheduleDay(weekday: 2, splitDay: .upperA))
        try context.save()
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar)
        let fireAt = try XCTUnwrap(center.pending.compactMap(\.fireAt).max())
        center.status = .denied
        await NotificationScheduler.refresh(context: context, center: center, now: now.addingTimeInterval(60), calendar: Self.calendar)
        await NotificationScheduler.refresh(context: context, center: center, now: now.addingTimeInterval(120), calendar: Self.calendar)
        XCTAssertTrue(NotificationLedger.inferredDeliveries(try entries(), now: fireAt.addingTimeInterval(60)).isEmpty)
        let withdrawn = try ledger().filter { $0.outcome == .withdrawn }
        XCTAssertEqual(withdrawn.count, Set(withdrawn.map(\.requestIdentifier)).count, "Recorded once per reminder")
    }

    func testTheWidgetSnapshotIsWrittenEvenWhenNotificationsAreDenied() async throws {
        try insertProfileAndPreferences(gymOnly: true)
        try context.save()
        center.status = .denied
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }

        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: Self.calendar, widgetSnapshotURL: url)

        XCTAssertNotNil(WidgetSnapshot.read(from: url))
    }

    func testAMovedReminderCountsOnlyAtItsNewTimeAndAFiredOneThatReturnsCountsTwice() {
        let id = "anchor.block.x.20260910"
        func entry(_ outcome: NotificationOutcome, fire: Int, at: Int) -> NotificationLedger.Entry {
            .init(identifier: id, kind: .timeBlock, outcome: outcome,
                  fireAt: Self.date(year: 2026, month: 9, day: 10, hour: fire, minute: 0),
                  createdAt: Self.date(year: 2026, month: 9, day: 10, hour: at, minute: 0), relatedRecordID: nil)
        }
        let evening = Self.date(year: 2026, month: 9, day: 10, hour: 20, minute: 0)
        let moved = [entry(.scheduled, fire: 15, at: 9), entry(.scheduled, fire: 16, at: 12)]
        XCTAssertEqual(NotificationLedger.inferredDeliveries(moved, now: evening).map(\.fireAt),
                       [Self.date(year: 2026, month: 9, day: 10, hour: 16, minute: 0)])
        let returned = [entry(.scheduled, fire: 10, at: 9), entry(.scheduled, fire: 18, at: 11)]
        XCTAssertEqual(NotificationLedger.inferredDeliveries(returned, now: evening).count, 2)
        let upcoming = [entry(.scheduled, fire: 21, at: 9)]
        XCTAssertTrue(NotificationLedger.inferredDeliveries(upcoming, now: evening).isEmpty, "Not yet due")
    }

    private func ledger() throws -> [NotificationEvent] {
        try context.fetch(FetchDescriptor<NotificationEvent>()).filter { $0.outcome == .scheduled || $0.outcome == .withdrawn }
    }

    private func entries() throws -> [NotificationLedger.Entry] {
        try ledger().map {
            NotificationLedger.Entry(identifier: $0.requestIdentifier, kind: $0.kind, outcome: $0.outcome,
                                     fireAt: $0.plannedFireAt, createdAt: $0.createdAt, relatedRecordID: $0.relatedRecordID)
        }
    }

    // MARK: - Helpers

    private func actionEvents() throws -> [NotificationEvent] {
        try context.fetch(FetchDescriptor<NotificationEvent>()).filter { $0.outcome != .delivered }
    }

    @discardableResult
    private func insertBlock(_ title: String, kind: ActivityKind, hour: Int) throws -> TimeBlock {
        let activity = Activity(title: title, kind: kind)
        context.insert(activity)
        let start = Self.date(year: 2026, month: 9, day: 10, hour: hour, minute: 0)
        let block = TimeBlock(startAt: start, endAt: start.addingTimeInterval(3600), kind: .commitment, activityID: activity.id)
        context.insert(block)
        try context.save()
        return block
    }

    private func insertProfileAndPreferences(gymOnly: Bool = false, tasksOnly: Bool = false) throws {
        context.insert(UserProfile(currentMode: .normal))
        let preferences = NotificationPreferences()
        preferences.gymEnabled = !tasksOnly
        preferences.periodicTasksEnabled = !gymOnly
        preferences.movementEnabled = !(gymOnly || tasksOnly)
        preferences.bedtimeEnabled = !(gymOnly || tasksOnly)
        preferences.briefingEnabled = !(gymOnly || tasksOnly)
        preferences.walkEnabled = !(gymOnly || tasksOnly)
        context.insert(preferences)
        try context.save()
    }

    private func insertProfileWithWalksOnly() throws {
        try insertProfileAndPreferences(gymOnly: true)
        let preferences = try XCTUnwrap(try context.fetch(FetchDescriptor<NotificationPreferences>()).first)
        preferences.gymEnabled = false
        preferences.walkEnabled = true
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

/// Today's steps, set by the test (PLAN-016 task 5). Counts reads.
final class FakeStepCounter: StepCounting, @unchecked Sendable {
    var steps: Int?
    private(set) var reads = 0

    init(steps: Int?) {
        self.steps = steps
    }

    var access: StepCountAccess = .authorized

    func stepsToday(now: Date, calendar: Calendar) async -> Int? {
        reads += 1
        return steps
    }
}
