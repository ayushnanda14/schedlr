import XCTest
@testable import Anchor

final class NotificationPlannerTests: XCTestCase {
    private let now = date(year: 2026, month: 9, day: 10, hour: 9, minute: 0)
    private var planner: NotificationPlanner { NotificationPlanner(calendar: calendar) }

    func testAwayKeepsBedtimeAndDropsGymMovementAndTasks() {
        let planned = planner.plan(
            now: now,
            mode: .away,
            lateNight: false,
            preferences: .default,
            gymDays: [GymReminderDay(weekday: 5, title: "Upper A", isRest: false)],
            tasks: [dueTask(title: "Laundry")]
        )
        XCTAssertEqual(Set(planned.map(\.kind)), [.bedtime])
    }

    /// PLAN-019 P19-D: at home the workout reminder asks you to log what you did, with Log
    /// workout; at the gym it stays as it was. Same days and time either way.
    func testAtHomeTheWorkoutReminderAsksYouToLogIt() throws {
        func reminder(_ place: TrainingPlace) -> PlannedNotification? {
            planner.plan(
                now: now, mode: .normal, lateNight: false, preferences: only(\.gymEnabled),
                gymDays: [GymReminderDay(weekday: 2, title: "Upper A", isRest: false, place: place)], tasks: []
            ).first { $0.kind == .gym }
        }
        let home = try XCTUnwrap(reminder(.home))
        XCTAssertEqual(home.title, "Workout time")
        XCTAssertEqual(home.body, "Log what you did today — tick or type it.")
        XCTAssertEqual(home.actions, [.logWorkout])
        XCTAssertEqual(home.categoryID, .gymHome)

        let gym = try XCTUnwrap(reminder(.gym))
        XCTAssertEqual(gym.title, "Upper A today")
        XCTAssertEqual(gym.body, "It's on your plan.")
        XCTAssertEqual(gym.actions, [.start, .plus15, .skip])
        XCTAssertEqual(gym.categoryID, .gym)
        XCTAssertEqual(home.fireAt, gym.fireAt)
        XCTAssertEqual(home.identifier, gym.identifier)
    }

    func testTheBriefingComesInAwayModeWithOneViewAction() {
        let briefing = BriefingReminder(day: date(year: 2026, month: 9, day: 11, hour: 0, minute: 0), fireAt: date(year: 2026, month: 9, day: 11, hour: 7, minute: 0), summary: "A clear day.")
        let planned = planner.plan(
            now: now, mode: .away, lateNight: false, preferences: .default,
            gymDays: [], tasks: [], briefings: [briefing]
        )
        let item = planned.first { $0.kind == .morningBriefing }
        XCTAssertEqual(item?.identifier, "anchor.briefing.morning.20260911")
        XCTAssertEqual(item?.body, "A clear day.")
        XCTAssertEqual(item?.actions, [.view])
        XCTAssertEqual(item?.categoryID, .briefing)
        XCTAssertEqual(item?.fireAt, briefing.fireAt)

        var off = NotificationPreferenceSnapshot.default
        off.briefingEnabled = false
        XCTAssertFalse(planner.plan(now: now, mode: .normal, lateNight: false, preferences: off, gymDays: [], tasks: [], briefings: [briefing])
            .contains { $0.kind == .morningBriefing })
    }

    /// An early wake (05:30) inside quiet hours: the briefing still comes at wake, with the alarm.
    func testQuietHoursDoNotMoveAnEarlyBriefing() {
        let briefing = BriefingReminder(day: date(year: 2026, month: 9, day: 11, hour: 0, minute: 0), fireAt: date(year: 2026, month: 9, day: 11, hour: 5, minute: 30), summary: "x")
        let planned = planner.plan(now: now, mode: .normal, lateNight: false, preferences: .default, gymDays: [], tasks: [], briefings: [briefing])
        XCTAssertEqual(planned.first { $0.kind == .morningBriefing }?.fireAt, date(year: 2026, month: 9, day: 11, hour: 5, minute: 30))
    }

    func testQuietHoursMoveGymPastTheBoundary() {
        var preferences = NotificationPreferenceSnapshot.default
        preferences.gymHour = 23
        preferences.gymMinute = 0
        preferences.movementEnabled = false
        preferences.periodicTasksEnabled = false
        let planned = planner.plan(
            now: now,
            mode: .normal,
            lateNight: false,
            preferences: preferences,
            gymDays: [GymReminderDay(weekday: 5, title: "Upper A", isRest: false)],
            tasks: []
        )
        let gym = planned.first { $0.kind == .gym }
        XCTAssertEqual(calendar.component(.hour, from: gym?.fireAt ?? now), 6)
        XCTAssertEqual(calendar.component(.minute, from: gym?.fireAt ?? now), 0)
    }

    func testMultipleDueTasksAreBatched() {
        let planned = planner.plan(
            now: now,
            mode: .livingAlone,
            lateNight: false,
            preferences: .default,
            gymDays: [],
            tasks: [dueTask(title: "Laundry"), dueTask(title: "Dishes"), dueTask(title: "Room")]
        )
        let batch = planned.first { $0.kind == .periodicTaskBatch }
        XCTAssertNotNil(batch)
        XCTAssertEqual(batch?.relatedRecordIDs.count, 3)
        XCTAssertEqual(batch?.actions.contains(.done), false)
        XCTAssertEqual(batch?.reason.contains("Grouped"), true)
    }

    func testSingleDueTaskStaysActionable() {
        var preferences = NotificationPreferenceSnapshot.default
        preferences.gymEnabled = false
        preferences.movementEnabled = false
        preferences.bedtimeEnabled = false
        preferences.walkEnabled = false
        let planned = planner.plan(
            now: now,
            mode: .livingAlone,
            lateNight: false,
            preferences: preferences,
            gymDays: [],
            tasks: [dueTask(title: "Laundry", overdue: true)]
        )
        XCTAssertEqual(planned.count, 1)
        XCTAssertEqual(planned.first?.kind, .periodicTask)
        XCTAssertEqual(planned.first?.title, "Task overdue")
        XCTAssertEqual(planned.first?.actions.contains(.done), true)
    }

