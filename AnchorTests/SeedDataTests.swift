import Foundation
import SwiftData
import XCTest
@testable import Anchor

@MainActor
final class SeedDataTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUpWithError() throws {
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
    }

    func testFirstSeedCreatesCatalogAndPreferences() throws {
        try SeedData.seedIfNeeded(context: context)

        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        XCTAssertEqual(exercises.filter { $0.place == .gym }.count, 25)
        XCTAssertEqual(exercises.filter { $0.place == .home }.count, 0, "No home program since PLAN-019 task 6")
        XCTAssertEqual(try count(GymScheduleDay.self), 7)
        XCTAssertEqual(try count(PeriodicTask.self), 3)
        XCTAssertEqual(try count(DailyChecklistItem.self), 10)
        XCTAssertEqual(try count(NotificationPreferences.self), 1)
        XCTAssertEqual(try count(SuggestionPreferences.self), 1)
        XCTAssertEqual(try count(RoutineStep.self), RoutineCatalog.skincareSteps.count)
        XCTAssertEqual(try count(UserProfile.self), 0, "Seeding must not create a profile; onboarding does")
    }

    /// TD-019: a soft-deleted sleep schedule is not reused; seeding makes a live one.
    func testSoftDeletedSleepScheduleIsNotReused() throws {
        let old = SleepSchedule()
        old.markDeleted()
        context.insert(old)
        try context.save()

        let schedule = SeedData.ensureSleepSchedule(in: context)
        XCTAssertNotEqual(schedule.id, old.id)
        XCTAssertNotEqual(schedule.syncStatus, .pendingDelete)
    }

    func testSleepScheduleTakesBedtimeFromTheExistingReminder() throws {
        let prefs = NotificationPreferences()
        prefs.bedtimeHour = 23
        prefs.bedtimeMinute = 15
        context.insert(prefs)
        try context.save()

        try SeedData.seedIfNeeded(context: context)
        try SeedData.seedIfNeeded(context: context)

        let schedules = try context.fetch(FetchDescriptor<SleepSchedule>())
        XCTAssertEqual(schedules.count, 1, "Backfill runs once")
        XCTAssertEqual(schedules.first?.bedtimeHour, 23)
        XCTAssertEqual(schedules.first?.bedtimeMinute, 15)
        XCTAssertEqual(schedules.first?.wakeHour, 7)
        XCTAssertEqual(schedules.first?.minimumSleepMinutes, 420)
    }

    func testSleepScheduleClampsStoredValues() throws {
        let schedule = SeedData.ensureSleepSchedule(in: context)
        schedule.minimumSleepMinutes = 30
        schedule.windDownMinutes = -10
        schedule.maxLateShiftMinutes = -5
        let plan = schedule.plan
        XCTAssertEqual(plan.minimumSleepMinutes, 240)
        XCTAssertEqual(plan.windDownMinutes, 0)
        XCTAssertEqual(plan.maxLateShiftMinutes, 0)
    }

    func testSeedingAgainAddsNothing() throws {
        try SeedData.seedIfNeeded(context: context)
        let before = try snapshot()

        try SeedData.seedIfNeeded(context: context)

        XCTAssertEqual(try snapshot(), before)
    }

    func testCompletionBackfillRunsOnceForLegacyLastCompletedDates() throws {
        try SeedData.seedIfNeeded(context: context)
        let legacyDate = Date(timeIntervalSince1970: 1_788_000_000)
        let item = try XCTUnwrap(try context.fetch(FetchDescriptor<DailyChecklistItem>()).first)
        let task = try XCTUnwrap(try context.fetch(FetchDescriptor<PeriodicTask>()).first)
        item.lastCompletedDate = legacyDate
        task.lastCompletedDate = legacyDate
        try context.save()

        try SeedData.seedIfNeeded(context: context)
        try SeedData.seedIfNeeded(context: context)

        let checklistEvents = try context.fetch(FetchDescriptor<ChecklistCompletionEvent>())
        XCTAssertEqual(checklistEvents.filter { $0.checklistItemID == item.id }.count, 1)
        XCTAssertEqual(checklistEvents.first?.completedAt, legacyDate)
        let taskEvents = try context.fetch(FetchDescriptor<PeriodicTaskCompletionEvent>())
        XCTAssertEqual(taskEvents.filter { $0.periodicTaskID == task.id }.count, 1)
    }

    func testSeededRecordIDsAreUnique() throws {
        try SeedData.seedIfNeeded(context: context)
        let ids = try context.fetch(FetchDescriptor<Exercise>()).map(\.id)
            + context.fetch(FetchDescriptor<DailyChecklistItem>()).map(\.id)
            + context.fetch(FetchDescriptor<PeriodicTask>()).map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    // MARK: Helpers

    private func count<T: PersistentModel>(_ type: T.Type) throws -> Int {
        try context.fetchCount(FetchDescriptor<T>())
    }

    private func snapshot() throws -> [Int] {
        [
            try count(Exercise.self),
            try count(GymScheduleDay.self),
            try count(PeriodicTask.self),
            try count(DailyChecklistItem.self),
            try count(NotificationPreferences.self),
            try count(SuggestionPreferences.self),
            try count(RoutineStep.self),
            try count(ChecklistCompletionEvent.self),
            try count(PeriodicTaskCompletionEvent.self),
            try count(RoutineCompletionEvent.self),
        ]
    }
}
