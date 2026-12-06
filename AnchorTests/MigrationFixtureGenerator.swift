import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// Writes a synthetic on-disk store using the schema as it exists when this runs.
///
/// Skipped unless `ANCHOR_FIXTURE_OUT` and `ANCHOR_FIXTURE_NAME` are set (pass them to xcodebuild with the
/// `TEST_RUNNER_` prefix). Name the file after the schema version that writes it, e.g. `AnchorStore-v1`.
/// Used once per schema version to capture a store that later versions must still open.
/// Data is synthetic only — never copy a real device store into the fixtures.
@MainActor
final class MigrationFixtureGenerator: XCTestCase {
    func testGenerateFixtureStore() throws {
        let env = ProcessInfo.processInfo.environment
        guard let outDir = env["ANCHOR_FIXTURE_OUT"], let name = env["ANCHOR_FIXTURE_NAME"] else {
            throw XCTSkip("Set ANCHOR_FIXTURE_OUT and ANCHOR_FIXTURE_NAME to generate a migration fixture.")
        }
        let url = URL(fileURLWithPath: outDir).appendingPathComponent("\(name).store")
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
        }

        let schema = AnchorSchema.make()
        let container = try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, url: url)]
        )
        let context = container.mainContext
        try MigrationFixture.populate(context)
        if name == "AnchorStore-v4" {
            // Non-default V4 values, so later versions can show they survive (PLAN-008 step 1).
            let prefs = NotificationScheduler.ensurePreferences(in: context)
            prefs.briefingOffsetMinutes = MigrationFixture.briefingOffsetMinutes
            prefs.briefingAlarmCardAnswered = true
        }
        try context.save()
    }
}

/// Synthetic records shared by the generator and the migration tests.
enum MigrationFixture {
    static let referenceDate: Date = {
        var components = DateComponents()
        components.year = 2026
        components.month = 9
        components.day = 10
        components.hour = 9
        return Calendar(identifier: .gregorian).date(from: components)!
    }()

    static let profileAge = 31
    static let sessionNotes = "fixture-session"
    static let setLogCount = 2
    static let planTaskTitle = "fixture-plan-task"
    static let suggestionTitle = "fixture-suggestion"
    /// Written into the v4 fixture only.
    static let briefingOffsetMinutes = 15

    @MainActor
    static func populate(_ context: ModelContext) throws {
        try SeedData.seedIfNeeded(context: context)

        context.insert(UserProfile(age: profileAge, currentMode: .livingAlone))

        let session = WorkoutSession(date: referenceDate, splitDay: .upperA, notes: sessionNotes)
        context.insert(session)
        for setNumber in 1...setLogCount {
            let log = SetLog(exerciseName: "Bench Press", weightKg: 60, reps: 8, setNumber: setNumber, session: session)
            context.insert(log)
        }

        let item = try XCTUnwrap(try context.fetch(FetchDescriptor<DailyChecklistItem>()).first)
        context.insert(ChecklistCompletionEvent(
            checklistItemID: item.id,
            completedAt: referenceDate,
            modeAtCompletion: .livingAlone,
            idempotencyKey: "fixture-checklist"
        ))

        let task = try XCTUnwrap(try context.fetch(FetchDescriptor<PeriodicTask>()).first)
        context.insert(PeriodicTaskCompletionEvent(
            periodicTaskID: task.id,
            completedAt: referenceDate,
            idempotencyKey: "fixture-periodic"
        ))

        let activity = Activity(title: "fixture-activity", createdAt: referenceDate)
        let planTask = PlanTask(title: planTaskTitle, estimatedDurationMinutes: 45, createdAt: referenceDate)
        context.insert(activity)
        context.insert(planTask)
        context.insert(TimeBlock(
            startAt: referenceDate,
            endAt: referenceDate.addingTimeInterval(45 * 60),
            kind: .task,
            planTaskID: planTask.id,
            createdAt: referenceDate
        ))

        context.insert(RoutineSuggestionRecord(
            observationKind: ObservationKind.allCases[0],
            title: suggestionTitle,
            reason: "fixture",
            confidence: ConfidenceBand.allCases[0],
            confidenceCopy: "fixture",
            proposedAction: "fixture",
            preferenceKey: LearnedPreferenceKey.allCases[0],
            createdAt: referenceDate
        ))
    }
}