    func testTimeZoneKeepsLocalGymHour() {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = TimeZone(identifier: "America/New_York")!
        let local = NotificationPlanner(calendar: newYork)
        let localNow = newYork.date(from: DateComponents(
            calendar: newYork, year: 2026, month: 9, day: 10, hour: 9, minute: 0
        ))!
        var preferences = NotificationPreferenceSnapshot.default
        preferences.movementEnabled = false
        preferences.periodicTasksEnabled = false
        preferences.bedtimeEnabled = false
        let planned = local.plan(
            now: localNow,
            mode: .normal,
            lateNight: false,
            preferences: preferences,
            gymDays: [GymReminderDay(weekday: 6, title: "Upper A", isRest: false)],
            tasks: []
        )
        let gym = planned.first { $0.kind == .gym }
        XCTAssertNotNil(gym)
        XCTAssertEqual(newYork.component(.hour, from: gym?.fireAt ?? localNow), 7)
    }

    /// Movement breaks and walk nudges (PLAN-016) are the low-priority kinds.
    func testCapDropsMovementFirst() {
        var preferences = NotificationPreferenceSnapshot.default
        preferences.batchLowPriority = false
        let full = planner.plan(
            now: now,
            mode: .normal,
            lateNight: false,
            preferences: preferences,
            gymDays: [GymReminderDay(weekday: 2, title: "Upper A", isRest: false)],
            tasks: [dueTask(title: "Laundry")]
        )
        let nonMovement = full.filter { $0.kind != .movement && $0.kind != .walk }.count
        let capped = planner.plan(
            now: now,
            mode: .normal,
            lateNight: false,
            preferences: preferences,
            gymDays: [GymReminderDay(weekday: 2, title: "Upper A", isRest: false)],
            tasks: [dueTask(title: "Laundry")],
            limit: nonMovement
        )
        XCTAssertGreaterThan(full.count, nonMovement)
        XCTAssertEqual(capped.count, nonMovement)
        XCTAssertFalse(capped.contains { $0.kind == .movement || $0.kind == .walk })
        XCTAssertTrue(capped.contains { $0.kind == .periodicTask })
        XCTAssertTrue(capped.contains { $0.kind == .bedtime })
        XCTAssertTrue(capped.contains { $0.kind == .gym })
    }

    func testDefaultPlanStaysUnderTheCap() {
        var preferences = NotificationPreferenceSnapshot.default
        preferences.batchLowPriority = false
        let planned = planner.plan(
            now: now,
            mode: .normal,
            lateNight: false,
            preferences: preferences,
            gymDays: (1...7).map { GymReminderDay(weekday: $0, title: "Upper A", isRest: false) },
            tasks: (0..<10).map { dueTask(title: "Task \($0)") }
        )
        XCTAssertLessThanOrEqual(planned.count, NotificationPlanner.pendingCap)
    }

    func testBatchingReducesMovementCount() {
        var batched = NotificationPreferenceSnapshot.default
        batched.gymEnabled = false
        batched.bedtimeEnabled = false
        batched.periodicTasksEnabled = false
        batched.walkEnabled = false
        batched.batchLowPriority = true
        var hourly = batched
        hourly.batchLowPriority = false
        let batchedPlan = planner.plan(now: now, mode: .normal, lateNight: false, preferences: batched, gymDays: [], tasks: [])
        let hourlyPlan = planner.plan(now: now, mode: .normal, lateNight: false, preferences: hourly, gymDays: [], tasks: [])
        // Thursday and Friday, three batched times each, all after 09:00.
        XCTAssertEqual(batchedPlan.count, 6)
        XCTAssertGreaterThan(hourlyPlan.count, batchedPlan.count)
    }

    // MARK: - Rolling horizon (D3)

    func testGymIsOneShotPerGymDayInsideTheHorizon() {
        let planned = planner.plan(
            now: now,
            mode: .normal,
            lateNight: false,
            preferences: only(\.gymEnabled),
            gymDays: [
                GymReminderDay(weekday: 2, title: "Upper A", isRest: false),
                GymReminderDay(weekday: 5, title: "Lower A", isRest: false),
                GymReminderDay(weekday: 7, title: "Rest", isRest: true)
            ],
            tasks: []
        )
        // Thursday 10 Sep 07:00 has passed and Thursday 17 Sep is outside the 7-day horizon.
        XCTAssertEqual(planned.map(\.identifier), ["anchor.gym.day.20260914"])
        XCTAssertEqual(planned.first?.fireAt, date(year: 2026, month: 9, day: 14, hour: 7, minute: 0))
    }

    /// D10: bedtime used to repeat weekly; now every night in the horizon has its own request.
    func testBedtimeIsPlannedForEveryNightInTheHorizon() {
        let planned = planner.plan(
            now: now, mode: .normal, lateNight: false, preferences: only(\.bedtimeEnabled), gymDays: [], tasks: []
        )
        XCTAssertEqual(planned.count, NotificationPlanner.horizonDays)
        XCTAssertEqual(planned.first?.identifier, "anchor.bedtime.night.20260910")
        XCTAssertEqual(planned.first?.title, "Time to wind down")
        XCTAssertTrue(planned.first?.body.hasPrefix("Bed at ") == true)
        XCTAssertEqual(planned.last?.identifier, "anchor.bedtime.night.20260916")
    }

    /// PLAN-010: a night you've already gone to bed gets no bedtime cue; later nights still do.
    func testANightYouWentToBedHasNoBedtimeCue() {
        let planned = planner.plan(
            now: now, mode: .normal, lateNight: false, preferences: only(\.bedtimeEnabled), gymDays: [], tasks: [],
            bedtimeAnsweredDays: [now]
        )
        XCTAssertEqual(planned.count, NotificationPlanner.horizonDays - 1)
        XCTAssertEqual(planned.first?.identifier, "anchor.bedtime.night.20260911")
    }

    func testABedtimeSnoozeGoesOnceYouveGoneToBed() {
        let snooze = ScheduledNotification(
            identifier: "\(NotificationPlanner.snoozePrefix)anchor.bedtime.night.20260910",
            title: "", body: "", threadIdentifier: "",
            payload: NotificationPayload(kind: .bedtime, reason: "", relatedIDs: [], plannedAt: now, categoryID: ""),
            fireAt: now
        )
        XCTAssertEqual(planner.staleSnoozes(pending: [snooze], blocks: [], gymSuppressedDays: [], tasks: [],
                                            bedtimeAnsweredDays: [now]), [snooze.identifier])
        XCTAssertTrue(planner.staleSnoozes(pending: [snooze], blocks: [], gymSuppressedDays: [], tasks: []).isEmpty)
    }

