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
    private let calendar = GoalDomainTests.mondayFirst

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

        XCTAssertEqual(snapshot.display(at: at(9, 30), calendar: calendar).now, standup, "During")
        XCTAssertEqual(snapshot.display(at: at(9, 30), calendar: calendar).next, lunch)
        XCTAssertNil(snapshot.display(at: at(10), calendar: calendar).now, "After current, before next")
        XCTAssertEqual(snapshot.display(at: at(10), calendar: calendar).next, lunch)
        XCTAssertEqual(snapshot.display(at: at(12), calendar: calendar).now, lunch, "Next has started")
        XCTAssertNil(snapshot.display(at: at(12), calendar: calendar).next)
        XCTAssertNil(snapshot.display(at: at(13), calendar: calendar).now, "Everything has ended")
        XCTAssertNil(snapshot.display(at: at(13), calendar: calendar).next)
    }

    func testDisplayBeforeTheFirstItemAndWithNoItems() {
        let lunch = WidgetSnapshot.Item(title: "Lunch", startAt: at(12), endAt: at(13))
        let before = WidgetSnapshot(generatedAt: at(8), next: lunch)
        XCTAssertNil(before.display(at: at(8), calendar: calendar).now)
        XCTAssertEqual(before.display(at: at(8), calendar: calendar).next, lunch)

        let open = WidgetSnapshot(generatedAt: at(8), current: .init(title: "Task", startAt: nil, endAt: nil))
        XCTAssertEqual(open.display(at: at(23), calendar: calendar).now?.title, "Task", "No end: stays")

        let empty = WidgetSnapshot(generatedAt: at(8))
        XCTAssertNil(empty.display(at: at(8), calendar: calendar).now)
        XCTAssertNil(empty.display(at: at(8), calendar: calendar).next)
    }

    func testDisplayShowsNothingOnALaterDay() {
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

    // MARK: - Timeline (step 12b)

    private var midnight: Date { calendar.date(byAdding: .day, value: 1, to: at(0))! }

    func testATimelineInProgressStepsEvery15MinutesToTheBlocksEnd() {
        let snapshot = WidgetSnapshot(
            generatedAt: at(10),
            current: .init(title: "Deep work", startAt: at(10), endAt: at(11)),
            next: .init(title: "Lunch", startAt: at(12), endAt: nil)
        )
        XCTAssertEqual(
            WidgetSnapshot.timelineDates(for: snapshot, from: at(10, 10), calendar: calendar),
            [at(10, 10), at(10, 25), at(10, 40), at(10, 55), at(11), at(12), midnight]
        )
    }

    func testATimelineWithNothingInProgressIsTheChangesAndMidnight() {
        let snapshot = WidgetSnapshot(
            generatedAt: at(9),
            next: .init(title: "Lunch", startAt: at(12), endAt: nil),
            status: .init(title: "Cleaning", since: at(8))
        )
        XCTAssertEqual(WidgetSnapshot.timelineDates(for: snapshot, from: at(9), calendar: calendar), [at(9), at(12), midnight])
        XCTAssertEqual(WidgetSnapshot.timelineDates(for: nil, from: at(9), calendar: calendar), [at(9), midnight])
        // Away: no progress bar, so no steps.
        var away = WidgetSnapshot(generatedAt: at(10), isAway: true)
        away.current = .init(title: "Deep work", startAt: at(10), endAt: at(11))
        XCTAssertEqual(WidgetSnapshot.timelineDates(for: away, from: at(10), calendar: calendar), [at(10), at(11), midnight])
    }

    func testATimelineHasAtMost8Entries() {
        let snapshot = WidgetSnapshot(generatedAt: at(9), current: .init(title: "Offsite", startAt: at(9), endAt: at(17)))
        let dates = WidgetSnapshot.timelineDates(for: snapshot, from: at(9), calendar: calendar)
        XCTAssertEqual(dates.count, 8)
        XCTAssertEqual(dates.first, at(9))
        XCTAssertEqual(dates[6], at(10, 30), "Every 15 minutes; the widget reloads at the last step")
        XCTAssertEqual(dates.last, midnight, "Midnight always stays, so the day clears")
    }

    func testGoalsAreShownOnlyInTheSnapshotsWeek() {
        let snapshot = WidgetSnapshot(generatedAt: at(10), goals: [.init(title: "Read", done: 1, target: 3)])
        let sunday = calendar.date(byAdding: .day, value: 6, to: at(23, 59))!
        let nextMonday = calendar.date(byAdding: .day, value: 7, to: at(0))!
        XCTAssertEqual(snapshot.goals(at: sunday, calendar: calendar).count, 1)
        XCTAssertEqual(snapshot.goals(at: nextMonday, calendar: calendar), [], "Last week's counts are not shown")
        XCTAssertNil(WidgetContent.goalTotals(snapshot, at: nextMonday, calendar: calendar))
        XCTAssertEqual(WidgetContent.goalTotals(snapshot, at: at(10), calendar: calendar)?.done, 1)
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

    func testWriterRewritesUnchangedContentOnALaterDay() throws {
        context.insert(UserProfile())
        var reloads = 0
        let tuesday = calendar.date(byAdding: .day, value: 1, to: at(9))!

        WidgetSnapshotWriter.write(store: store(at(9)), to: fileURL) { reloads += 1 }
        WidgetSnapshotWriter.write(store: store(tuesday), to: fileURL) { reloads += 1 }
        XCTAssertEqual(reloads, 2, "Same content, new day: generatedAt must move")
        XCTAssertEqual(WidgetSnapshot.read(from: fileURL)?.generatedAt, tuesday)
    }

    // MARK: - Later (PLAN-019 task 4)

    func testLaterRoundTripsAndAnOldFileWithoutItDecodes() throws {
        let snapshot = WidgetSnapshot(generatedAt: at(9), later: [.init(title: "DSA", startAt: at(14), endAt: at(15))])
        try snapshot.write(to: fileURL)
        XCTAssertEqual(WidgetSnapshot.read(from: fileURL)?.later, snapshot.later)

        let old = #"{"generatedAt":"2026-09-07T09:00:00Z","goals":[],"isAway":false,"version":1}"#
        try Data(old.utf8).write(to: fileURL)
        let read = try XCTUnwrap(WidgetSnapshot.read(from: fileURL))
        XCTAssertNil(read.later)
    }

    func testLaterChangesCountAsNewContent() {
        let a = WidgetSnapshot(generatedAt: at(9))
        var b = a
        b.later = [.init(title: "DSA", startAt: at(14), endAt: nil)]
        XCTAssertFalse(a.hasSameContent(as: b))
    }

    func testTheTimelineIncludesLaterStartsAndEndsBeforeMidnight() {
        let snapshot = WidgetSnapshot(
            generatedAt: at(9),
            later: [.init(title: "DSA", startAt: at(14), endAt: at(15)), .init(title: "Gym", startAt: at(19), endAt: nil)]
        )
        XCTAssertEqual(
            WidgetSnapshot.timelineDates(for: snapshot, from: at(9), calendar: calendar),
            [at(9), at(14), at(15), at(19), midnight]
        )
    }

    func testTheWriterFillsLaterAfterNextInOrderUpToFive() throws {
        context.insert(UserProfile())
        try block("Standup", from: at(9), to: at(10))
        try block("Lunch", from: at(12), to: at(13))
        for hour in 14...20 { try block("Item \(hour)", from: at(hour), to: at(hour, 30)) }
        // Tomorrow: not today's.
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: at(9))!
        try block("Tomorrow", from: tomorrow, to: tomorrow.addingTimeInterval(1800))

        let snapshot = WidgetSnapshotWriter.snapshot(store: store(at(9, 30)))
        XCTAssertEqual(snapshot.current?.title, "Standup")
        XCTAssertEqual(snapshot.next?.title, "Lunch")
        XCTAssertEqual(snapshot.later?.map(\.title), ["Item 14", "Item 15", "Item 16", "Item 17", "Item 18"])

        let evening = WidgetSnapshotWriter.snapshot(store: store(at(18, 45)))
        XCTAssertEqual(evening.later?.map(\.title), ["Item 20"], "Ended items are dropped; tomorrow is not included")
    }

    func testDayAdvancesBetweenEntries() {
        let a = WidgetSnapshot.Item(title: "A", startAt: at(9), endAt: at(10))
        let b = WidgetSnapshot.Item(title: "B", startAt: at(10), endAt: at(11))
        let c = WidgetSnapshot.Item(title: "C", startAt: at(11), endAt: at(12))
        let d = WidgetSnapshot.Item(title: "D", startAt: at(14), endAt: at(15))
        let snapshot = WidgetSnapshot(generatedAt: at(9), current: a, next: b, later: [c, d])

        var day = snapshot.day(at: at(9, 30), calendar: calendar)
        XCTAssertEqual([day.now, day.next], [a, b])
        XCTAssertEqual(day.later, [c, d])
        day = snapshot.day(at: at(10), calendar: calendar)
        XCTAssertEqual([day.now, day.next], [b, c], "Back to back: later[0] becomes Next")
        XCTAssertEqual(day.later, [d])
        day = snapshot.day(at: at(12, 30), calendar: calendar)
        XCTAssertNil(day.now, "A gap: free")
        XCTAssertEqual(day.next, d)
        XCTAssertEqual(day.later, [])
        day = snapshot.day(at: at(15), calendar: calendar)
        XCTAssertNil(day.now)
        XCTAssertNil(day.next)
        XCTAssertEqual(day.later, [], "All ended")
        XCTAssertNil(snapshot.day(at: at(9).addingTimeInterval(86_400), calendar: calendar).now, "Another day")
    }

    func testAwayModeHasNoLater() throws {
        context.insert(UserProfile(currentMode: .away))
        try block("Standup", from: at(9), to: at(10))
        try block("Lunch", from: at(12), to: at(13))
        XCTAssertNil(WidgetSnapshotWriter.snapshot(store: store(at(8))).later)
    }

    // MARK: - Helpers

    private func store(_ now: Date) -> LocalSwiftDataStore {
        LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: now, calendar: calendar))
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
