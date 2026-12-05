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

    func testCurrentSchemaRegistersAllV1Models() {
        XCTAssertEqual(AnchorSchemaV1.models.count, 27)
        XCTAssertEqual(AnchorSchema.make().entities.count, 27)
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

    /// The very first build (92a465f) had 20 of the 27 models. A device that last ran that build must still open.
    func testInitCommitStoreOpensAsV1() throws {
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

    private func makeContainer(url: URL) throws -> ModelContainer {
        let schema = AnchorSchema.make()
        return try ModelContainer(
            for: schema,
            migrationPlan: AnchorMigrationPlan.self,
            configurations: [ModelConfiguration(schema: schema, url: url)]
        )
    }
}