    func testLateNightSoftensOnlyTonightsBedtime() {
        let planned = planner.plan(
            now: now, mode: .normal, lateNight: true, preferences: only(\.bedtimeEnabled), gymDays: [], tasks: []
        )
        XCTAssertEqual(planned.first?.body, "Get to bed as soon as you can.")
        XCTAssertEqual(planned.dropFirst().filter { $0.body == "Get to bed as soon as you can." }.count, 0)
    }

    func testTaskDueLaterInTheHorizonFiresOnItsDueMorning() {
        var task = dueTask(title: "Laundry")
        task.isDueTodayOrOverdue = false
        task.nextDueDate = date(year: 2026, month: 9, day: 13, hour: 0, minute: 0)
        let planned = planner.plan(
            now: now, mode: .normal, lateNight: false, preferences: only(\.periodicTasksEnabled), gymDays: [], tasks: [task]
        )
        XCTAssertEqual(planned.map(\.identifier), ["anchor.task.\(task.reminderKey).20260913"])
        XCTAssertEqual(planned.first?.fireAt, date(year: 2026, month: 9, day: 13, hour: 8, minute: 0))
    }

    func testTaskDueAfterTheHorizonIsNotPlanned() {
        var task = dueTask(title: "Laundry")
        task.isDueTodayOrOverdue = false
        task.nextDueDate = date(year: 2026, month: 9, day: 20, hour: 0, minute: 0)
        let planned = planner.plan(
            now: now, mode: .normal, lateNight: false, preferences: only(\.periodicTasksEnabled), gymDays: [], tasks: [task]
        )
        XCTAssertTrue(planned.isEmpty)
    }

    func testIdentifiersAreStableAcrossRefreshes() {
        let task = dueTask(title: "Laundry")
        let gymDays = [GymReminderDay(weekday: 2, title: "Upper A", isRest: false)]
        let first = planner.plan(now: now, mode: .normal, lateNight: false, preferences: .default, gymDays: gymDays, tasks: [task])
        let later = planner.plan(now: now.addingTimeInterval(300), mode: .normal, lateNight: false, preferences: .default, gymDays: gymDays, tasks: [task])
        XCTAssertEqual(first.map(\.identifier), later.map(\.identifier))
        XCTAssertEqual(Set(first.map(\.identifier)).count, first.count)
    }

    // MARK: - Plan-driven gym and blocks (D2, D8)

    func testGymFollowsAnExerciseBlockOnAnyDay() {
        let block = timelineBlock("Leg day", day: 11, hour: 17, role: .exercise)
        let planned = planner.plan(
            now: now, mode: .normal, lateNight: false, preferences: only(\.gymEnabled),
            gymDays: [], tasks: [], blocks: [block]
        )
        XCTAssertEqual(planned.map(\.identifier), ["anchor.gym.day.20260911"])
        XCTAssertEqual(planned.first?.fireAt, date(year: 2026, month: 9, day: 11, hour: 16, minute: 50))
        XCTAssertEqual(planned.first?.relatedRecordIDs, [block.id])
        XCTAssertEqual(planned.first?.title, "Leg day")
    }

    func testExerciseBlockReplacesTheFallbackGymTime() {
        let planned = planner.plan(
            now: now, mode: .normal, lateNight: false, preferences: only(\.gymEnabled),
            gymDays: [GymReminderDay(weekday: 2, title: "Upper A", isRest: false)],
            tasks: [], blocks: [timelineBlock("Gym", day: 14, hour: 18, role: .exercise)]
        )
        XCTAssertEqual(planned.count, 1)
        XCTAssertEqual(planned.first?.fireAt, date(year: 2026, month: 9, day: 14, hour: 17, minute: 50))
    }

    func testFallbackGymCopyNoLongerAssumesMorning() {
        let planned = planner.plan(
            now: now, mode: .normal, lateNight: false, preferences: only(\.gymEnabled),
            gymDays: [GymReminderDay(weekday: 2, title: "Upper A", isRest: false)], tasks: []
        )
        XCTAssertEqual(planned.first?.title, "Upper A today")
        XCTAssertEqual(planned.first?.body, "It's on your plan.")
    }

    func testTrainedSkippedOrCompletedDaysGetNoGymReminder() {
        let gymDays = [2, 3, 4].map { GymReminderDay(weekday: $0, title: "Upper A", isRest: false) }
        var done = timelineBlock("Gym", day: 16, hour: 18, role: .exercise)
        done.isDone = true
        let planned = planner.plan(
            now: now, mode: .normal, lateNight: false, preferences: only(\.gymEnabled),
            gymDays: gymDays, tasks: [], blocks: [done],
            gymSuppressedDays: [date(year: 2026, month: 9, day: 14, hour: 0, minute: 0)]
        )
        // Mon 14 trained or skipped, Wed 16 block completed: only Tue 15 is left.
        XCTAssertEqual(planned.map(\.identifier), ["anchor.gym.day.20260915"])
    }

    /// Review H1: once an exercise block's reminder time has passed, the day doesn't fall back to gymHour.
    func testPassedExerciseBlockDoesNotFallBackToGymHour() {
        let early = date(year: 2026, month: 9, day: 14, hour: 5, minute: 55)
        let planned = planner.plan(
            now: early, mode: .normal, lateNight: false, preferences: only(\.gymEnabled),
            gymDays: [GymReminderDay(weekday: 2, title: "Upper A", isRest: false)],
            tasks: [], blocks: [timelineBlock("Gym", day: 14, hour: 6, role: .exercise)]
        )
        XCTAssertFalse(planned.contains { $0.identifier == "anchor.gym.day.20260914" })
    }

    func testBlockSnoozeIsNotMovedByQuietHours() {
        let late = date(year: 2026, month: 9, day: 10, hour: 22, minute: 20)
        let block = planner.snoozeFireDate(from: late, minutes: 15, kind: .timeBlock, preferences: .default)
        let blockGym = planner.snoozeFireDate(from: late, minutes: 15, kind: .gym, relatedIDs: [UUID()], preferences: .default)
        let fallbackGym = planner.snoozeFireDate(from: late, minutes: 15, kind: .gym, preferences: .default)
        XCTAssertEqual(block, date(year: 2026, month: 9, day: 10, hour: 22, minute: 35))
        XCTAssertEqual(blockGym, block)
        XCTAssertEqual(fallbackGym, date(year: 2026, month: 9, day: 11, hour: 6, minute: 0))
    }

    // MARK: - Follow-up (PLAN-012)

