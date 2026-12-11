import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// PLAN-016 task 3: the home program, its seed, and switching between home and gym.
@MainActor
final class HomeProgramTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUpWithError() throws {
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
    }

    // MARK: - Program data

    func testEveryDayHasFiveExercisesAndEveryLadderContainsItsExercise() {
        XCTAssertEqual(HomeProgram.days.map(\.split), [.upperA, .lowerA, .upperB, .lowerB])
        for day in HomeProgram.days {
            XCTAssertEqual(day.exercises.count, 5, day.name)
            for exercise in day.exercises where !exercise.variations.isEmpty {
                XCTAssertTrue(exercise.variations.contains(exercise.name), exercise.name)
            }
        }
    }

    func testLaddersGoFromEasierToHarderAndStopAtTheLastRung() {
        XCTAssertEqual(HomeProgram.nextVariation(after: "Incline push-up", on: .upperA), "Push-up")
        XCTAssertEqual(HomeProgram.nextVariation(after: "Push-up", on: .upperA), "Decline push-up")
        XCTAssertEqual(HomeProgram.nextVariation(after: "Decline push-up", on: .upperA), "Archer push-up")
        XCTAssertNil(HomeProgram.nextVariation(after: "Archer push-up", on: .upperA))
        XCTAssertNil(HomeProgram.nextVariation(after: "Plank", on: .upperA), "No ladder")
        XCTAssertNil(HomeProgram.nextVariation(after: "Pike push-up", on: .upperB), "Upper B's pike push-up has no ladder")
        XCTAssertEqual(HomeProgram.nextVariation(after: "Pike push-up", on: .upperA), "Elevated pike push-up")
    }

    func testTargetsShowSecondsForHoldsAndSides() {
        let upperA = HomeProgram.days[0].exercises
        XCTAssertEqual(upperA[0].target, "3 × 8–15")
        XCTAssertEqual(upperA[4].target, "3 × 30–60 s")
        XCTAssertEqual(HomeProgram.days[2].exercises[4].target, "2 × 20–40 s each side")
    }

    func testTheHintNeedsEverySetAtTheTopOfTheRange() {
        func hint(_ name: String, _ reps: [Int]) -> String? {
            HomeProgram.variationHint(name: name, on: .upperA, targetSets: 3, top: 15, lastReps: reps)
        }
        XCTAssertEqual(hint("Push-up", [15, 15, 15]), "All sets at 15 — try decline push-ups next time.")
        XCTAssertEqual(hint("Push-up", [16, 15, 15]), "All sets at 15 — try decline push-ups next time.")
        XCTAssertNil(hint("Push-up", [15, 15, 14]), "One set short")
        XCTAssertNil(hint("Push-up", [15, 15]), "Too few sets")
        XCTAssertNil(hint("Push-up", []), "No last session")
        XCTAssertNil(hint("Archer push-up", [15, 15, 15]), "Last rung")
        XCTAssertNil(hint("Plank", [60, 60, 60]), "No ladder")
    }

    // MARK: - Seed

    func testTheHomeSeedRunsOnceAndLeavesGymExercisesAlone() throws {
        try SeedData.seedIfNeeded(context: context)
        let gymBefore = try exercises(.gym).map { "\($0.id)|\($0.name)|\($0.updatedAt)" }.sorted()

        try SeedData.seedIfNeeded(context: context)
        try SeedData.seedHomeProgramIfNeeded(context: context)

        XCTAssertEqual(try exercises(.home).count, 20)
        XCTAssertEqual(try exercises(.gym).map { "\($0.id)|\($0.name)|\($0.updatedAt)" }.sorted(), gymBefore)
        let upperA = try exercises(.home).filter { $0.splitDay == .upperA }.sorted { $0.orderIndex < $1.orderIndex }
        XCTAssertEqual(upperA.map(\.name), ["Push-up", "Pike push-up", "Chair dip", "Doorway towel row", "Plank"])
        XCTAssertEqual(upperA.last?.repRangeHigh, 60)
        XCTAssertTrue(upperA.last?.isTimedHold == true)
    }

    func testAnExistingStoreGetsTheHomeProgramOnce() throws {
        let squat = Exercise(name: "My squat", splitDay: .lowerA, targetSetCount: 5, repRangeLow: 5, repRangeHigh: 5, orderIndex: 0)
        context.insert(squat)
        try context.save()

        try SeedData.seedIfNeeded(context: context)
        try SeedData.seedIfNeeded(context: context)

        XCTAssertEqual(try exercises(.gym).map(\.name), ["My squat"], "No gym seed on a store that has exercises")
        XCTAssertEqual(try exercises(.home).count, 20)
    }

    func testADeletedHomeExerciseIsNotSeededAgain() throws {
        try SeedData.seedHomeProgramIfNeeded(context: context)
        let homes = try exercises(.home)
        homes.forEach { $0.markDeleted() }
        try context.save()

        try SeedData.seedHomeProgramIfNeeded(context: context)
        XCTAssertEqual(try exercises(.home).count, 20, "Only the deleted rows; nothing new")
    }

    // MARK: - Place filter and switching

    func testSwitchingPlaceChangesTheProgramAndKeepsHistory() throws {
        try SeedData.seedIfNeeded(context: context)
        let store = LocalSwiftDataStore(context: context)
        let profile = UserProfile()
        context.insert(profile)
        let all = try context.fetch(FetchDescriptor<Exercise>())

        let gymUpperA = WorkoutProgression.program(all, split: .upperA, place: profile.trainingPlace).map(\.name)
        XCTAssertFalse(gymUpperA.isEmpty)
        let session = store.ensureWorkoutSession(splitDay: .upperA, notes: nil)
        store.logSet(session: session, exerciseName: gymUpperA[0], weightKg: 60, reps: 8, setNumber: 1)

        profile.trainingPlace = .home
        store.persist(profile)
        let homeUpperA = WorkoutProgression.program(all, split: .upperA, place: profile.trainingPlace)
        XCTAssertEqual(homeUpperA.map(\.name), ["Push-up", "Pike push-up", "Chair dip", "Doorway towel row", "Plank"])
        XCTAssertTrue(homeUpperA.allSatisfy { $0.place == .home })

        profile.trainingPlace = .gym
        store.persist(profile)
        XCTAssertEqual(WorkoutProgression.program(all, split: .upperA, place: profile.trainingPlace).map(\.name), gymUpperA)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SetLog>()).map(\.exerciseName), [gymUpperA[0]])
    }

    func testSwitchRenamesTheExerciseAndOlderSetsKeepTheirName() throws {
        try SeedData.seedHomeProgramIfNeeded(context: context)
        let store = LocalSwiftDataStore(context: context)
        let pushUp = try XCTUnwrap(try exercises(.home).first { $0.name == "Push-up" })
        let session = store.ensureWorkoutSession(splitDay: .upperA, notes: nil)
        store.logSet(session: session, exerciseName: "Push-up", weightKg: 0, reps: 15, setNumber: 1)

        store.renameExercise(pushUp, to: "Decline push-up")

        XCTAssertEqual(pushUp.name, "Decline push-up")
        XCTAssertEqual(pushUp.place, .home)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SetLog>()).map(\.exerciseName), ["Push-up"])
        XCTAssertEqual(HomeProgram.nextVariation(after: pushUp.name, on: pushUp.splitDay), "Archer push-up")
    }

    private func exercises(_ place: TrainingPlace) throws -> [Exercise] {
        try context.fetch(FetchDescriptor<Exercise>()).filter { $0.place == place }
    }
}
