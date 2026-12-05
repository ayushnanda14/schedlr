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

        XCTAssertEqual(try count(Exercise.self), 25)
        XCTAssertEqual(try count(GymScheduleDay.self), 7)
        XCTAssertEqual(try count(PeriodicTask.self), 3)
        XCTAssertEqual(try count(DailyChecklistItem.self), 10)
        XCTAssertEqual(try count(NotificationPreferences.self), 1)
        XCTAssertEqual(try count(SuggestionPreferences.self), 1)
        XCTAssertEqual(try count(RoutineStep.self), RoutineCatalog.skincareSteps.count)
        XCTAssertEqual(try count(UserProfile.self), 0, "Seeding must not create a profile; onboarding does")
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