    private func blockPlan(
        _ block: TimelineBlockReminder, at: Date? = nil, answered: Set<String> = [],
        preferences: NotificationPreferenceSnapshot? = nil, mode: AppMode = .normal
    ) -> [PlannedNotification] {
        planner.plan(
            now: at ?? now, mode: mode, lateNight: false, preferences: preferences ?? only(\.bedtimeEnabled),
            gymDays: [], tasks: [], blocks: [block], answeredIdentifiers: answered
        ).filter { $0.kind == .timeBlock }
    }

    func testABlockReminderHasOneFollowUpTwentyMinutesLater() throws {
        let block = timelineBlock("Deep work", day: 10, hour: 13, role: .busy)
        let planned = blockPlan(block)
        let original = try XCTUnwrap(planned.first { $0.kind == .timeBlock && !$0.identifier.hasSuffix(".again") })
        let again = try XCTUnwrap(planned.first { $0.identifier == original.identifier + ".again" })
        XCTAssertEqual(again.fireAt, date(year: 2026, month: 9, day: 10, hour: 13, minute: 10))
        XCTAssertEqual(again.title, "Still on for Deep work?")
        XCTAssertEqual(again.body, original.body)
        XCTAssertEqual(again.reason, "You didn't respond to the first reminder.")
        XCTAssertEqual(again.categoryID, original.categoryID)
        XCTAssertEqual(again.actions, original.actions)
        XCTAssertEqual(again.relatedRecordIDs, [block.id])
        XCTAssertFalse(planned.contains { $0.identifier.hasSuffix(".again.again") })
    }

    func testAFollowUpStaysPlannedFor20MinutesAfterItsReminderFired() {
        let block = timelineBlock("Deep work", day: 10, hour: 13, role: .busy)
        let fiveAfter = date(year: 2026, month: 9, day: 10, hour: 12, minute: 55)
        let twentyFiveAfter = date(year: 2026, month: 9, day: 10, hour: 13, minute: 15)
        XCTAssertEqual(blockPlan(block, at: fiveAfter).map(\.identifier).filter { $0.hasSuffix(".again") }.count, 1)
        XCTAssertTrue(blockPlan(block, at: twentyFiveAfter).isEmpty)
    }

    func testAnAnsweredReminderOrFollowUpIsNotFollowedUp() {
        let block = timelineBlock("Deep work", day: 10, hour: 13, role: .busy)
        let id = "anchor.block.\(block.id.uuidString).20260910"
        let early = date(year: 2026, month: 9, day: 10, hour: 12, minute: 55)
        XCTAssertTrue(blockPlan(block, at: early, answered: [id]).isEmpty)
        let plannedAfterFollowUp = blockPlan(block, at: early, answered: [id + ".again"])
        XCTAssertTrue(plannedAfterFollowUp.isEmpty)
        XCTAssertEqual(blockPlan(block).map(\.identifier), [id, id + ".again"])
        XCTAssertEqual(blockPlan(block, answered: [id + ".again"]).map(\.identifier), [id])
    }

    func testNoFollowUpForAShortBlockALaterDayOrWhenSwitchedOff() {
        var short = timelineBlock("Quick", day: 10, hour: 13, role: .busy)
        short.endAt = short.startAt.addingTimeInterval(5 * 60)
        XCTAssertEqual(blockPlan(short).map(\.identifier).filter { $0.hasSuffix(".again") }, [])
        let tomorrow = timelineBlock("Later", day: 12, hour: 13, role: .busy)
        XCTAssertEqual(blockPlan(tomorrow).map(\.identifier).filter { $0.hasSuffix(".again") }, [])
        var off = only(\.bedtimeEnabled)
        off.followUpEnabled = false
        XCTAssertEqual(blockPlan(timelineBlock("Deep work", day: 10, hour: 13, role: .busy), preferences: off).count, 1)
    }

    func testGymFollowsUpButAwayModeGymDoesNot() {
        let gymDay = GymReminderDay(weekday: 5, title: "Upper A", isRest: false)
        func plan(_ mode: AppMode) -> [PlannedNotification] {
            planner.plan(
                now: date(year: 2026, month: 9, day: 10, hour: 6, minute: 30), mode: mode, lateNight: false,
                preferences: only(\.gymEnabled), gymDays: [gymDay], tasks: []
            ).filter { $0.kind == .gym }
        }
        XCTAssertEqual(plan(.normal).map(\.identifier), ["anchor.gym.day.20260910", "anchor.gym.day.20260910.again"])
        XCTAssertTrue(plan(.away).isEmpty)
    }

    func testFollowUpsArePlannerOwned() {
        XCTAssertTrue(planner.isPlannerOwned("anchor.block.X.20260910.again"))
    }

    func testBusyBlocksGetAStartReminderAndOthersDoNot() {
        let busy = timelineBlock("Deep work", day: 10, hour: 13, role: .busy)
        var done = timelineBlock("Call", day: 10, hour: 15, role: .busy)
        done.isDone = true
        let blocks = [
            busy,
            done,
            timelineBlock("Buffer", day: 10, hour: 16, role: .buffer),
            timelineBlock("Sleep", day: 10, hour: 23, role: .sleep),
            timelineBlock("Gym", day: 10, hour: 18, role: .exercise),
            timelineBlock("Started", day: 10, hour: 9, role: .busy)
        ]
        // Away mode still reminds planned blocks; bedtime stays on so the plan isn't empty.
        let planned = planner.plan(
            now: now, mode: .away, lateNight: false, preferences: only(\.bedtimeEnabled),
            gymDays: [], tasks: [], blocks: blocks
        )
        let reminders = planned.filter { $0.kind == .timeBlock && !$0.identifier.hasSuffix(".again") }
        XCTAssertEqual(reminders.map(\.title), ["Deep work"])
        XCTAssertEqual(reminders.first?.fireAt, date(year: 2026, month: 9, day: 10, hour: 12, minute: 50))
        XCTAssertEqual(reminders.first?.identifier, "anchor.block.\(busy.id.uuidString).20260910")
    }

    func testMovementIsSuppressedInsideOccupiedBlocks() {
        let planned = planner.plan(
            now: now, mode: .normal, lateNight: false, preferences: only(\.movementEnabled),
            gymDays: [], tasks: [],
            blocks: [
                timelineBlock("Meeting", day: 10, hour: 10, role: .busy),
                timelineBlock("Buffer", day: 10, hour: 14, role: .buffer)
            ]
        )
        let today = planned.filter { calendar.isDate($0.fireAt, inSameDayAs: now) }.map(\.identifier)
        XCTAssertFalse(today.contains("anchor.movement.1030.20260910"))
        XCTAssertTrue(today.contains("anchor.movement.1430.20260910"))
    }

