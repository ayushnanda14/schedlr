import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// PLAN-019 task 6 (P19-D): the home workout log, which replaced PLAN-016's home program.
@MainActor
final class HomeWorkoutLogTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var store: LocalSwiftDataStore!

    override func setUpWithError() throws {
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        store = storeOn(day: 10)
    }

    // MARK: - Save

    func testSaveLogsWeightlessSetsAndRemembersNewNames() throws {
        insertProfile(place: .home)
        store.logHomeWorkout([
            ParsedEntry(name: "Squats", sets: 3, reps: 12, isTimed: false).logged,
            ParsedEntry(name: "Plank", sets: 3, reps: 45, isTimed: true).logged,
        ])

        let sets = try context.fetch(FetchDescriptor<SetLog>()).filter { !$0.isDeleted }
        XCTAssertEqual(sets.map(\.weightKg), Array(repeating: 0, count: 6))
        XCTAssertEqual(sets.filter { $0.exerciseName == "Squats" }.map(\.setNumber).sorted(), [1, 2, 3])
        XCTAssertEqual(Set(sets.compactMap { $0.session?.id }).count, 1, "One session for today")

        let squats = try XCTUnwrap(try homeExercises().first { $0.name == "Squats" })
        XCTAssertEqual(squats.place, .home)
        XCTAssertEqual(squats.splitDay, .rest, "Outside every split's list")
        XCTAssertEqual(squats.targetSetCount, 3)
        XCTAssertEqual(squats.repRangeHigh, 12)
        XCTAssertFalse(squats.isTimedHold)
        let plank = try XCTUnwrap(try homeExercises().first { $0.name == "Plank" })
        XCTAssertEqual(plank.repRangeHigh, 0)
        XCTAssertTrue(plank.isTimedHold)
    }

    func testATypedNameUsesTheExistingExerciseWhateverItsCase() throws {
        insertHomeExercise("Push-up")
        store.logHomeWorkout([ParsedEntry(name: "push-up", sets: 2, reps: 10, isTimed: false).logged])
        XCTAssertEqual(try homeExercises().map(\.name), ["Push-up"])
        XCTAssertEqual(try liveSets().map(\.exerciseName), ["Push-up", "Push-up"])
    }

    func testLoggingTwiceAddsSetsAfterTheFirst() throws {
        let squats = ParsedEntry(name: "Squats", sets: 2, reps: 12, isTimed: false).logged
        store.logHomeWorkout([squats])
        store.logHomeWorkout([squats])
        XCTAssertEqual(try liveSets().map(\.setNumber).sorted(), [1, 2, 3, 4])
    }

    // MARK: - Same as last time

    func testRememberedAreLoggedHomeExercisesOnlyMostRecentFirst() throws {
        // PLAN-016's seeded home rows stay in the store but are offered only once logged.
        insertHomeExercise("Push-up")
        insertHomeExercise("Plank hold", high: 60)
        let gym = Exercise(name: "Squat", splitDay: .lowerA, targetSetCount: 3, repRangeLow: 8, repRangeHigh: 10, orderIndex: 0)
        context.insert(gym)
        let gymSession = WorkoutSession(date: date(day: 8), splitDay: .lowerA)
        context.insert(gymSession)
        context.insert(SetLog(exerciseName: "Squat", weightKg: 80, reps: 8, setNumber: 1, session: gymSession))
        try context.save()
        XCTAssertEqual(store.rememberedHomeExercises(), [], "Nothing logged at home yet")

        storeOn(day: 8).logHomeWorkout([LoggedExercise(name: "Plank hold", reps: [45, 40], isTimed: true)])
        storeOn(day: 9).logHomeWorkout([LoggedExercise(name: "Squats", reps: [12, 12, 12], isTimed: false)])

        let remembered = store.rememberedHomeExercises()
        XCTAssertEqual(remembered.map(\.name), ["Squats", "Plank hold"])
        XCTAssertEqual(remembered.map(\.label), ["Squats · 3 × 12", "Plank hold · 45 s, 40 s"])
        XCTAssertTrue(remembered[1].isTimed, "PLAN-016's holds still count seconds")
    }

    func testSameAsLastTimeCopiesTheLastSessionsSets() throws {
        storeOn(day: 8).logHomeWorkout([LoggedExercise(name: "Squats", reps: [10, 10], isTimed: false)])
        storeOn(day: 9).logHomeWorkout([LoggedExercise(name: "Squats", reps: [12, 10, 8], isTimed: false)])

        let squats = try XCTUnwrap(store.rememberedHomeExercises().first)
        XCTAssertEqual(squats.reps, [12, 10, 8])
        store.logHomeWorkout([squats])

        let today = try liveSets().filter { calendar.isDate($0.session!.date, inSameDayAs: date(day: 10)) }
        XCTAssertEqual(today.sorted { $0.setNumber < $1.setNumber }.map(\.reps), [12, 10, 8])
    }

    func testLabelsAndWhatVoiceOverReads() {
        XCTAssertEqual(LoggedExercise(name: "Squats", reps: [12, 12, 12], isTimed: false).label, "Squats · 3 × 12")
        XCTAssertEqual(LoggedExercise(name: "Plank", reps: [45, 45, 45], isTimed: true).label, "Plank · 3 × 45 s")
        XCTAssertEqual(
            LoggedExercise(name: "Squats", reps: [12, 12, 12], isTimed: false).spokenLabel,
            "Squats, 3 sets of 12, same as last time"
        )
        XCTAssertEqual(
            LoggedExercise(name: "Plank", reps: [45], isTimed: true).spokenLabel,
            "Plank, 1 set of 45 seconds, same as last time"
        )
        XCTAssertEqual(
            LoggedExercise(name: "Squats", reps: [12, 10], isTimed: false).spokenLabel,
            "Squats, 2 sets: 12, 10, same as last time"
        )
    }

    // MARK: - Undo and the checklist

    func testSavingTicksTheWorkoutItemAndUndoTakesItAllBack() throws {
        insertProfile(place: .home)
        let item = DailyChecklistItem(title: "Gym session", category: .gym, applicableModes: [.normal])
        context.insert(item)
        try context.save()

        let saved = store.logHomeWorkout([ParsedEntry(name: "Squats", sets: 3, reps: 12, isTimed: false).logged])
        XCTAssertTrue(item.isCompletedToday(now: date(day: 10), calendar: calendar))
        XCTAssertEqual(saved.tickedItemID, item.id)

        store.undoHomeWorkout(saved)
        XCTAssertEqual(try liveSets(), [])
        XCTAssertFalse(item.isCompletedToday(now: date(day: 10), calendar: calendar))
        XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutSession>()).filter { !$0.isDeleted }.count, 0, "No empty session left in History")
        XCTAssertEqual(store.rememberedHomeExercises(), [])
    }

    /// Final fix: a log completes today's open "Home workout" from your usual day in the same
    /// save, so Now doesn't keep it; Undo reopens it. A gym-titled routine block is left alone.
    func testLoggingCompletesTodaysRoutineHomeWorkoutAndUndoReopensIt() throws {
        insertProfile(place: .home)
        let day = date(day: 10)
        func routine(_ title: String, hour: Int) throws -> TimeBlock {
            let start = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
            return try XCTUnwrap(try store.createTimeBlocks([(
                ActivityDraft(title: title, kind: .exercise, isFixed: false),
                TimeBlockDraft(startAt: start, endAt: start.addingTimeInterval(45 * 60), kind: .task, provenance: .routine)
            )]).first)
        }
        let home = try routine("Home workout", hour: 19)
        let gym = try routine("Gym: Upper A", hour: 7)

        let saved = store.logHomeWorkout([ParsedEntry(name: "Squats", sets: 1, reps: 12, isTimed: false).logged])
        XCTAssertEqual(store.completedTimeBlockIDs(on: day), [home.id], "Only the Home workout block")
        XCTAssertNotNil(saved.blockCompletionID)

        store.undoHomeWorkout(saved)
        XCTAssertEqual(store.completedTimeBlockIDs(on: day), [], "Undo reopens it")
        store.logHomeWorkout([ParsedEntry(name: "Squats", sets: 1, reps: 12, isTimed: false).logged])
        XCTAssertEqual(store.completedTimeBlockIDs(on: day), [home.id], "Logging again completes it again")
        XCTAssertFalse(store.completedTimeBlockIDs(on: day).contains(gym.id))
    }

    /// Fix 1: Undo of a log isn't your untick, so logging again re-ticks Workout; your own untick
    /// still holds for the day.
    func testUndoThenLogAgainTicksWorkoutAgainButAManualUntickHolds() throws {
        insertProfile(place: .home)
        let item = DailyChecklistItem(title: "Gym session", category: .gym, applicableModes: [.normal])
        context.insert(item)
        try context.save()
        let squats = ParsedEntry(name: "Squats", sets: 1, reps: 12, isTimed: false).logged

        store.undoHomeWorkout(store.logHomeWorkout([squats]))
        XCTAssertFalse(item.isCompletedToday(now: date(day: 10), calendar: calendar))
        store.logHomeWorkout([squats])
        XCTAssertTrue(item.isCompletedToday(now: date(day: 10), calendar: calendar), "Re-ticked after Undo")

        store.toggleChecklistItem(itemID: item.id, mode: .normal)
        store.logHomeWorkout([squats])
        XCTAssertFalse(item.isCompletedToday(now: date(day: 10), calendar: calendar), "Your untick wins for today")
    }

    // MARK: - History and the gym

    /// Fix 1: "plank" and "squat" are gym names; at home they become "… at home" and the gym's
    /// last sets and prefill don't see them.
    func testGymNamesTypedAtHomeKeepTheGymHistoryApart() throws {
        try SeedData.seedIfNeeded(context: context)
        let gym = try context.fetch(FetchDescriptor<Exercise>()).filter { $0.place == .gym }
        let plankName = try XCTUnwrap(gym.first { $0.name.lowercased() == "plank" }?.name)
        let squatName = try XCTUnwrap(gym.first { $0.name.lowercased() == "squat" }?.name)
        let gymSession = WorkoutSession(date: date(day: 9), splitDay: .lowerA)
        context.insert(gymSession)
        context.insert(SetLog(exerciseName: squatName, weightKg: 80, reps: 10, setNumber: 1, session: gymSession))
        try context.save()

        store.logHomeWorkout([
            ParsedEntry(name: "Plank", sets: 2, reps: 45, isTimed: true).logged,
            ParsedEntry(name: "Squat", sets: 3, reps: 20, isTimed: false).logged,
        ])
        store.logHomeWorkout([ParsedEntry(name: "SQUAT", sets: 1, reps: 15, isTimed: false).logged])

        XCTAssertEqual(Set(try homeExercises().map(\.name)), ["Plank at home", "Squat at home"], "Repeats reuse the row")
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let lastSquat = WorkoutProgression.lastSets(for: squatName, in: sessions, now: date(day: 11), calendar: calendar)
        XCTAssertEqual(lastSquat.map(\.weightKg), [80], "The gym's prefill still comes from the gym")
        XCTAssertEqual(WorkoutProgression.lastSets(for: plankName, in: sessions, now: date(day: 11), calendar: calendar), [])
        XCTAssertEqual(try liveSets().filter { $0.exerciseName == "Squat at home" }.count, 4)
    }

    /// Fix 1: home sets never join a session with weighted (gym) sets.
    func testHomeSetsStayOutOfATodaysGymSession() throws {
        let gymSession = WorkoutSession(date: date(day: 10), splitDay: .upperA)
        context.insert(gymSession)
        context.insert(SetLog(exerciseName: "Bench Press", weightKg: 60, reps: 8, setNumber: 1, session: gymSession))
        try context.save()

        store.logHomeWorkout([ParsedEntry(name: "Squats", sets: 1, reps: 12, isTimed: false).logged])
        store.logHomeWorkout([ParsedEntry(name: "Squats", sets: 1, reps: 12, isTimed: false).logged])

        let squats = try liveSets().filter { $0.exerciseName == "Squats" }
        XCTAssertEqual(squats.count, 2)
        XCTAssertTrue(squats.allSatisfy { $0.session?.id != gymSession.id && $0.session?.splitDay == .rest })
        XCTAssertEqual(Set(squats.compactMap { $0.session?.id }).count, 1, "Both into the same home session")
    }

    func testHistoryShowsRepsOrSecondsAtHomeAndKgAtTheGym() throws {
        func line(_ name: String, _ weight: Double, _ reps: Int, timed: Bool = false) -> String {
            WorkoutProgression.formattedHistorySet(
                SetLog(exerciseName: name, weightKg: weight, reps: reps, setNumber: 1, session: nil), isTimed: timed
            )
        }
        XCTAssertEqual(line("Push-up", 0, 15), "15 reps")
        XCTAssertEqual(line("Plank hold", 0, 45, timed: true), "45 s")
        XCTAssertEqual(line("Bench Press", 60, 8), "60 kg × 8")

        insertHomeExercise("Plank hold", high: 60)
        store.logHomeWorkout([LoggedExercise(name: "Plank", reps: [30], isTimed: true)])
        XCTAssertEqual(store.timedHomeExerciseNames(), ["Plank hold", "Plank"], "PLAN-016's holds by name, new ones by repRangeHigh 0")

        store.logHomeWorkout([ParsedEntry(name: "Squats", sets: 1, reps: 12, isTimed: false).logged])
        let row = try XCTUnwrap(store.fetchHistory(filter: .gym).first)
        XCTAssertTrue(row.detail.hasSuffix("Plank · 30 s, Squats · 12 reps"), row.detail)
        XCTAssertFalse(row.detail.contains("kg"), row.detail)
        XCTAssertFalse(row.detail.contains("Rest"), "A home log has no split")
    }

    /// Gym history and its weight hint survive a home log, and home sets never carry weight.
    func testGymHistorySurvivesAHomeLog() throws {
        try SeedData.seedIfNeeded(context: context)
        let gymSession = WorkoutSession(date: date(day: 9), splitDay: .lowerA)
        context.insert(gymSession)
        for number in 1...3 {
            let set = SetLog(exerciseName: "Squat", weightKg: 80, reps: 10, setNumber: number, session: gymSession)
            context.insert(set)
            gymSession.setLogs.append(set)
        }
        try context.save()
        let squat = try XCTUnwrap(try context.fetch(FetchDescriptor<Exercise>()).first { $0.place == .gym && $0.name == "Squat" })

        store.logHomeWorkout([ParsedEntry(name: "Squats", sets: 3, reps: 20, isTimed: false).logged])

        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let last = WorkoutProgression.lastSets(for: "Squat", in: sessions, now: date(day: 10), calendar: calendar)
        XCTAssertEqual(last.map(\.weightKg), [80, 80, 80])
        XCTAssertTrue(WorkoutProgression.isReadyToIncreaseWeight(exercise: squat, lastSets: last))
        XCTAssertEqual(try liveSets().filter { $0.exerciseName == "Squats" }.map(\.weightKg), [0, 0, 0])
    }

    func testAFreshInstallSeedsNoHomeExercises() throws {
        try SeedData.seedIfNeeded(context: context)
        XCTAssertEqual(try homeExercises(), [])
        XCTAssertFalse(try context.fetch(FetchDescriptor<Exercise>()).isEmpty, "The gym catalog is still seeded")
    }

    // MARK: - Helpers

    @discardableResult
    private func storeOn(day: Int) -> LocalSwiftDataStore {
        LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: date(day: day), calendar: calendar))
    }

    private func insertProfile(place: TrainingPlace) {
        let profile = UserProfile(currentMode: .normal)
        profile.trainingPlace = place
        context.insert(profile)
        try? context.save()
    }

    /// A PLAN-016 seeded row: home, on a split, with a rep range (holds had one too).
    private func insertHomeExercise(_ name: String, high: Int = 15) {
        let exercise = Exercise(name: name, splitDay: .upperA, targetSetCount: 3, repRangeLow: 8, repRangeHigh: high, orderIndex: 0)
        exercise.place = .home
        context.insert(exercise)
        try? context.save()
    }

    private func homeExercises() throws -> [Exercise] {
        try context.fetch(FetchDescriptor<Exercise>()).filter { $0.place == .home && !$0.isDeleted }
    }

    private func liveSets() throws -> [SetLog] {
        try context.fetch(FetchDescriptor<SetLog>()).filter { !$0.isDeleted }
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    private func date(day: Int) -> Date {
        calendar.date(from: DateComponents(calendar: calendar, year: 2026, month: 9, day: day, hour: 18))!
    }
}
