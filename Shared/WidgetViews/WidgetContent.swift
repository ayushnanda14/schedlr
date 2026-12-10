import Foundation

/// The words and numbers the widgets show, from the snapshot alone (PLAN-018 step 12, ADR-002).
/// Kept out of the views so it can be tested. Times use the phone's 12/24-hour setting.
struct WidgetContent: Equatable {
    /// The lead line: a block's title, the status, or the empty or Away line.
    var title: String
    /// "until 11:30" for a block, "since 10:15" for a status.
    var detail: String?
    /// How far through the block, 0...1, when it has a start and an end.
    var progress: Double?
    var next: WidgetSnapshot.Item?
    var isAway: Bool
    /// Nothing to do now, or Away: the lead line is set quieter.
    var isQuiet = false

    static let nothingNow = "Nothing planned right now"
    static let away = "Away mode"
    static let noGoals = "No goals this week"

    init(_ snapshot: WidgetSnapshot?, at date: Date, calendar: Calendar = .current) {
        // From an earlier day: the empty state, since its status and Away may be stale.
        let snapshot = snapshot?.isCurrent(at: date, calendar: calendar) == true ? snapshot : nil
        isAway = snapshot?.isAway ?? false
        let shown = snapshot?.display(at: date, calendar: calendar)
        next = isAway ? nil : shown?.next
        if isAway {
            title = Self.away
            isQuiet = true
        } else if let now = shown?.now {
            title = now.title
            detail = now.endAt.map { "until \(Self.time($0))" }
            if let start = now.startAt, let end = now.endAt, end > start {
                progress = min(max(date.timeIntervalSince(start) / end.timeIntervalSince(start), 0), 1)
            }
        } else if let status = snapshot?.status {
            title = status.title
            detail = "since \(Self.time(status.since))"
        } else {
            title = Self.nothingNow
            isQuiet = true
        }
    }

    /// The whole Now line, for the inline lock-screen widget: "Gym until 19:00", "Cleaning since 10:15".
    var line: String { [title, detail].compactMap { $0 }.joined(separator: " ") }

    /// "Next 12:00 · Lunch".
    var nextLine: String? {
        guard let next else { return nil }
        return next.startAt.map { "Next \(Self.time($0)) · \(next.title)" } ?? "Next · \(next.title)"
    }

    static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// Sessions done and planned across this week's goals, or nil with no goals.
    static func goalTotals(_ snapshot: WidgetSnapshot?, at date: Date, calendar: Calendar = .current) -> (done: Int, target: Int)? {
        guard let goals = snapshot?.goals(at: date, calendar: calendar), !goals.isEmpty else { return nil }
        return (goals.reduce(0) { $0 + $1.done }, goals.reduce(0) { $0 + $1.target })
    }
}