    /// PLAN-019 P19-A: in bed after a night up, block and movement reminders before the sleep's
    /// end wait; the bedtime cue and later reminders stay, and ending the sleep brings them back.
    func testRemindersWaitWhileInBedAfterANightUp() {
        let until = date(year: 2026, month: 9, day: 10, hour: 17, minute: 30)
        func plan(asleepUntil: Date?) -> [PlannedNotification] {
            var preferences = only(\.movementEnabled)
            preferences.bedtimeEnabled = true
            return planner.plan(
                now: now, mode: .normal, lateNight: false, preferences: preferences, gymDays: [], tasks: [],
                blocks: [timelineBlock("Deep work", day: 10, hour: 13, role: .busy),
                         timelineBlock("Call", day: 10, hour: 19, role: .busy)],
                asleepUntil: asleepUntil
            )
        }
        let waits: Set<NotificationKind> = [.timeBlock, .movement, .walk, .gym, .periodicTask, .periodicTaskBatch]
        let asleep = plan(asleepUntil: until)
        XCTAssertFalse(asleep.contains { waits.contains($0.kind) && $0.fireAt < until })
        XCTAssertTrue(asleep.contains { $0.title == "Call" })
        XCTAssertTrue(asleep.contains { $0.kind == .bedtime })
        XCTAssertTrue(asleep.contains { $0.kind == .movement }, "Later days' breaks stay")

        let up = plan(asleepUntil: nil)
        XCTAssertTrue(up.contains { $0.title == "Deep work" })
        XCTAssertTrue(up.contains { $0.kind == .movement && $0.fireAt < until })
    }

    // MARK: - Reconciliation

    func testReconcileLeavesUnchangedRequestsAlone() {
        let planned = planner.plan(now: now, mode: .normal, lateNight: false, preferences: .default, gymDays: [], tasks: [])
        let changes = planner.reconcile(pending: planned.map(\.scheduled), planned: planned)
        XCTAssertEqual(changes, NotificationReconciliation(remove: [], add: []))
    }

    func testReconcileRemovesLegacyWeeklyIdentifiersButKeepsSnoozesAndOtherApps() {
        let planned = planner.plan(now: now, mode: .normal, lateNight: false, preferences: only(\.bedtimeEnabled), gymDays: [], tasks: [])
        let legacy = ["anchor.gym.5", "anchor.bedtime", "anchor.movement.5.1030", "anchor.task.key", "anchor.task.batch"]
        let pending = (legacy + ["anchor.snooze.anchor.gym.5", "other.app.1"]).map { pendingRequest($0) }
        let changes = planner.reconcile(pending: pending, planned: planned)
        XCTAssertEqual(Set(changes.remove), Set(legacy))
        XCTAssertEqual(changes.add.count, planned.count)
    }

    func testReconcileReplacesChangedRequests() {
        let planned = planner.plan(now: now, mode: .normal, lateNight: false, preferences: only(\.bedtimeEnabled), gymDays: [], tasks: [])
        var pending = planned.map(\.scheduled)
        pending[0].fireAt = pending[0].fireAt?.addingTimeInterval(15 * 60)
        pending[1].body = "Old copy"
        let changes = planner.reconcile(pending: pending, planned: planned)
        XCTAssertEqual(changes.remove, [])
        XCTAssertEqual(changes.add.map(\.identifier), [planned[0].identifier, planned[1].identifier])
    }

    func testSnoozeSkipsQuietHours() {
        let fire = planner.snoozeFireDate(
            from: date(year: 2026, month: 9, day: 10, hour: 21, minute: 50),
            preferences: .default
        )
        XCTAssertEqual(calendar.component(.hour, from: fire), 6)
        XCTAssertEqual(calendar.component(.day, from: fire), 11)
    }

    private func only(_ keyPath: WritableKeyPath<NotificationPreferenceSnapshot, Bool>) -> NotificationPreferenceSnapshot {
        var preferences = NotificationPreferenceSnapshot.default
        preferences.gymEnabled = false
        preferences.movementEnabled = false
        preferences.bedtimeEnabled = false
        preferences.periodicTasksEnabled = false
        preferences.walkEnabled = false
        preferences[keyPath: keyPath] = true
        return preferences
    }

    private func timelineBlock(_ title: String, day: Int, hour: Int, role: TimelineBlockReminder.Role) -> TimelineBlockReminder {
        let start = date(year: 2026, month: 9, day: day, hour: hour, minute: 0)
        return TimelineBlockReminder(
            id: UUID(), title: title, startAt: start, endAt: start.addingTimeInterval(3600), role: role, isDone: false
        )
    }

    private func pendingRequest(_ identifier: String) -> ScheduledNotification {
        ScheduledNotification(
            identifier: identifier,
            title: "",
            body: "",
            threadIdentifier: "",
            payload: NotificationPayload(kind: .gym, reason: "", relatedIDs: [], plannedAt: nil, categoryID: ""),
            fireAt: now
        )
    }

    private func dueTask(title: String, overdue: Bool = false) -> TaskReminder {
        TaskReminder(
            id: UUID(),
            reminderKey: UUID().uuidString,
            title: title,
            isDueTodayOrOverdue: true,
            isOverdue: overdue,
            pausesDuringAway: true,
            activeInModes: [.livingAlone, .normal],
            nextDueDate: now
        )
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        value.locale = Locale(identifier: "en_US")
        return value
    }
}

private func date(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar.date(from: DateComponents(
        calendar: calendar,
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute
    ))!
}

// MARK: - Wake check and sleep question (PLAN-012)

extension NotificationPlannerTests {
    private func morning(moreTimes: Int = 0, answeredAt: Date? = nil, bedLogged: Bool = false, day: Int = 11) -> MorningFollowUp {
        MorningFollowUp(
            day: date(year: 2026, month: 9, day: day, hour: 0, minute: 0),
            alarmAt: date(year: 2026, month: 9, day: day, hour: 7, minute: 0),
            moreTimes: moreTimes, wakeAnsweredAt: answeredAt, bedLogged: bedLogged
        )
    }

    private func followUps(
        _ mornings: [MorningFollowUp],
        mode: AppMode = .normal,
        preferences: NotificationPreferenceSnapshot = .default,
        authorized: Bool = false,
        now: Date? = nil
    ) -> [PlannedNotification] {
        planner.plan(
            now: now ?? self.nowForFollowUps, mode: mode, lateNight: false, preferences: preferences, gymDays: [], tasks: [],
            mornings: mornings, backupAlarmsAuthorized: authorized
        ).filter { $0.kind == .wakeCheck || $0.kind == .sleepCheck }
    }

