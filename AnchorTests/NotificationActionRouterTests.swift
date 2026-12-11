import Foundation
import SwiftData
import XCTest
@testable import Anchor

@MainActor
final class NotificationActionRouterTests: XCTestCase {
    private var container: ModelContainer!
    private var store: LocalSwiftDataStore!
    private var clock: FixedAnchorClock!

    override func setUpWithError() throws {
        clock = FixedAnchorClock(now: date(year: 2026, month: 9, day: 10, hour: 9, minute: 0), calendar: calendar)
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        store = LocalSwiftDataStore(context: container.mainContext, clock: clock)
    }

    func testDoneCompletesAPeriodicTask() throws {
        let periodic = PeriodicTask(title: "Laundry", cadenceDays: 2, activeInModes: [.livingAlone])
        container.mainContext.insert(periodic)
        try container.mainContext.save()

        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        let result = router.handle(
            NotificationActionRequest(
                actionIdentifier: NotificationActionID.done.rawValue,
                kind: .periodicTask,
                relatedIDs: [periodic.id],
                requestIdentifier: "anchor.task.\(periodic.reminderKey)",
                title: "Task due",
                body: "Laundry is due today."
            ),
            now: clock.now
        )
        XCTAssertEqual(result, .completed(title: "Task due"))
        XCTAssertEqual(store.completionDates(forTaskID: periodic.id).count, 1)
    }

    func testDuplicateDoneIsIdempotent() throws {
        let periodic = PeriodicTask(title: "Laundry", cadenceDays: 2)
        container.mainContext.insert(periodic)
        try container.mainContext.save()
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        let request = NotificationActionRequest(
            actionIdentifier: NotificationActionID.done.rawValue,
            kind: .periodicTask,
            relatedIDs: [periodic.id],
            requestIdentifier: "anchor.task.1",
            title: "Task due",
            body: "Laundry is due today."
        )
        _ = router.handle(request, now: clock.now)
        _ = router.handle(request, now: clock.now)
        XCTAssertEqual(store.completionDates(forTaskID: periodic.id).count, 1)
    }

    /// PLAN-010: "Wind down" on the bedtime cue logs going to bed.
    func testWindDownLogsGoingToBed() throws {
        clock = FixedAnchorClock(now: date(year: 2026, month: 9, day: 10, hour: 22, minute: 0), calendar: calendar)
        store = LocalSwiftDataStore(context: container.mainContext, clock: clock)
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        _ = router.handle(
            NotificationActionRequest(
                actionIdentifier: NotificationActionID.windDown.rawValue,
                kind: .bedtime,
                relatedIDs: [],
                requestIdentifier: "anchor.bedtime.night.20260910",
                title: "Wind down",
                body: ""
            ),
            now: clock.now
        )
        XCTAssertEqual(store.currentStatus()?.kind, .asleep)
        XCTAssertEqual(store.inBedSince(now: clock.now), clock.now)
    }

    func testWindDownTappedNextMorningOnlyAcknowledges() throws {
        // The fixed clock is 09:00: long after last night's wake, long before tonight's wind-down,
        // and last night already has a bedtime (P19-A would otherwise log it as last night's).
        store.logBedtime(at: date(year: 2026, month: 9, day: 10, hour: 1, minute: 0))
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        _ = router.handle(
            NotificationActionRequest(
                actionIdentifier: NotificationActionID.windDown.rawValue,
                kind: .bedtime, relatedIDs: [], requestIdentifier: "anchor.bedtime.night.20260909",
                title: "Wind down", body: ""
            ),
            now: clock.now
        )
        XCTAssertNil(store.currentStatus())
    }

