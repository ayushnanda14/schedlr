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
        XCTAssertNil(HomeProgram.nextVariation(after: "Plank hold", on: .upperA), "No ladder")
        XCTAssertEqual(HomeProgram.nextVariation(after: "Pike push-up", on: .upperA), "Elevated pike push-up")
        XCTAssertEqual(HomeProgram.nextVariation(after: "Pike push-up", on: .upperB), "Elevated pike push-up", "Same movement, same ladder")
        XCTAssertEqual(HomeProgram.nextVariation(after: "Incline diamond push-up", on: .upperB), "Diamond push-up")
    }

    /// Sets link to exercises by name, so a shared name would merge gym and home histories, or two
    /// home movements. The only shared names are the same movement on two days, with one ladder.
    func testHomeNamesNeverMatchGymNamesAndRungsAreUnique() {
        let gym = Set(SeedData.gymExercises.map { $0.0.lowercased() })
        // One entry per movement: a name repeated across days must carry the same ladder.
        var movements: [String: [String]] = [:]
        for exercise in HomeProgram.days.flatMap(\.exercises) {
            let ladder = exercise.variations.isEmpty ? [exercise.name] : exercise.variations
            if let existing = movements[exercise.name] {
                XCTAssertEqual(existing, ladder, "\(exercise.name) differs between days")
            }
            movements[exercise.name] = ladder
        }
        let names = movements.values.flatMap { $0 }
        XCTAssertEqual(names.count, Set(names.map { $0.lowercased() }).count, "A rung or name belongs to one movement only")
        XCTAssertTrue(gym.isDisjoint(with: names.map { $0.lowercased() }), "Home names overlap gym names")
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
        XCTAssertEqual(hint("Push-up", [15, 15, 15]), "All sets at 15 — try decline push-up next time.")
        XCTAssertEqual(hint("Push-up", [16, 15, 15]), "All sets at 15 — try decline push-up next time.")
        XCTAssertEqual(
            HomeProgram.variationHint(name: "Glute bridge", on: .lowerA, targetSets: 3, top: 20, lastReps: [20, 20, 20]),
            "All sets at 20 — try glute bridge, one leg next time."
        )
        XCTAssertNil(hint("Push-up", [15, 15, 14]), "One set short")
        XCTAssertNil(hint("Push-up", [15, 15]), "Too few sets")
        XCTAssertNil(hint("Push-up", []), "No last session")
        XCTAssertNil(hint("Archer push-up", [15, 15, 15]), "Last rung")
        XCTAssertNil(hint("Plank hold", [60, 60, 60]), "No ladder")
    }

    func testHistorySetsShowRepsOrSecondsAtHomeAndKgAtTheGym() {
        func line(_ name: String, _ weight: Double, _ reps: Int) -> String {
            WorkoutProgression.formattedHistorySet(
                SetLog(exerciseName: name, weightKg: weight, reps: reps, setNumber: 1, session: nil), split: .upperA
            )
        }
        XCTAssertEqual(line("Push-up", 0, 15), "15 reps")
        XCTAssertEqual(line("Plank hold", 0, 45), "45 s")
        XCTAssertEqual(line("Bench Press", 60, 8), "60 kg × 8")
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
        XCTAssertEqual(upperA.map(\.name), ["Push-up", "Pike push-up", "Chair dip", "Doorway towel row", "Plank hold"])
        XCTAssertEqual(upperA.last?.repRangeHigh, 60)
        XCTAssertTrue(try exercises(.home).contains { $0.name == "Incline diamond push-up" })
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
        XCTAssertEqual(homeUpperA.map(\.name), ["Push-up", "Pike push-up", "Chair dip", "Doorway towel row", "Plank hold"])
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

        XCTAssertTrue(store.switchHomeExercise(named: "Push-up", to: "Decline push-up"))

        XCTAssertEqual(pushUp.name, "Decline push-up")
        XCTAssertEqual(pushUp.place, .home)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SetLog>()).map(\.exerciseName), ["Push-up"])
        XCTAssertEqual(HomeProgram.nextVariation(after: pushUp.name, on: pushUp.splitDay), "Archer push-up")
    }

    func testSwitchRenamesTheMovementOnEveryDay() throws {
        try SeedData.seedHomeProgramIfNeeded(context: context)
        let store = LocalSwiftDataStore(context: context)

        XCTAssertTrue(store.switchHomeExercise(named: "Pike push-up", to: "Elevated pike push-up"))

        let pikes = try exercises(.home).filter { $0.name.contains("ike push-up") }
        XCTAssertEqual(pikes.map(\.splitDay).sorted { $0.rawValue < $1.rawValue }, [.upperA, .upperB])
        XCTAssertTrue(pikes.allSatisfy { $0.name == "Elevated pike push-up" })
    }

    func testSwitchIsRefusedWhenTheNewNameIsTaken() throws {
        try SeedData.seedIfNeeded(context: context)
        let store = LocalSwiftDataStore(context: context)

        XCTAssertFalse(store.switchHomeExercise(named: "Push-up", to: "Bench Press"), "A gym exercise has that name")
        XCTAssertFalse(store.switchHomeExercise(named: "Push-up", to: "Chair dip"), "Another home exercise has that name")
        XCTAssertTrue(try exercises(.home).contains { $0.name == "Push-up" })
    }

    /// Fix round 1, item 5: gym history and its weight hint survive a trip to Home and back, and
    /// home sets never carry weight.
    func testGymHistorySurvivesHomeAndBackAndHomeSetsWeighNothing() throws {
        try SeedData.seedIfNeeded(context: context)
        let profile = UserProfile()
        context.insert(profile)
        let yesterday = Date().addingTimeInterval(-24 * 3600)
        let gymSession = WorkoutSession(date: yesterday, splitDay: .lowerA)
        context.insert(gymSession)
        for number in 1...3 {
            let set = SetLog(exerciseName: "Squat", weightKg: 80, reps: 10, setNumber: number, session: gymSession)
            context.insert(set)
            gymSession.setLogs.append(set)
        }
        try context.save()
        let all = try context.fetch(FetchDescriptor<Exercise>())
        let squat = try XCTUnwrap(all.first { $0.place == .gym && $0.name == "Squat" })
        func gymState() -> ([Double], Bool) {
            let sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
            let last = WorkoutProgression.lastSets(for: "Squat", in: sessions)
            return (last.map(\.weightKg), WorkoutProgression.isReadyToIncreaseWeight(exercise: squat, lastSets: last))
        }
        let before = gymState()
        XCTAssertEqual(before.0, [80, 80, 80])
        XCTAssertTrue(before.1)

        profile.trainingPlace = .home
        let store = LocalSwiftDataStore(context: context)
        let homeSquat = try XCTUnwrap(WorkoutProgression.program(all, split: .lowerA, place: .home).first)
        XCTAssertEqual(homeSquat.name, "Bodyweight squat")
        XCTAssertEqual(WorkoutProgression.weight(80, for: homeSquat), 0, "No weight carried into a home set")
        let session = store.ensureWorkoutSession(splitDay: .lowerA, notes: nil)
        store.logSet(session: session, exerciseName: homeSquat.name, weightKg: WorkoutProgression.weight(80, for: homeSquat), reps: 20, setNumber: 1)
        profile.trainingPlace = .gym

        let after = gymState()
        XCTAssertEqual(after.0, before.0)
        XCTAssertEqual(after.1, before.1)
        XCTAssertEqual(WorkoutProgression.weight(80, for: squat), 80)
        let homeSets = try context.fetch(FetchDescriptor<SetLog>()).filter { $0.exerciseName == "Bodyweight squat" }
        XCTAssertEqual(homeSets.map(\.weightKg), [0])
    }

    private func exercises(_ place: TrainingPlace) throws -> [Exercise] {
        try context.fetch(FetchDescriptor<Exercise>()).filter { $0.place == place }
    }
}