    private var nowForFollowUps: Date { date(year: 2026, month: 9, day: 10, hour: 9, minute: 0) }

    private func at(_ hour: Int, _ minute: Int, day: Int = 11) -> Date {
        date(year: 2026, month: 9, day: day, hour: hour, minute: minute)
    }

    func testWakeCheckComesAtTheAlarmPlusTheDelayAndEachMoreTime() {
        func wake(_ m: MorningFollowUp, _ prefs: NotificationPreferenceSnapshot = .default) -> PlannedNotification? {
            followUps([m], preferences: prefs).first { $0.kind == .wakeCheck }
        }
        let item = wake(morning())
        XCTAssertEqual(item?.fireAt, at(7, 10))
        XCTAssertEqual(item?.identifier, "anchor.wake.check.20260911")
        XCTAssertEqual(item?.title, "Are you up?")
        XCTAssertEqual(item?.body, "Tap I'm up when you're out of bed.")
        XCTAssertEqual(item?.actions, [.imUp, .moreTime])
        XCTAssertEqual(item?.categoryID, .wakeCheck)
        XCTAssertEqual(item?.threadIdentifier, "briefing")
        XCTAssertEqual(wake(morning(moreTimes: 1))?.fireAt, at(7, 20))
        XCTAssertEqual(wake(morning(moreTimes: 2))?.fireAt, at(7, 30))

        var prefs = NotificationPreferenceSnapshot.default
        prefs.wakeCheckDelayMinutes = 2
        XCTAssertEqual(wake(morning(), prefs)?.fireAt, at(7, 5))
        prefs.wakeCheckDelayMinutes = 90
        XCTAssertEqual(wake(morning(), prefs)?.fireAt, at(7, 30))
        prefs.wakeCheckDelayMinutes = 20
        XCTAssertEqual(wake(morning(moreTimes: 2), prefs)?.fireAt, at(7, 40))
    }

    func testWakeCheckNamesTheBackupAlarmWhenOneWillExist() {
        let item = followUps([morning()], authorized: true).first { $0.kind == .wakeCheck }
        XCTAssertEqual(item?.body, "Tap I'm up, or the backup alarm rings at 7:15\u{202F}AM.")
        // Only the first two mornings get a backup alarm.
        let three = followUps([morning(day: 11), morning(day: 12), morning(day: 13)], authorized: true).filter { $0.kind == .wakeCheck }
        XCTAssertEqual(three.map(\.body.isEmpty), [false, false, false])
        XCTAssertTrue(three[1].body.contains("backup alarm"))
        XCTAssertFalse(three[2].body.contains("backup alarm"))
    }

    func testNoWakeCheckWhenAwayAlarmOffBriefingOffSettingOffOrAnswered() {
        func wakeChecks(_ mode: AppMode = .normal, _ edit: (inout NotificationPreferenceSnapshot) -> Void = { _ in }, _ m: MorningFollowUp? = nil) -> [PlannedNotification] {
            var prefs = NotificationPreferenceSnapshot.default
            edit(&prefs)
            return followUps([m ?? morning()], mode: mode, preferences: prefs).filter { $0.kind == .wakeCheck }
        }
        XCTAssertEqual(wakeChecks().count, 1)
        XCTAssertTrue(wakeChecks(.away).isEmpty)
        XCTAssertTrue(wakeChecks(.normal, { $0.briefingAlarmEnabled = false }).isEmpty)
        XCTAssertTrue(wakeChecks(.normal, { $0.briefingEnabled = false }).isEmpty)
        XCTAssertTrue(wakeChecks(.normal, { $0.wakeCheckEnabled = false }).isEmpty)
        XCTAssertTrue(wakeChecks(.normal, { _ in }, morning(answeredAt: at(7, 3))).isEmpty)
    }

    func testSleepQuestionTimeFollowsTheWakeCheck() {
        func sleep(_ m: MorningFollowUp, _ mode: AppMode = .normal, _ edit: (inout NotificationPreferenceSnapshot) -> Void = { _ in }) -> PlannedNotification? {
            var prefs = NotificationPreferenceSnapshot.default
            edit(&prefs)
            return followUps([m], mode: mode, preferences: prefs).first { $0.kind == .sleepCheck }
        }
        let planned = sleep(morning())
        XCTAssertEqual(planned?.fireAt, at(7, 20), "Wake check at 7:10 plus 10")
        XCTAssertEqual(planned?.identifier, "anchor.sleep.question.20260911")
        XCTAssertEqual(planned?.title, "When did you get to sleep?")
        XCTAssertEqual(planned?.body, "I'll fix last night's log.")
        XCTAssertEqual(planned?.actions, [.sleptOnTime, .sleptLate, .sleptAt])
        XCTAssertEqual(planned?.categoryID, .sleepCheck)
        XCTAssertEqual(sleep(morning(moreTimes: 1))?.fireAt, at(7, 30))
        XCTAssertEqual(sleep(morning(answeredAt: at(7, 4)))?.fireAt, at(7, 5), "A minute after I'm up")
        XCTAssertEqual(sleep(morning(), .away)?.fireAt, at(7, 10), "Away: no wake check, so the alarm plus 10")
        XCTAssertEqual(sleep(morning()) { $0.wakeCheckEnabled = false }?.fireAt, at(7, 10))
        XCTAssertNil(sleep(morning(bedLogged: true)))
        XCTAssertNil(sleep(morning()) { $0.sleepQuestionEnabled = false })
        XCTAssertNil(sleep(morning()) { $0.briefingEnabled = false })
    }

    func testFollowUpsOnlyPlanFutureTimesInsideTheHorizon() {
        let m = morning()
        let late = followUps([m], now: at(7, 12))
        XCTAssertEqual(late.map(\.kind), [.sleepCheck], "The wake check at 7:10 has passed, the question at 7:20 hasn't")
        XCTAssertTrue(followUps([m], now: at(7, 21)).isEmpty)
        XCTAssertTrue(followUps([morning(day: 20)]).isEmpty, "Beyond the 7-day horizon")
        // Quiet hours (22:00 to 06:00) don't move an early morning.
        let early = MorningFollowUp(day: at(0, 0), alarmAt: at(5, 0), moreTimes: 0, wakeAnsweredAt: nil, bedLogged: false)
        XCTAssertEqual(followUps([early]).first { $0.kind == .wakeCheck }?.fireAt, at(5, 10))
    }
}