    /// PLAN-019 P19-A: after a night up, before noon, with last night not logged.
    func testWindDownAfterANightUpLogsLastNightsBedtime() throws {
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        _ = router.handle(
            NotificationActionRequest(
                actionIdentifier: NotificationActionID.windDown.rawValue,
                kind: .bedtime, relatedIDs: [], requestIdentifier: "anchor.bedtime.night.20260909",
                title: "Wind down", body: ""
            ),
            now: clock.now
        )
        XCTAssertEqual(store.currentStatus()?.kind, .asleep)
        XCTAssertEqual(store.inBedSince(now: clock.now), clock.now)
    }

    func testSnoozeReturnsALaterFireDate() throws {
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        let result = router.handle(
            NotificationActionRequest(
                actionIdentifier: NotificationActionID.snooze.rawValue,
                kind: .movement,
                relatedIDs: [],
                requestIdentifier: "anchor.movement.5.1030",
                title: "Movement break",
                body: "Stand up and move for a minute."
            ),
            now: clock.now
        )
        guard case .snoozed(let snooze) = result else {
            return XCTFail("Expected snooze")
        }
        XCTAssertEqual(snooze.fireAt, date(year: 2026, month: 9, day: 10, hour: 9, minute: 30))
    }

    // MARK: - Wake check and sleep question (PLAN-012)

    private func wakeRequest(
        _ action: NotificationActionID,
        kind: NotificationKind = .wakeCheck,
        identifier: String = "anchor.wake.check.20260910",
        morning: Int = 10,
        text: String? = nil
    ) -> NotificationActionRequest {
        NotificationActionRequest(
            actionIdentifier: action.rawValue, kind: kind, relatedIDs: [], requestIdentifier: identifier,
            title: "Are you up?", body: "", plannedAt: date(year: 2026, month: 9, day: morning, hour: 7, minute: 10), userText: text
        )
    }

    private func setNow(_ now: Date) {
        clock = FixedAnchorClock(now: now, calendar: calendar)
        store = LocalSwiftDataStore(context: container.mainContext, clock: clock)
    }

    private func outcomes(_ kind: NotificationKind) throws -> [NotificationOutcome] {
        try container.mainContext.fetch(FetchDescriptor<NotificationEvent>()).filter { $0.kind == kind }.map(\.outcome)
    }

    private func bedtimes() -> [Date] {
        store.bedtimes(since: date(year: 2026, month: 9, day: 1, hour: 0, minute: 0)).map(\.startedAt)
    }

    func testImUpRecordsACompletedWakeCheck() throws {
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        XCTAssertEqual(router.handle(wakeRequest(.imUp), now: clock.now), .completed(title: "Are you up?"))
        XCTAssertEqual(try outcomes(.wakeCheck), [.completed])
    }

    func testMoreTimeCountsTwiceThenIsIgnoredWithoutARecord() throws {
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        XCTAssertEqual(router.handle(wakeRequest(.moreTime), now: clock.now), .completed(title: "Are you up?"))
        XCTAssertEqual(router.handle(wakeRequest(.moreTime), now: clock.now), .completed(title: "Are you up?"))
        XCTAssertEqual(router.handle(wakeRequest(.moreTime), now: clock.now), .ignored)
        XCTAssertEqual(try outcomes(.wakeCheck), [.snoozed, .snoozed])
    }

    func testSleptOnTimeAndLateLogTheUsualBedtimeOfThatNight() throws {
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        let onTime = wakeRequest(.sleptOnTime, kind: .sleepCheck, identifier: "anchor.sleep.question.20260910")
        XCTAssertEqual(router.handle(onTime, now: clock.now), .completed(title: "Are you up?"))
        XCTAssertEqual(bedtimes(), [date(year: 2026, month: 9, day: 9, hour: 22, minute: 30)])

        let late = wakeRequest(.sleptLate, kind: .sleepCheck, identifier: "anchor.sleep.question.20260909", morning: 9)
        _ = router.handle(late, now: clock.now)
        XCTAssertEqual(bedtimes().first, date(year: 2026, month: 9, day: 8, hour: 23, minute: 30))
        XCTAssertEqual(try outcomes(.sleepCheck), [.completed, .completed])
    }

