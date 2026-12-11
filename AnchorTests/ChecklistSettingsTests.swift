import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// PLAN-019 task 5: the checklist you control (P19-C).
@MainActor
final class ChecklistSettingsTests: XCTestCase {
    private var container: ModelContainer!
    private var store: LocalSwiftDataStore!
    private var clock: FixedAnchorClock!

    override func setUpWithError() throws {
        clock = FixedAnchorClock(now: date(day: 10, hour: 9), calendar: calendar)
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        store = LocalSwiftDataStore(context: container.mainContext, clock: clock)
    }

    // MARK: - On and off

    func testInactiveItemLeavesTodayAndReactivatingRestoresIt() throws {
        let skincare = insertItem("AM skincare", .skincareAM)
        let protein = insertItem("Hit protein target", .nutrition)

        store.setChecklistItem(skincare, active: false)
        XCTAssertEqual(store.fetchChecklistItems(mode: .normal).map(\.title), ["Hit protein target"])
        XCTAssertEqual(DailyChecklistItem.today([skincare, protein], mode: .normal).map(\.title), ["Hit protein target"])

        store.setChecklistItem(skincare, active: true)
        XCTAssertEqual(Set(store.fetchChecklistItems(mode: .normal).map(\.title)), ["AM skincare", "Hit protein target"])
    }

    func testInactiveItemLeavesStreaksAndKeepsItsHistory() throws {
        let skincare = insertItem("AM skincare", .skincareAM)
        let protein = insertItem("Hit protein target", .nutrition)
        let events = (7...9).map {
            ChecklistCompletionEvent(checklistItemID: skincare.id, completedAt: date(day: $0, hour: 9),
                                     modeAtCompletion: .normal, idempotencyKey: "skincare-\($0)")
        }
        events.forEach(container.mainContext.insert)
        StreakMath.recompute(item: skincare, events: events, calendar: calendar)
        store.logChecklistCompletion(itemID: protein.id, mode: .normal)

        store.setChecklistItem(skincare, active: false)
        let glance = TodayGlance(items: DailyChecklistItem.today([skincare, protein], mode: .normal).map {
            .init(title: $0.title, isDone: $0.isCompletedToday(now: clock.now, calendar: calendar), streakDays: $0.streakCount)
        })
        XCTAssertEqual(glance.total, 1)
        XCTAssertEqual(glance.bestStreak?.title, "Hit protein target")

        XCTAssertEqual(store.fetchHistory(filter: .all).filter { $0.title == "AM skincare" }.count, 3, "History stays")

        store.setChecklistItem(skincare, active: true)
        XCTAssertEqual(skincare.streakCount, 3, "Turning it back on brings its streak back")
    }

    // MARK: - Your own items

    func testAddedItemIsYourOwnInNormalAndLivingAlone() throws {
        let item = try XCTUnwrap(store.addChecklistItem(title: "  Vitamins  "))
        XCTAssertEqual(item.title, "Vitamins")
        XCTAssertEqual(item.category, .custom)
        XCTAssertEqual(item.applicableModes, [.normal, .livingAlone])
        XCTAssertTrue(item.isActive)
        XCTAssertNil(store.addChecklistItem(title: "   "), "A blank name adds nothing")
        XCTAssertEqual(TodayGrouping.bucket(for: item, lateNight: false), .day)
    }

    func testRenameTrimsAndIgnoresABlankName() throws {
        let item = insertItem("Posture routine", .posture)
        store.renameChecklistItem(item, to: " Stretch ")
        XCTAssertEqual(item.title, "Stretch")
        store.renameChecklistItem(item, to: "  ")
        XCTAssertEqual(item.title, "Stretch")
    }

    func testDeletingYourOwnItemIsSoftAndKeepsItsHistory() throws {
        let item = try XCTUnwrap(store.addChecklistItem(title: "Floss"))
        store.logChecklistCompletion(itemID: item.id, mode: .normal)

        XCTAssertTrue(store.deleteChecklistItem(item))
        XCTAssertTrue(item.isSoftDeleted)
        XCTAssertTrue(store.fetchChecklistItems(mode: .normal).isEmpty)
        let events = try container.mainContext.fetch(FetchDescriptor<ChecklistCompletionEvent>())
        XCTAssertEqual(events.filter { $0.checklistItemID == item.id && $0.syncStatus != .pendingDelete }.count, 1)
        XCTAssertEqual(store.fetchHistory(filter: .all).filter { $0.title == "Floss" }.count, 1)
    }