// MARK: - Walk nudges (PLAN-016)

extension NotificationPlannerTests {
    private var walkPrefs: NotificationPreferenceSnapshot { only(\.walkEnabled) }
    private var walkFirst: String { "anchor.walk.first.20260910" }
    private var walkSecond: String { "anchor.walk.second.20260910" }

    private func walks(
        preferences: NotificationPreferenceSnapshot? = nil,
        blocks: [TimelineBlockReminder] = [],
        answered: Set<Date> = [],
        laters: [String: Date] = [:],
        fired: Set<String> = [],
        mode: AppMode = .normal,
        now: Date? = nil,
        steps: Int? = nil
    ) -> [PlannedNotification] {
        planner.plan(
            now: now ?? self.now, mode: mode, lateNight: false, preferences: preferences ?? walkPrefs,
            gymDays: [], tasks: [], blocks: blocks, walkAnsweredDays: answered, walkLaters: laters, walkFired: fired,
            stepsToday: steps
        ).filter { $0.kind == .walk }
    }

    /// Today's walk nudges, by identifier.
    private func todaysWalks(_ planned: [PlannedNotification]) -> [String: Date] {
        Dictionary(uniqueKeysWithValues: planned.filter { $0.identifier.contains(".20260910") }.map { ($0.identifier, $0.fireAt) })
    }

    private func busy(_ startHour: Int, _ startMinute: Int, _ endHour: Int, _ endMinute: Int) -> TimelineBlockReminder {
        TimelineBlockReminder(
            id: UUID(), title: "Busy",
            startAt: today(startHour, startMinute), endAt: today(endHour, endMinute),
            role: .busy, isDone: false
        )
    }

    private func today(_ hour: Int, _ minute: Int) -> Date {
        date(year: 2026, month: 9, day: 10, hour: hour, minute: minute)
    }

    func testAFreeDayGetsTwoWalkNudgesWithTheirCopyAndActions() throws {
        let planned = walks()
        XCTAssertEqual(todaysWalks(planned), [walkFirst: today(13, 30), walkSecond: today(18, 30)])
        XCTAssertEqual(planned.count, 2 * NotificationPlanner.horizonDays)
        let first = try XCTUnwrap(planned.first { $0.identifier == walkFirst })
        XCTAssertEqual(first.title, "Time for a walk")
        XCTAssertEqual(first.body, "A 20-minute walk now covers a good part of today's 8,000 steps.")
        XCTAssertEqual(first.actions, [.done, .later, .skipToday])
        XCTAssertEqual(first.categoryID, .walk)
        XCTAssertEqual(first.threadIdentifier, "walk")
        let second = try XCTUnwrap(planned.first { $0.identifier == walkSecond })
        XCTAssertEqual(second.title, "Evening walk")
        XCTAssertEqual(second.body, "A 30-minute walk before wind-down gets you most of the way to 8,000 steps.")
    }

    func testAWalkNudgeInsideABusyBlockMovesToItsEnd() {
        XCTAssertEqual(todaysWalks(walks(blocks: [busy(13, 0, 14, 0)]))[walkFirst], today(14, 0))
        // Back-to-back blocks: it moves past both, and exactly 90 minutes late is still allowed.
        XCTAssertEqual(todaysWalks(walks(blocks: [busy(13, 0, 14, 0), busy(14, 0, 15, 0)]))[walkFirst], today(15, 0))
        // Buffers aren't busy.
        var buffer = busy(13, 0, 14, 0)
        buffer.role = .buffer
        XCTAssertEqual(todaysWalks(walks(blocks: [buffer]))[walkFirst], today(13, 30))
    }

    func testAWalkNudgeMovedMoreThan90MinutesIsDropped() {
        let planned = todaysWalks(walks(blocks: [busy(13, 0, 15, 1)]))
        XCTAssertNil(planned[walkFirst])
        XCTAssertEqual(planned[walkSecond], today(18, 30))
    }

    func testAWalkNudgeNeverLandsInQuietHours() {
        var prefs = walkPrefs
        prefs.quietHoursStartHour = 18
        XCTAssertNil(todaysWalks(walks(preferences: prefs))[walkSecond])
        prefs.quietHoursStartHour = 19
        XCTAssertEqual(todaysWalks(walks(preferences: prefs))[walkSecond], today(18, 30))
        XCTAssertNil(todaysWalks(walks(preferences: prefs, blocks: [busy(18, 0, 19, 0)]))[walkSecond])
    }

    func testAWalkNudgeAtOrAfterWindDownIsDropped() {
        var prefs = walkPrefs
        prefs.bedtimeHour = 19
        prefs.bedtimeMinute = 0
        XCTAssertEqual(todaysWalks(walks(preferences: prefs))[walkSecond], today(18, 30))
        XCTAssertNil(todaysWalks(walks(preferences: prefs, blocks: [busy(18, 0, 19, 0)]))[walkSecond])
        prefs.bedtimeHour = 18
        XCTAssertNil(todaysWalks(walks(preferences: prefs))[walkSecond])
        // A wind-down after midnight leaves the evening alone.
        prefs.bedtimeHour = 0
        prefs.bedtimeMinute = 30
        prefs.quietHoursEnabled = false
        XCTAssertEqual(todaysWalks(walks(preferences: prefs))[walkSecond], today(18, 30))
    }

    func testADoneOrSkippedDayGetsNoMoreWalkNudges() {
        let planned = walks(answered: [today(15, 0)])
        XCTAssertTrue(todaysWalks(planned).isEmpty)
        XCTAssertTrue(planned.contains { $0.identifier == "anchor.walk.first.20260911" })
    }

    func testLaterBringsTheNudgeBackOnceIn30MinutesOfFreeTime() throws {
        let tapped = today(13, 35)
        let planned = walks(laters: [walkFirst: tapped], now: today(13, 36))
        let again = try XCTUnwrap(planned.first { $0.identifier == walkFirst + ".later" })
        XCTAssertEqual(again.fireAt, today(14, 5))
        XCTAssertEqual(again.actions, [.done, .skipToday])
        XCTAssertEqual(again.categoryID, .walkAgain)
        XCTAssertEqual(again.title, "Time for a walk")
        XCTAssertFalse(planned.contains { $0.identifier == walkFirst })
        // The same free-time rule applies, and an answered day gets nothing.
        let moved = walks(blocks: [busy(14, 0, 14, 30)], laters: [walkFirst: tapped], now: today(13, 36))
        XCTAssertEqual(moved.first { $0.identifier == walkFirst + ".later" }?.fireAt, today(14, 30))
        XCTAssertTrue(todaysWalks(walks(answered: [tapped], laters: [walkFirst: tapped], now: today(13, 36))).isEmpty)
        XCTAssertTrue(planner.isPlannerOwned(walkFirst + ".later"))
    }