    func testAnAnswerADayLateStillLogsTheMorningItWasAbout() throws {
        setNow(date(year: 2026, month: 9, day: 11, hour: 9, minute: 0))
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        _ = router.handle(wakeRequest(.sleptOnTime, kind: .sleepCheck), now: clock.now)
        XCTAssertEqual(bedtimes(), [date(year: 2026, month: 9, day: 9, hour: 22, minute: 30)])
    }

    func testSleptAtReadsTypedTimes() throws {
        // Answered on the morning itself: after midnight is that day, evening is the day before.
        let cases: [(text: String, morning: Int, expected: Date)] = [
            ("1:30", 10, date(year: 2026, month: 9, day: 10, hour: 1, minute: 30)),
            ("11pm", 11, date(year: 2026, month: 9, day: 10, hour: 23, minute: 0)),
            ("0130", 12, date(year: 2026, month: 9, day: 12, hour: 1, minute: 30)),
        ]
        for item in cases {
            setNow(date(year: 2026, month: 9, day: item.morning, hour: 9, minute: 0))
            let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
            let request = wakeRequest(.sleptAt, kind: .sleepCheck, identifier: "anchor.sleep.question.\(item.morning)", morning: item.morning, text: item.text)
            XCTAssertEqual(router.handle(request, now: clock.now), .completed(title: "Are you up?"), item.text)
            XCTAssertTrue(bedtimes().contains(item.expected), item.text)
        }
    }

    /// A typed time without am/pm that isn't a plausible morning time means the evening before.
    func testSleptAtReadsTwelveHourTimesAsTheEveningBefore() throws {
        let cases: [(text: String, now: Date, expected: Date)] = [
            ("10:30", date(year: 2026, month: 9, day: 10, hour: 11, minute: 0), date(year: 2026, month: 9, day: 9, hour: 22, minute: 30)),
            ("11:30", date(year: 2026, month: 9, day: 10, hour: 7, minute: 20), date(year: 2026, month: 9, day: 9, hour: 23, minute: 30)),
            ("11", date(year: 2026, month: 9, day: 10, hour: 9, minute: 0), date(year: 2026, month: 9, day: 9, hour: 23, minute: 0)),
            ("1", date(year: 2026, month: 9, day: 10, hour: 9, minute: 0), date(year: 2026, month: 9, day: 10, hour: 1, minute: 0)),
            ("12:30", date(year: 2026, month: 9, day: 10, hour: 8, minute: 0), date(year: 2026, month: 9, day: 10, hour: 0, minute: 30)),
            ("12", date(year: 2026, month: 9, day: 10, hour: 8, minute: 0), date(year: 2026, month: 9, day: 10, hour: 0, minute: 0)),
            ("12:30am", date(year: 2026, month: 9, day: 10, hour: 8, minute: 0), date(year: 2026, month: 9, day: 10, hour: 0, minute: 30)),
        ]
        for item in cases {
            setNow(item.now)
            let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
            let request = wakeRequest(.sleptAt, kind: .sleepCheck, identifier: "anchor.sleep.question.20260910", text: item.text)
            XCTAssertEqual(router.handle(request, now: clock.now), .completed(title: "Are you up?"), item.text)
            XCTAssertEqual(bedtimes(), [item.expected], item.text)
            for status in try container.mainContext.fetch(FetchDescriptor<StatusEvent>()) { container.mainContext.delete(status) }
            try container.mainContext.save()
        }
    }

