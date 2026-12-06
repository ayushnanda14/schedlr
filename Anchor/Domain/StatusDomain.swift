import Foundation

/// The statuses the user can report from Now (PLAN-005 P3-C).
enum StatusKind: String, Codable, CaseIterable, Identifiable, Equatable, Sendable {
    case working
    case meeting
    case studying
    case exercising
    case onBreak
    case travelling
    case runningLate
    case unavailable
    case custom
    /// "Going to bed" (PLAN-010). Not offered in the status sheet; set from Today or the bedtime
    /// reminder, and ended at the usual wake.
    case asleep

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .working: return "Working"
        case .meeting: return "In a meeting"
        case .studying: return "Studying"
        case .exercising: return "Exercising"
        case .onBreak: return "On a break"
        case .travelling: return "Travelling"
        case .runningLate: return "Running late"
        case .unavailable: return "Unavailable"
        case .custom: return "Something else"
        case .asleep: return "In bed"
        }
    }

    /// Statuses that make the user busy until their estimated end, so the planner works around them.
    /// Running late counts too: the time until you get there is taken, so the next item is
    /// proposed later (P3-C "shifts the next item", still a proposal under P3-B). A break doesn't;
    /// it pauses the current block instead.
    var occupiesTime: Bool {
        switch self {
        case .working, .meeting, .studying, .exercising, .travelling, .unavailable, .custom, .runningLate: return true
        case .onBreak, .asleep: return false
        }
    }

    /// Statuses that describe doing the item in Now rather than replacing it. Set against that
    /// item, it stays where it is; statuses that replace it (a meeting, travelling, running late,
    /// something else) may still propose moving it. Decided by you on 2026-12-06 (PLAN-005).
    var continuesCurrentItem: Bool {
        switch self {
        case .working, .studying, .exercising: return true
        case .meeting, .onBreak, .travelling, .runningLate, .unavailable, .custom, .asleep: return false
        }
    }
}

/// TD-018 (your choice, 2026-12-07): an open status left running past both its estimate and that
/// night's usual wind-down ends on its own, so a forgotten "Working" can't keep pushing bedtime later.
enum ForgottenStatus {
    /// When to end the status, or `nil` to leave it open. A status started before the usual
    /// wind-down of its night ends at the later of its estimate and that wind-down, once that time
    /// has passed. A status started after wind-down is deliberate late activity: it's left to the
    /// "Still going?" check-in. Statuses that don't occupy time, or have no estimate, are left alone.
    static func endAt(
        startedAt: Date,
        expectedEndAt: Date?,
        occupiesTime: Bool,
        usualWindDownStart: Date,
        now: Date
    ) -> Date? {
        guard occupiesTime, let expectedEndAt, startedAt < usualWindDownStart else { return nil }
        let end = max(expectedEndAt, usualWindDownStart)
        return end <= now ? end : nil
    }
}

/// How a logged bedtime compares with the usual one (PLAN-010), for History.
enum BedtimeLog {
    /// "On time", or how much earlier or later than the usual bedtime, to the minute; within
    /// five minutes counts as on time.
    static func comparison(wentToBed: Date, usualBedtime: Date) -> String {
        let minutes = Int((wentToBed.timeIntervalSince(usualBedtime) / 60).rounded())
        if abs(minutes) <= 5 { return "On time" }
        let amount = DurationFormatting.string(abs(minutes))
        return minutes > 0 ? "\(amount) later than usual" : "\(amount) earlier than usual"
    }
}