    /// Fix 1: wind-down is the nudge's own night, so a Later after midnight can't slip past it.
    func testALaterPastMidnightIsPastThatNightsWindDown() {
        let night = date(year: 2026, month: 9, day: 11, hour: 0, minute: 0)
        var prefs = walkPrefs
        prefs.quietHoursEnabled = false
        let late = walks(preferences: prefs, laters: [walkSecond: today(23, 50)], now: today(23, 51))
        XCTAssertFalse(late.contains { $0.identifier == walkSecond + ".later" })
        prefs.bedtimeHour = 0
        prefs.bedtimeMinute = 30
        let tapped = night.addingTimeInterval(15 * 60)
        let afterWindDown = walks(preferences: prefs, laters: [walkSecond: tapped], now: tapped.addingTimeInterval(60))
        XCTAssertFalse(afterWindDown.contains { $0.identifier == walkSecond + ".later" }, "00:45 is past the 00:30 wind-down")
        // With no sleep plan the bedtime fields are bedtime: the nudge stops the lead time before it.
        var bedtime = walkPrefs
        bedtime.bedtimeHour = 19
        bedtime.bedtimeMinute = 0
        bedtime.walkWindDownLeadMinutes = 45
        XCTAssertNil(todaysWalks(walks(preferences: bedtime))[walkSecond])
    }

    /// Fix 2: a nudge that already fired, or got a Later, isn't posted again.
    func testANudgeThatFiredOrGotALaterIsNotPostedAgain() {
        let block = busy(13, 0, 14, 0)
        let at1340 = today(13, 40)
        // Moved past a block and still waiting: stays planned.
        XCTAssertEqual(todaysWalks(walks(blocks: [block], now: at1340))[walkFirst], today(14, 0))
        // Fired at 13:30, then a block was added over it: not again.
        XCTAssertNil(todaysWalks(walks(blocks: [block], fired: [walkFirst], now: at1340))[walkFirst])
        // Later tapped: only the re-post.
        let planned = todaysWalks(walks(blocks: [block], laters: [walkFirst: today(13, 35)], now: at1340))
        XCTAssertNil(planned[walkFirst])
        XCTAssertEqual(planned[walkFirst + ".later"], today(14, 5))
    }

    func testNoWalkNudgesWhenSwitchedOffOrAway() {
        XCTAssertTrue(walks(preferences: only(\.bedtimeEnabled)).isEmpty)
        XCTAssertTrue(walks(mode: .away).isEmpty)
    }

    // MARK: Steps (PLAN-016 task 5)

    func testAtOrOverTheStepTargetTodayGetsNoWalkNudges() {
        XCTAssertTrue(todaysWalks(walks(steps: 8000)).isEmpty)
        XCTAssertTrue(todaysWalks(walks(steps: 9400)).isEmpty)
        // Tomorrow's steps aren't known yet: its nudges stay.
        XCTAssertTrue(walks(steps: 8000).contains { $0.identifier == "anchor.walk.first.20260911" })
    }

    func testUnderTheTargetTheEveningNudgeSaysWhatsLeft() throws {
        let planned = walks(steps: 5200)
        let evening = try XCTUnwrap(planned.first { $0.identifier == walkSecond })
        XCTAssertEqual(evening.title, "About 2,800 steps to go")
        XCTAssertEqual(evening.body, "A 30-minute walk does it.")
        // The after-lunch nudge and tomorrow's evening one keep their copy.
        XCTAssertEqual(planned.first { $0.identifier == walkFirst }?.title, "Time for a walk")
        XCTAssertEqual(planned.first { $0.identifier == "anchor.walk.second.20260911" }?.title, "Evening walk")
    }

    func testStepsLeftRoundUpAndTheWalkIsAtLeastTenMinutes() {
        XCTAssertTrue(NotificationPlanner.walkStepsLeft(steps: 5200, target: 8000) == (2800, 30))
        XCTAssertTrue(NotificationPlanner.walkStepsLeft(steps: 5201, target: 8000) == (2800, 30))
        XCTAssertTrue(NotificationPlanner.walkStepsLeft(steps: 5150, target: 8000) == (2900, 30))
        XCTAssertTrue(NotificationPlanner.walkStepsLeft(steps: 4900, target: 8000) == (3100, 35))
        XCTAssertTrue(NotificationPlanner.walkStepsLeft(steps: 7950, target: 8000) == (100, 10))
        XCTAssertTrue(NotificationPlanner.walkStepsLeft(steps: 0, target: 10000) == (10000, 100))
    }

    func testWithoutStepsTheNudgesAreUnchanged() {
        XCTAssertEqual(walks(steps: nil).map(\.title), walks().map(\.title))
        XCTAssertEqual(walks(steps: nil).map(\.body), walks().map(\.body))
    }

    func testNoMovementBreakWithinHalfAnHourOfAWalkNudge() {
        for batched in [true, false] {
            var preferences = NotificationPreferenceSnapshot.default
            preferences.batchLowPriority = batched
            let planned = planner.plan(
                now: now, mode: .normal, lateNight: false, preferences: preferences, gymDays: [], tasks: []
            )
            let walkTimes = planned.filter { $0.kind == .walk }.map(\.fireAt)
            let moves = planned.filter { $0.kind == .movement }
            XCTAssertFalse(walkTimes.isEmpty)
            XCTAssertFalse(moves.isEmpty, "Breaks away from the walks stay")
            for move in moves {
                XCTAssertFalse(walkTimes.contains { abs($0.timeIntervalSince(move.fireAt)) < 30 * 60 },
                               "\(move.identifier) collides with a walk (batched: \(batched))")
            }
        }
    }

    func testWalkIdentifiersAreKeyedBySlotNotTime() {
        var moved = walkPrefs
        moved.walkFirstHour = 15
        // The first nudge already fired today; moving its time must not bring it back.
        XCTAssertNil(todaysWalks(walks(preferences: moved, fired: [walkFirst]))[walkFirst])
        var same = walkPrefs
        same.walkSecondHour = 13
        same.walkSecondMinute = 30
        XCTAssertEqual(todaysWalks(walks(preferences: same)), [walkFirst: today(13, 30), walkSecond: today(13, 30)])
    }
}