    func testSleptAtAsksAgainForATimeThatCantBeLastNight() throws {
        setNow(date(year: 2026, month: 9, day: 10, hour: 8, minute: 0))
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        let request = wakeRequest(.sleptAt, kind: .sleepCheck, identifier: "anchor.sleep.question.20260910", text: "14:00")
        let noon = wakeRequest(.sleptAt, kind: .sleepCheck, identifier: "anchor.sleep.question.20260910", text: "12:30pm")
        guard case .snoozed = router.handle(noon, now: clock.now) else { return XCTFail("12:30pm is noon, so a re-ask") }
        guard case .snoozed = router.handle(request, now: clock.now) else { return XCTFail("Expected a re-ask") }
        XCTAssertTrue(bedtimes().isEmpty)
        XCTAssertEqual(try outcomes(.sleepCheck), [.snoozed, .snoozed])
    }

    func testUnreadableTextIsAskedAgainOnceThenDismissed() throws {
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        let first = wakeRequest(.sleptAt, kind: .sleepCheck, identifier: "anchor.sleep.question.20260910", text: "late")
        guard case .snoozed(let again) = router.handle(first, now: clock.now) else { return XCTFail("Expected a re-ask") }
        XCTAssertEqual(again.identifier, "anchor.snooze.anchor.sleep.question.20260910")
        XCTAssertEqual(again.title, "When did you get to sleep?")
        XCTAssertEqual(again.body, "I couldn't read that. Try 1:30 or 11pm.")
        XCTAssertEqual(again.fireAt, clock.now.addingTimeInterval(60))
        XCTAssertEqual(again.payload.kind, .sleepCheck)
        XCTAssertEqual(again.payload.plannedAt, first.plannedAt)

        var second = first
        second.requestIdentifier = again.identifier
        XCTAssertEqual(router.handle(second, now: clock.now), .dismissed)
        XCTAssertEqual(try outcomes(.sleepCheck), [.snoozed, .dismissed])
        XCTAssertTrue(bedtimes().isEmpty)
    }

    func testANightAlreadyLoggedStaysUnchanged() throws {
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        _ = router.handle(wakeRequest(.sleptOnTime, kind: .sleepCheck), now: clock.now)
        let result = router.handle(wakeRequest(.sleptLate, kind: .sleepCheck), now: clock.now)
        XCTAssertEqual(result, .completed(title: "Are you up?"))
        XCTAssertEqual(bedtimes(), [date(year: 2026, month: 9, day: 9, hour: 22, minute: 30)])
    }

    // MARK: - Walks (PLAN-016)

    private func walkRequest(_ action: NotificationActionID, plannedAt: Date) -> NotificationActionRequest {
        NotificationActionRequest(
            actionIdentifier: action.rawValue, kind: .walk, relatedIDs: [],
            requestIdentifier: "anchor.walk.second.20260910", title: "Evening walk", body: "",
            categoryID: NotificationCategoryID.walk.rawValue, plannedAt: plannedAt
        )
    }

