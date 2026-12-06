import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// PLAN-009 (TD-005 / TD-007): small date-sensitive helpers, pinned to a fixed time and a
/// non-UTC time zone so local midnight and UTC midnight differ.
@MainActor
final class DayLogicTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var calendar: Calendar!

    override func setUpWithError() throws {
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
    }

    // MARK: GymDay

    func testGymSplitFollowsTheLocalWeekday() {
        // 2026-12-07 is a Monday (weekday 2); 00:30 local is still Sunday in UTC.
        let schedule = [GymScheduleDay(weekday: 1, splitDay: .lowerB), GymScheduleDay(weekday: 2, splitDay: .upperA)]
        XCTAssertEqual(GymDay.split(for: at(7, 0, 30), schedule: schedule, calendar: calendar), .upperA)
        XCTAssertEqual(GymDay.split(for: at(6, 23, 59), schedule: schedule, calendar: calendar), .lowerB)
    }

    func testGymSplitWithNoScheduledDayIsRest() {
        XCTAssertEqual(GymDay.split(for: at(8, 9, 0), schedule: [], calendar: calendar), .rest)
    }

    // MARK: Checklist and late night

    func testChecklistDoneTodayEndsAtLocalMidnight() {
        let item = DailyChecklistItem(title: "Water", category: .nutrition, applicableModes: [.normal],
                                      lastCompletedDate: at(6, 23, 50))
        XCTAssertTrue(item.isCompletedToday(now: at(6, 23, 59), calendar: calendar))
        XCTAssertFalse(item.isCompletedToday(now: at(7, 0, 1), calendar: calendar))
        XCTAssertFalse(DailyChecklistItem(title: "Never", category: .nutrition, applicableModes: [.normal])
            .isCompletedToday(now: at(7, 9, 0), calendar: calendar))
    }

    func testLateNightModeResetsOnTheNextDayOnly() {
        let profile = UserProfile()
        profile.activateLateNightMode(at: at(6, 23, 30))
        profile.resetLateNightIfNeeded(now: at(6, 23, 59), calendar: calendar)
        XCTAssertTrue(profile.lateNightModeActiveToday)

        profile.resetLateNightIfNeeded(now: at(7, 0, 5), calendar: calendar)
        XCTAssertFalse(profile.lateNightModeActiveToday)
        XCTAssertNil(profile.lateNightActivatedOn)
    }

    // MARK: WorkoutProgression

    func testTodaySessionAndLastSetsUseTheGivenDay() throws {
        let yesterday = WorkoutSession(date: at(6, 23, 0), splitDay: .upperA)
        let today = WorkoutSession(date: at(7, 0, 10), splitDay: .upperA)
        context.insert(yesterday)
        context.insert(today)
        let old = SetLog(exerciseName: "Bench", weightKg: 60, reps: 8, setNumber: 1, session: yesterday)
        let new = SetLog(exerciseName: "Bench", weightKg: 62.5, reps: 8, setNumber: 1, session: today)
        context.insert(old)
        context.insert(new)
        yesterday.setLogs = [old]
        today.setLogs = [new]
        try context.save()
        let sessions = [yesterday, today]
        let now = at(7, 8, 0)

        XCTAssertTrue(WorkoutProgression.todaySession(splitDay: .upperA, sessions: sessions, now: now, calendar: calendar) === today)
        XCTAssertNil(WorkoutProgression.todaySession(splitDay: .lowerA, sessions: sessions, now: now, calendar: calendar))
        let last = WorkoutProgression.lastSets(for: "Bench", in: sessions, now: now, calendar: calendar)
        XCTAssertEqual(last.map(\.weightKg), [60], "Today's session is left out")
    }

    func testDeloadNudgeAfterSixWeeks() {
        let first = WorkoutSession(date: at(1, 9, 0), splitDay: .upperA)
        context.insert(first)
        let sixWeeksLater = first.date.addingTimeInterval(42 * 86_400)
        XCTAssertFalse(WorkoutProgression.shouldNudgeDeload(sessions: [first], now: sixWeeksLater.addingTimeInterval(-60)))
        XCTAssertTrue(WorkoutProgression.shouldNudgeDeload(sessions: [first], now: sixWeeksLater))

        let deload = WorkoutSession(date: at(10, 9, 0), splitDay: .lowerA, isDeload: true)
        context.insert(deload)
        XCTAssertFalse(WorkoutProgression.shouldNudgeDeload(sessions: [first, deload], now: sixWeeksLater),
                       "Counted from the last deload")
    }

    // MARK: Store writes use the store's clock

    func testSkincareLogAndWorkoutSessionStartAfterLocalMidnight() throws {
        let lateLog = SkincareNightLog(date: at(6, 23, 30))
        context.insert(lateLog)
        try context.save()
        let store = LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: at(7, 0, 15), calendar: calendar))

        let log = store.upsertSkincareNightLog { _ in }
        XCTAssertFalse(log === lateLog)
        XCTAssertEqual(log.date, at(7, 0, 15))

        let session = store.ensureWorkoutSession(splitDay: .upperA, notes: nil)
        XCTAssertEqual(session.date, at(7, 0, 15))
        XCTAssertTrue(store.ensureWorkoutSession(splitDay: .upperA, notes: nil) === session)
    }

    // MARK: Pure math

    func testNutritionTargets() {
        XCTAssertEqual(NutritionMath.proteinTargetG(weightKg: 85), 170)
        XCTAssertEqual(NutritionMath.bmr(weightKg: 85, heightCm: 179, age: 25, sex: .male), 1848.75, accuracy: 0.001)
        XCTAssertEqual(NutritionMath.bmr(weightKg: 85, heightCm: 179, age: 25, sex: .female), 1682.75, accuracy: 0.001)
        let profile = UserProfile(weightKg: 85, heightCm: 179, age: 25, sex: .male, activityMultiplier: 1.4)
        XCTAssertEqual(NutritionMath.tdee(profile: profile), 2588.25, accuracy: 0.001)
        XCTAssertEqual(NutritionMath.calorieTarget(profile: profile), 2135.30625, accuracy: 0.001)
    }

    func testSkincareRotationSpacesStrongActives() {
        XCTAssertEqual(SkincareRotation.recommended(after: .none), .azelaicAcid)
        XCTAssertEqual(SkincareRotation.recommended(after: .azelaicAcid), .adapalene)
        XCTAssertEqual(SkincareRotation.recommended(after: .adapalene), .azelaicAcid)
        XCTAssertEqual(SkincareRotation.recommended(after: .benzoylPeroxide), .azelaicAcid)
    }

    // MARK: Helpers

    private func at(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
}
