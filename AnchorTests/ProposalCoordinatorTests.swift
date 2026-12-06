import Foundation
import SwiftData
import XCTest
@testable import Anchor

@MainActor
final class ProposalCoordinatorTests: XCTestCase {
    private var container: ModelContainer!
    private var store: LocalSwiftDataStore!
    private var clock: FixedAnchorClock!
    private var capture: CaptureCoordinator!
    private var proposals: ProposalCoordinator!

    override func setUpWithError() throws {
        clock = FixedAnchorClock(
            now: date(year: 2026, month: 9, day: 10, hour: 9, minute: 0),
            calendar: calendar
        )
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        store = LocalSwiftDataStore(context: container.mainContext, clock: clock)
        capture = CaptureCoordinator(repository: store, clock: clock)
        proposals = ProposalCoordinator(repository: store, clock: clock)
    }

    func testApplyMovesFlexibleTaskThenUndoRestoresIt() throws {
        _ = try capture.confirm(parsed("Dentist today 2pm 60 min"))
        var laundry = parsed("Laundry today 2:30pm 30 min")
        laundry.intent = .flexibleTask
        _ = try capture.confirm(laundry)

        let proposal = try XCTUnwrap(proposals.makeProposal(now: clock.now))
        XCTAssertEqual(proposal.changes.first?.title, "Laundry")

        let applied = try proposals.apply(proposal)
        let movedStart = date(year: 2026, month: 9, day: 10, hour: 15, minute: 15)
        let moved = store.fetchTimeBlocks(overlapping: DateInterval(
            start: movedStart,
            end: date(year: 2026, month: 9, day: 10, hour: 15, minute: 45)
        ))
        XCTAssertEqual(moved.first?.provenance, .acceptedProposal)

        _ = try proposals.undo(applied)
        let restored = store.timeBlock(id: proposal.changes[0].id)
        XCTAssertEqual(restored?.startAt, date(year: 2026, month: 9, day: 10, hour: 14, minute: 30))
        XCTAssertEqual(restored?.provenance, .manual)
    }

    // MARK: - Sleep window (PLAN-005 step 3)

    func testStoredSleepScheduleSetsTheEveningLimit() throws {
        let read = try task("Read", hour: 22, minutes: 30)
        let sleep = SeedData.ensureSleepSchedule(in: container.mainContext)
        sleep.bedtimeHour = 23
        sleep.bedtimeMinute = 30
        try container.mainContext.save()
        XCTAssertNil(
            ProposalCoordinator(repository: store, clock: clock).makeProposal(now: clock.now),
            "Wind-down starts at 22:45, after Read ends"
        )

        sleep.bedtimeHour = 22
        sleep.bedtimeMinute = 30
        try container.mainContext.save()
        let proposal = try XCTUnwrap(ProposalCoordinator(repository: store, clock: clock).makeProposal(now: clock.now))
        XCTAssertEqual(proposal.changes.first?.id, read.id, "Wind-down now starts at 21:45")
        XCTAssertEqual(proposal.triggerTitle, "Sleep")
        XCTAssertLessThanOrEqual(try XCTUnwrap(proposal.changes.first?.afterEndAt), date(year: 2026, month: 9, day: 10, hour: 21, minute: 45))
    }

    func testDeferredItemAvoidsTomorrowsStoredCommitment() throws {
        let sleep = SeedData.ensureSleepSchedule(in: container.mainContext)
        sleep.bedtimeHour = 23
        sleep.bedtimeMinute = 30
        try container.mainContext.save()
        try commitment(day: 10, from: 9, to: 22)
        try commitment(day: 11, from: 7, to: 8)
        let laundry = try task("Laundry", hour: 12, minutes: 60)

        let proposal = try XCTUnwrap(ProposalCoordinator(repository: store, clock: clock).makeProposal(now: clock.now))

        let change = try XCTUnwrap(proposal.changes.first { $0.id == laundry.id })
        XCTAssertEqual(change.kind, .deferred)
        // Tomorrow's 07:00–08:00 commitment plus its 15 min gap.
        XCTAssertEqual(change.afterStartAt, date(year: 2026, month: 9, day: 11, hour: 8, minute: 15))
    }

    @discardableResult
    private func task(_ title: String, hour: Int, minutes: Int) throws -> TimeBlock {
        let task = try store.createPlanTask(PlanTaskDraft(title: title, estimatedDurationMinutes: minutes))
        let start = date(year: 2026, month: 9, day: 10, hour: hour, minute: 0)
        return try store.createTimeBlock(TimeBlockDraft(
            startAt: start,
            endAt: start.addingTimeInterval(TimeInterval(minutes * 60)),
            kind: .task,
            planTaskID: task.id
        ))
    }

    private func commitment(day: Int, from startHour: Int, to endHour: Int) throws {
        let activity = try store.createActivity(ActivityDraft(title: "Commitment \(day)"))
        try store.createTimeBlock(TimeBlockDraft(
            startAt: date(year: 2026, month: 9, day: day, hour: startHour, minute: 0),
            endAt: date(year: 2026, month: 9, day: day, hour: endHour, minute: 0),
            kind: .commitment,
            activityID: activity.id,
            isLocked: true
        ))
    }

    private func parsed(_ text: String) -> CaptureDraft {
        let interpreter = CaptureInterpreter(calendar: calendar)
        guard case .parsed(let draft) = interpreter.interpret(text, now: clock.now) else {
            fatalError("Expected parsed draft for \(text)")
        }
        return draft
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    private func date(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        calendar.date(from: DateComponents(
            calendar: calendar,
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        ))!
    }
}