    private func walks() throws -> [WalkDay] {
        try container.mainContext.fetch(FetchDescriptor<WalkDay>(predicate: #Predicate { $0.isDeleted == false }))
    }

    func testWalkDoneAndSkipWriteTheNudgesDayAtStartOfDay() throws {
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        let evening = date(year: 2026, month: 9, day: 10, hour: 18, minute: 30)
        // Answered from Notification Center after midnight: still the nudge's day.
        let afterMidnight = date(year: 2026, month: 9, day: 11, hour: 0, minute: 20)
        XCTAssertEqual(router.handle(walkRequest(.done, plannedAt: evening), now: afterMidnight), .completed(title: "Evening walk"))
        XCTAssertEqual(try walks().map(\.date), [date(year: 2026, month: 9, day: 10, hour: 0, minute: 0)])
        XCTAssertEqual(try walks().map(\.status), [.done])

        XCTAssertEqual(router.handle(walkRequest(.skipToday, plannedAt: evening), now: evening), .skipped)
        XCTAssertEqual(try walks().map(\.status), [.skipped], "one row per day")
    }

    func testALaterRepostAnsweredAfterMidnightWritesTheOriginalDay() throws {
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        let afterMidnight = date(year: 2026, month: 9, day: 11, hour: 0, minute: 10)
        var request = walkRequest(.done, plannedAt: afterMidnight)
        request.requestIdentifier = "anchor.walk.second.20260910.later"
        _ = router.handle(request, now: afterMidnight)
        XCTAssertEqual(try walks().map(\.date), [date(year: 2026, month: 9, day: 10, hour: 0, minute: 0)])
    }

    func testWalkFiredCountsOnlyNudgesThatReachedTheirTime() {
        func row(_ outcome: NotificationOutcome, fire: (Int, Int), created: (Int, Int)) -> NotificationEvent {
            NotificationEvent(
                requestIdentifier: "anchor.walk.first.20260910", kind: .walk, title: "", body: "",
                plannedFireAt: date(year: 2026, month: 9, day: 10, hour: fire.0, minute: fire.1),
                outcome: outcome, createdAt: date(year: 2026, month: 9, day: 10, hour: created.0, minute: created.1)
            )
        }
        let since = date(year: 2026, month: 9, day: 9, hour: 0, minute: 0)
        // Scheduled for 13:30, then moved to 14:00 by a block before it fired.
        let moved = [row(.scheduled, fire: (13, 30), created: (9, 0)), row(.scheduled, fire: (14, 0), created: (13, 0))]
        XCTAssertTrue(NotificationScheduler.walkFired(moved, now: date(year: 2026, month: 9, day: 10, hour: 13, minute: 40), since: since).isEmpty)
        XCTAssertEqual(NotificationScheduler.walkFired(moved, now: date(year: 2026, month: 9, day: 10, hour: 14, minute: 1), since: since),
                       ["anchor.walk.first.20260910"])
        let delivered = [row(.delivered, fire: (13, 30), created: (13, 30))]
        XCTAssertEqual(NotificationScheduler.walkFired(delivered, now: date(year: 2026, month: 9, day: 10, hour: 13, minute: 40), since: since).count, 1)
    }

    func testWalkLaterOnlyRecordsTheAnswer() throws {
        let router = NotificationActionRouter(store: store, preferences: .default, calendar: calendar)
        let evening = date(year: 2026, month: 9, day: 10, hour: 18, minute: 30)
        XCTAssertEqual(router.handle(walkRequest(.later, plannedAt: evening), now: evening), .completed(title: "Evening walk"))
        XCTAssertTrue(try walks().isEmpty)
        let events = try container.mainContext.fetch(FetchDescriptor<NotificationEvent>())
        XCTAssertEqual(events.map(\.outcome), [.snoozed])
        XCTAssertEqual(NotificationScheduler.walkLaters(events, since: clock.now), ["anchor.walk.second.20260910": evening])
    }

    func testUndoClearsTheDaysWalk() throws {
        store.setWalk(.done, on: clock.now)
        let undo = UndoCoordinator()
        undo.register(UndoToken(message: "Marked walk done", kind: .walk(clock.now)))
        undo.undo(using: store)
        XCTAssertTrue(try walks().isEmpty)
        XCTAssertNil(store.walkDay(on: clock.now))
        store.setWalk(.skipped, on: clock.now)
        XCTAssertEqual(try walks().map(\.status), [.skipped])
    }

    func testWalksThisWeekCountDoneDaysOnly() {
        // 2026-09-10 is a Thursday: 7 to 12 September is this week whichever day the week starts on.
        for (day, status) in [(7, WalkDayStatus.done), (8, .done), (9, .skipped), (10, .done), (14, .done)] {
            store.setWalk(status, on: date(year: 2026, month: 9, day: day, hour: 12, minute: 0))
        }
        XCTAssertEqual(store.walksDone(inWeekOf: clock.now), 3)
        XCTAssertEqual(store.walkAnsweredDays(since: clock.now).count, 2)
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    private func date(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        calendar.date(from: DateComponents(
            calendar: calendar,
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        ))!
    }
}
