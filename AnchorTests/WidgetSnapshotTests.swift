import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// The widget snapshot file, its writer, and the store pin (PLAN-018 step 11, ADR-002).
/// Monday 7 September 2026, UTC, weeks starting Monday.
@MainActor
final class WidgetSnapshotTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var directory: URL!
    private var fileURL: URL { directory.appendingPathComponent(WidgetSnapshot.fileName) }

    override func setUpWithError() throws {
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Store pin

    func testTheStoreNeverUsesTheAppGroup() {
        let configuration = AnchorContainer.configuration(for: AnchorSchema.make(), inMemory: false)
        XCTAssertNil(configuration.groupAppContainerIdentifier)
        XCTAssertFalse(configuration.url.path.contains("AppGroup"), configuration.url.path)
    }

    // MARK: - File

    func testRoundTrip() throws {
        let snapshot = WidgetSnapshot(
            generatedAt: at(9, 30),
            current: .init(title: "Standup", startAt: at(9), endAt: at(10)),
            next: .init(title: "Lunch", startAt: at(12), endAt: nil),
            status: .init(title: "Working", since: at(9, 5)),
            goals: [.init(title: "Read", done: 1, target: 3)]
        )
        try snapshot.write(to: fileURL)
        XCTAssertEqual(WidgetSnapshot.read(from: fileURL), snapshot)
    }

    func testUnreadableFilesReadAsNil() throws {
        XCTAssertNil(WidgetSnapshot.read(from: nil))
        XCTAssertNil(WidgetSnapshot.read(from: fileURL), "Missing")

        try Data("not json".utf8).write(to: fileURL)
        XCTAssertNil(WidgetSnapshot.read(from: fileURL), "Garbage")

        var future = WidgetSnapshot(generatedAt: at(9))
        future.version = 2
        try future.write(to: fileURL)
        XCTAssertNil(WidgetSnapshot.read(from: fileURL), "Another version")
    }

    // MARK: - Display

    func testDisplayMovesNextUpWhenCurrentEndsAndNextStarts() {
        let standup = WidgetSnapshot.Item(title: "Standup", startAt: at(9), endAt: at(10))
        let lunch = WidgetSnapshot.Item(title: "Lunch", startAt: at(12), endAt: at(13))
        let snapshot = WidgetSnapshot(generatedAt: at(9, 30), current: standup, next: lunch)

        XCTAssertEqual(snapshot.display(at: at(9, 30), calendar: GoalDomainTests.mondayFirst).now, standup, "During")
        XCTAssertEqual(snapshot.display(at: at(9, 30), calendar: GoalDomainTests.mondayFirst).next, lunch)
        XCTAssertNil(snapshot.display(at: at(10), calendar: GoalDomainTests.mondayFirst).now, "After current, before next")
        XCTAssertEqual(snapshot.display(at: at(10), calendar: GoalDomainTests.mondayFirst).next, lunch)
        XCTAssertEqual(snapshot.display(at: at(12), calendar: GoalDomainTests.mondayFirst).now, lunch, "Next has started")
        XCTAssertNil(snapshot.display(at: at(12), calendar: GoalDomainTests.mondayFirst).next)
        XCTAssertNil(snapshot.display(at: at(13), calendar: GoalDomainTests.mondayFirst).now, "Everything has ended")
        XCTAssertNil(snapshot.display(at: at(13), calendar: GoalDomainTests.mondayFirst).next)
    }

    func testDisplayBeforeTheFirstItemAndWithNoItems() {
        let lunch = WidgetSnapshot.Item(title: "Lunch", startAt: at(12), endAt: at(13))
        let before = WidgetSnapshot(generatedAt: at(8), next: lunch)
        XCTAssertNil(before.display(at: at(8), calendar: GoalDomainTests.mondayFirst).now)
        XCTAssertEqual(before.display(at: at(8), calendar: GoalDomainTests.mondayFirst).next, lunch)

        let open = WidgetSnapshot(generatedAt: at(8), current: .init(title: "Task", startAt: nil, endAt: nil))
        XCTAssertEqual(open.display(at: at(23), calendar: GoalDomainTests.mondayFirst).now?.title, "Task", "No end: stays")

        let empty = WidgetSnapshot(generatedAt: at(8))
        XCTAssertNil(empty.display(at: at(8), calendar: GoalDomainTests.mondayFirst).now)
        XCTAssertNil(empty.display(at: at(8), calendar: GoalDomainTests.mondayFirst).next)
    }

    func testDisplayShowsNothingOnALaterDay() {
        let calendar = GoalDomainTests.mondayFirst
        let open = WidgetSnapshot(
            generatedAt: at(23),
            current: .init(title: "Reading", startAt: at(22, 30), endAt: nil),
            next: .init(title: "Gym", startAt: calendar.date(byAdding: .hour, value: 9, to: at(23)), endAt: nil)
        )
        XCTAssertEqual(open.display(at: at(23, 30), calendar: calendar).now?.title, "Reading")
        let nextDay = calendar.date(byAdding: .minute, value: 90, to: at(23))!
        XCTAssertNil(open.display(at: nextDay, calendar: calendar).now, "00:30 next day")
        XCTAssertNil(open.display(at: nextDay, calendar: calendar).next)
    }

    func testReloadDatesAreTheFutureChangesSortedAndUnique() {
        let snapshot = WidgetSnapshot(
            generatedAt: at(9, 30),
            current: .init(title: "Standup", startAt: at(9), endAt: at(10)),
            next: .init(title: "Review", startAt: at(10), endAt: at(11))
        )
        XCTAssertEqual(snapshot.reloadDates(after: at(9, 30)), [at(10), at(11)])
        XCTAssertEqual(snapshot.reloadDates(after: at(10, 30)), [at(11)])
        XCTAssertEqual(WidgetSnapshot(generatedAt: at(9)).reloadDates(after: at(9)), [])
    }

    // MARK: - Writer

    func testAwayModeHasNoItems() throws {
        context.insert(UserProfile(currentMode: .away))
        try block("Standup", from: at(9), to: at(10))

        let snapshot = WidgetSnapshotWriter.snapshot(store: store(at(9, 30)))
        XCTAssertTrue(snapshot.isAway)
        XCTAssertNil(snapshot.current)
        XCTAssertNil(snapshot.next)
        XCTAssertNil(snapshot.status)
    }

    func testANormalDayHasTodaysItemsStatusAndGoals() throws {
        context.insert(UserProfile())
        try block("Standup", from: at(9), to: at(10))
        try block("Lunch", from: at(12), to: at(13))
        let setup = store(at(7, 0))
        let goal = try setup.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 3, sessionMinutes: 60))
        let session = try setup.createTimeBlock(TimeBlockDraft(
            startAt: at(7, 0), endAt: at(8), kind: .task, activityID: goal.activityID, goalID: goal.id,
            goalSessionKind: goal.kind.defaultSessionKind
        ))
        let store = store(at(9, 30))
        _ = store.logActivityCompletion(item: TodayTimelineItem(
            id: session.id, title: "Read", detail: "", startAt: session.startAt, endAt: session.endAt,
            kind: .taskBlock, isLocked: false, timeBlockID: session.id, activityID: session.activityID
        ))
        store.startStatus(.working, expectedMinutes: 30)

        let snapshot = WidgetSnapshotWriter.snapshot(store: store)
        XCTAssertFalse(snapshot.isAway)
        XCTAssertEqual(snapshot.current?.title, "Standup")
        XCTAssertEqual(snapshot.current?.endAt, at(10))
        XCTAssertEqual(snapshot.next?.title, "Lunch")
        XCTAssertEqual(snapshot.status, .init(title: StatusKind.working.displayName, since: at(9, 30)))
        XCTAssertEqual(snapshot.goals, [.init(title: "Read", done: 1, target: 3)])
    }

    func testWriterSkipsRewriteAndReloadWhenNothingChanged() throws {
        context.insert(UserProfile())
        try block("Standup", from: at(9), to: at(10))
        var reloads = 0

        WidgetSnapshotWriter.write(store: store(at(9, 30)), to: fileURL) { reloads += 1 }
        WidgetSnapshotWriter.write(store: store(at(9, 45)), to: fileURL) { reloads += 1 }
        XCTAssertEqual(reloads, 1)
        XCTAssertEqual(WidgetSnapshot.read(from: fileURL)?.generatedAt, at(9, 30), "Not rewritten")

        WidgetSnapshotWriter.write(store: store(at(10, 30)), to: fileURL) { reloads += 1 }
        XCTAssertEqual(reloads, 2, "Standup ended")
        XCTAssertNil(WidgetSnapshot.read(from: fileURL)?.current)
    }

    // MARK: - Helpers

    private func store(_ now: Date) -> LocalSwiftDataStore {
        LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: now, calendar: GoalDomainTests.mondayFirst))
    }

    private func block(_ title: String, from start: Date, to end: Date) throws {
        let store = store(start)
        let activity = try store.createActivity(ActivityDraft(title: title))
        try store.createTimeBlock(TimeBlockDraft(startAt: start, endAt: end, kind: .commitment, activityID: activity.id))
    }

    /// Monday 7 September 2026.
    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        GoalDomainTests.mondayFirst.date(from: DateComponents(year: 2026, month: 9, day: 7, hour: hour, minute: minute))!
    }
}
