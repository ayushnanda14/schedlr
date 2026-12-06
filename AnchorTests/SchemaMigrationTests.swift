import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// Proves stores written by earlier schema versions still open with the current schema (ADR-001).
@MainActor
final class SchemaMigrationTests: XCTestCase {
    private var workDir: URL!

    override func setUpWithError() throws {
        workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SchemaMigrationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workDir)
    }

    func testSchemaVersionsRegisterTheirModels() {
        XCTAssertEqual(AnchorSchemaV1.models.count, 27)
        XCTAssertEqual(AnchorSchemaV2.models.count, 29)
        XCTAssertEqual(AnchorSchema.make().entities.count, 29)
        XCTAssertEqual(AnchorMigrationPlan.schemas.count, 2)
    }

    /// PLAN-005: a store written by V1 (fixture generated before V2 existed) migrates to V2,
    /// keeps its records, gets the new defaults, and accepts the new models.
    func testV1StoreMigratesToV2() throws {
        let url = try copyFixture(named: "AnchorStore-v1")
        do {
            let container = try makeContainer(url: url)
            let context = container.mainContext
            let profiles = try context.fetch(FetchDescriptor<UserProfile>())
            XCTAssertEqual(profiles.count, 1)
            XCTAssertEqual(profiles.first?.age, MigrationFixture.profileAge)
            let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
            XCTAssertEqual(sessions.first?.setLogs.count, MigrationFixture.setLogCount)
            let planTask = try XCTUnwrap(try context.fetch(FetchDescriptor<PlanTask>()).first)
            XCTAssertEqual(planTask.title, MigrationFixture.planTaskTitle)
            XCTAssertEqual(try context.fetch(FetchDescriptor<TimeBlock>()).first?.planTaskID, planTask.id)
            for prefs in try context.fetch(FetchDescriptor<NotificationPreferences>()) {
                XCTAssertTrue(prefs.blockRemindersEnabled, "New property must default to on")
            }
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<StatusEvent>()), 0)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<SleepSchedule>()), 0)

            context.insert(StatusEvent(kind: .working, startedAt: MigrationFixture.referenceDate))
            context.insert(SleepSchedule())
            try context.save()
        }
        let reopened = try makeContainer(url: url)
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<StatusEvent>()), 1)
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<SleepSchedule>()), 1)
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<UserProfile>()), 1)
    }

    func testUnversionedV0StoreOpensAsV1AndKeepsRecords() throws {
        let container = try openFixtureCopy()
        let context = container.mainContext

        let profiles = try context.fetch(FetchDescriptor<UserProfile>())
        XCTAssertEqual(profiles.count, 1)
        XCTAssertEqual(profiles.first?.age, MigrationFixture.profileAge)
        XCTAssertEqual(profiles.first?.currentMode, .livingAlone)

        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions.first?.notes, MigrationFixture.sessionNotes)
        XCTAssertEqual(sessions.first?.setLogs.count, MigrationFixture.setLogCount)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SetLog>()), MigrationFixture.setLogCount)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exercise>()), 25)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ChecklistCompletionEvent>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<PeriodicTaskCompletionEvent>()), 1)

        let planTask = try XCTUnwrap(try context.fetch(FetchDescriptor<PlanTask>()).first)
        XCTAssertEqual(planTask.title, MigrationFixture.planTaskTitle)
        let block = try XCTUnwrap(try context.fetch(FetchDescriptor<TimeBlock>()).first)
        XCTAssertEqual(block.planTaskID, planTask.id)

        let suggestion = try XCTUnwrap(try context.fetch(FetchDescriptor<RoutineSuggestionRecord>()).first)
        XCTAssertEqual(suggestion.title, MigrationFixture.suggestionTitle)
    }

    func testMigratedStoreReopensAndAcceptsWrites() throws {
        let url = try copyFixture()
        do {
            let first = try makeContainer(url: url)
            first.mainContext.insert(WeightEntry(date: MigrationFixture.referenceDate, weightKg: 80))
            try first.mainContext.save()
        }
        let second = try makeContainer(url: url)
        XCTAssertEqual(try second.mainContext.fetchCount(FetchDescriptor<WeightEntry>()), 1)
        XCTAssertEqual(try second.mainContext.fetchCount(FetchDescriptor<UserProfile>()), 1)
    }

    /// The very first build (92a465f) had 20 of the 27 models. A device that last ran that build must still
    /// open: its shape matches no version, so it goes through the V1 bridge, then V1 → V2.
    func testInitCommitStoreOpensThroughBridge() throws {
        let url = try copyFixture(named: "AnchorStore-v0-init")
        let container = try makeContainer(url: url)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<UserProfile>()), 1)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<Exercise>()), 25)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<RoutineStep>()), 0)
    }

    /// Rollback safety (ADR-001): a store opened through the V1 plan must still open with the
    /// pre-versioning container that builds up to 8da4ee3 used.
    func testV1OpenedStoreStillOpensWithPreVersioningContainer() throws {
        let url = try copyFixture()
        do {
            let versioned = try makeContainer(url: url)
            versioned.mainContext.insert(WeightEntry(date: MigrationFixture.referenceDate, weightKg: 80))
            try versioned.mainContext.save()
        }
        let legacySchema = Schema(AnchorSchemaV1.models)
        let legacy = try ModelContainer(
            for: legacySchema,
            configurations: [ModelConfiguration(schema: legacySchema, url: url)]
        )
        XCTAssertEqual(try legacy.mainContext.fetchCount(FetchDescriptor<UserProfile>()), 1)
        XCTAssertEqual(try legacy.mainContext.fetchCount(FetchDescriptor<WeightEntry>()), 1)
        XCTAssertEqual(try legacy.mainContext.fetchCount(FetchDescriptor<SetLog>()), MigrationFixture.setLogCount)
    }

    /// Rollback to a Phase 0–2 build (V1-only plan) after V2 has opened the store: the older build
    /// still opens it and keeps every V1 record. Records only V2 knows about (statuses, the sleep
    /// schedule) don't survive the round trip. Documents the ADR-001 rollback trade-off for V2.
    func testRollbackToV1BuildKeepsV1RecordsAndDropsV2OnlyRecords() throws {
        let url = try copyFixture(named: "AnchorStore-v1")
        do {
            let v2 = try makeContainer(url: url)
            v2.mainContext.insert(StatusEvent(kind: .working, startedAt: MigrationFixture.referenceDate))
            v2.mainContext.insert(WeightEntry(date: MigrationFixture.referenceDate, weightKg: 80))
            try v2.mainContext.save()
        }
        do {
            let v1 = Schema(versionedSchema: AnchorSchemaV1.self)
            let older = try ModelContainer(
                for: v1,
                migrationPlan: AnchorV1BridgePlan.self,
                configurations: [ModelConfiguration(schema: v1, url: url)]
            )
            XCTAssertEqual(try older.mainContext.fetchCount(FetchDescriptor<AnchorSchemaV1.UserProfile>()), 1)
            XCTAssertEqual(try older.mainContext.fetchCount(FetchDescriptor<AnchorSchemaV1.WeightEntry>()), 1)
        }
        let back = try makeContainer(url: url)
        XCTAssertEqual(try back.mainContext.fetchCount(FetchDescriptor<UserProfile>()), 1)
        XCTAssertEqual(try back.mainContext.fetchCount(FetchDescriptor<WeightEntry>()), 1)
        XCTAssertEqual(try back.mainContext.fetchCount(FetchDescriptor<StatusEvent>()), 0)
    }

    // MARK: - Helpers

    private func openFixtureCopy() throws -> ModelContainer {
        try makeContainer(url: copyFixture())
    }

    private func copyFixture(named name: String = "AnchorStore-v0") throws -> URL {
        let bundle = Bundle(for: Self.self)
        let source = try XCTUnwrap(
            bundle.url(forResource: name, withExtension: "store", subdirectory: "Fixtures"),
            "Fixture store \(name) missing from test bundle"
        )
        let destination = workDir.appendingPathComponent("\(name).store")
        try FileManager.default.copyItem(at: source, to: destination)
        return destination
    }

    /// The same open path the app uses, including the V1 bridge.
    private func makeContainer(url: URL) throws -> ModelContainer {
        try AnchorStoreOpener.open { schema in
            ModelConfiguration(schema: schema, url: url)
        }
    }
}