    func testSeededItemCannotBeDeleted() throws {
        let item = insertItem("AM skincare", .skincareAM)
        XCTAssertFalse(store.deleteChecklistItem(item))
        XCTAssertFalse(item.isSoftDeleted)
    }

    // MARK: - Workout at home

    func testGymSessionReadsWorkoutOnlyAtHome() {
        let gym = DailyChecklistItem(title: "Gym session", category: .gym, applicableModes: [.normal])
        XCTAssertEqual(gym.displayTitle(trainingPlace: .home), "Workout")
        XCTAssertEqual(gym.displayTitle(trainingPlace: .gym), "Gym session")
        let snack = DailyChecklistItem(title: "Pre-workout snack", category: .gym, applicableModes: [.normal])
        XCTAssertEqual(snack.displayTitle(trainingPlace: .home), "Pre-workout snack")
        let renamed = DailyChecklistItem(title: "Lifting", category: .gym, applicableModes: [.normal])
        XCTAssertEqual(renamed.displayTitle(trainingPlace: .home), "Lifting", "A renamed one keeps its name")
    }

    func testLoggingASetAtHomeTicksTheWorkoutItem() throws {
        let gym = insertWorkoutSetup(place: .home)
        logOneSet()
        XCTAssertTrue(gym.isCompletedToday(now: clock.now, calendar: calendar))
    }

    func testLoggingASetAtTheGymLeavesTheItemAlone() throws {
        let gym = insertWorkoutSetup(place: .gym)
        logOneSet()
        XCTAssertFalse(gym.isCompletedToday(now: clock.now, calendar: calendar))
    }

    func testARenamedWorkoutItemStillTicksAndKeepsItsName() throws {
        let gym = insertWorkoutSetup(place: .home)
        store.renameChecklistItem(gym, to: "Lifting")
        XCTAssertTrue(gym.isWorkoutItem)
        XCTAssertFalse(gym.readsAsWorkoutAtHome)
        logOneSet()
        XCTAssertTrue(gym.isCompletedToday(now: clock.now, calendar: calendar))
    }

    func testThePreWorkoutSnackIsNeverTicked() throws {
        _ = insertWorkoutSetup(place: .home)
        let snack = insertItem("Pre-workout snack", .gym)
        XCTAssertFalse(snack.isWorkoutItem)
        logOneSet()
        XCTAssertFalse(snack.isCompletedToday(now: clock.now, calendar: calendar))
        XCTAssertEqual(TodayGrouping.bucket(for: snack, lateNight: false), .morning)
    }

    func testUntickingAfterALoggedWorkoutStaysUnticked() throws {
        let gym = insertWorkoutSetup(place: .home)
        logOneSet()
        store.toggleChecklistItem(itemID: gym.id, mode: .normal)
        XCTAssertFalse(gym.isCompletedToday(now: clock.now, calendar: calendar))

        logOneSet(setNumber: 2)
        XCTAssertFalse(gym.isCompletedToday(now: clock.now, calendar: calendar), "Your untick wins for today")
    }

    // MARK: - Helpers

    @discardableResult
    private func insertItem(_ title: String, _ category: TaskCategory) -> DailyChecklistItem {
        let item = DailyChecklistItem(title: title, category: category, applicableModes: [.normal, .livingAlone])
        container.mainContext.insert(item)
        try? container.mainContext.save()
        return item
    }

    private func insertWorkoutSetup(place: TrainingPlace) -> DailyChecklistItem {
        let profile = UserProfile(currentMode: .normal)
        profile.trainingPlace = place
        container.mainContext.insert(profile)
        return insertItem("Gym session", .gym)
    }

    private func logOneSet(setNumber: Int = 1) {
        let session = store.ensureWorkoutSession(splitDay: .upperA, notes: nil)
        store.logSet(session: session, exerciseName: "Squats", weightKg: 0, reps: 12, setNumber: setNumber)
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    private func date(day: Int, hour: Int) -> Date {
        calendar.date(from: DateComponents(calendar: calendar, year: 2026, month: 9, day: day, hour: hour))!
    }
}
