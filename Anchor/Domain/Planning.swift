import Foundation

enum ProposalStatus: String, Equatable {
    case pending
    case accepted
    case dismissed
    case undone
}

enum PlanChangeKind: String, Equatable {
    case moved
    case deferred
    /// No free slot today or tomorrow; listed so you can decide (PLAN-005).
    case unfit
}

/// What the planner may use. The plannable day runs from wake time to the start of wind-down
/// (PLAN-005); it replaced the fixed 6:00–23:00 day and the separate 22:00 quiet hours and 45-min
/// sleep buffer, which the wind-down now covers.
struct PlanningPolicy: Equatable, Sendable {
    var sleep: SleepPlan
    var buffer: BufferPolicy
    /// P3-E: a move shorter than this is not proposed; the item stays where it is.
    var minimumShiftMinutes: Int

    var gapMinutes: Int { buffer.minimumGapMinutes }

    static let `default` = PlanningPolicy()

    init(sleep: SleepPlan = .default, buffer: BufferPolicy = .default, minimumShiftMinutes: Int = 15) {
        self.sleep = sleep
        self.buffer = buffer
        self.minimumShiftMinutes = minimumShiftMinutes
    }
}

/// What already happened today, for the stability rules (P3-E).
struct PlanningHistory: Equatable, Sendable {
    /// When each block was last moved by an accepted proposal today.
    var movedAt: [UUID: Date] = [:]
    /// When the sleep schedule last changed; tonight's sleep counts as a new trigger after it.
    var sleepChangedAt: Date?

    static let none = PlanningHistory()
}

struct BufferPolicy: Equatable, Sendable {
    var minimumGapMinutes: Int

    static let `default` = BufferPolicy(minimumGapMinutes: 15)
}

enum SchedulePressureState: String, Equatable {
    case feasible
    case tight
    case oversubscribed
}

struct SchedulePressure: Equatable, Sendable {
    var fixedMinutes: Int
    var lockedMinutes: Int
    var flexiblePlannedMinutes: Int
    var usableMinutes: Int
    var protectedBufferMinutes: Int
    var flexibleItemCount: Int
    var state: SchedulePressureState

    var summary: String? {
        switch state {
        case .feasible:
            return nil
        case .tight:
            return "Tonight is tight; there is little room left after buffers."
        case .oversubscribed:
            if flexibleItemCount == 1 {
                return "Tonight is tight; one flexible task does not fit."
            }
            return "Tonight is tight; \(flexibleItemCount) flexible tasks do not fit."
        }
    }
}

enum DayExceptionKind: String, Codable, CaseIterable, Identifiable {
    case workRanLate
    case travel
    case matchEvent
    case social
    case unavailable
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .workRanLate: return "Work ran late"
        case .travel: return "Travel"
        case .matchEvent: return "Match / event"
        case .social: return "Social plan"
        case .unavailable: return "Unavailable"
        case .custom: return "Custom"
        }
    }

    var suggestedMode: AppMode? {
        switch self {
        case .travel, .unavailable: return .away
        default: return nil
        }
    }
}

enum DayExceptionEffect: String, Codable {
    case occupiesTime
}

struct DayExceptionPreset: Identifiable, Equatable {
    var id: String { kind.rawValue }
    var kind: DayExceptionKind
    var durationMinutes: Int
    var startHour: Int?

    static let all: [DayExceptionPreset] = [
        DayExceptionPreset(kind: .workRanLate, durationMinutes: 90, startHour: nil),
        DayExceptionPreset(kind: .travel, durationMinutes: 180, startHour: nil),
        DayExceptionPreset(kind: .matchEvent, durationMinutes: 150, startHour: 23),
        DayExceptionPreset(kind: .social, durationMinutes: 120, startHour: 19),
        DayExceptionPreset(kind: .unavailable, durationMinutes: 60, startHour: nil),
        DayExceptionPreset(kind: .custom, durationMinutes: 60, startHour: nil)
    ]
}

struct DayExceptionDraft: Equatable {
    var title: String
    var kind: DayExceptionKind
    var startAt: Date
    var endAt: Date
    var temporaryMode: AppMode?
}

struct PlanningBlock: Identifiable, Equatable, Sendable {
    var id: UUID
    var title: String
    var startAt: Date
    var endAt: Date
    var isLocked: Bool
    var kind: TimeBlockKind
    var priority: PlanTaskPriority
    /// When this block (or the exception or constraint behind it) last changed. A move is only
    /// repeated for a trigger that changed after it (P3-E).
    var changedAt: Date? = nil
    /// The task's deadline, if any. Moves never end after it.
    var deadline: Date? = nil

    var isImmovable: Bool { isLocked || kind == .commitment }
    var duration: TimeInterval { endAt.timeIntervalSince(startAt) }
}

struct PlanChange: Identifiable, Equatable, Sendable {
    var id: UUID
    var title: String
    var kind: PlanChangeKind
    var beforeStartAt: Date
    var beforeEndAt: Date
    var afterStartAt: Date?
    var afterEndAt: Date?
    var deadline: Date? = nil

    /// A move to an earlier time, e.g. out of tonight's sleep window.
    var isEarlier: Bool { afterStartAt.map { $0 < beforeStartAt } ?? false }
}

struct PlanProposal: Identifiable, Equatable, Sendable {
    var id: UUID
    var status: ProposalStatus
    var reason: String
    var triggerTitle: String?
    /// Moves and deferrals that Accept applies.
    var changes: [PlanChange]
    /// Items with no free slot today or tomorrow. Accept leaves them where they are.
    var unfit: [PlanChange] = []
}

enum ExplanationFormatter {
    static func reason(triggerTitle: String?, changes: [PlanChange], unfit: [PlanChange]) -> String {
        let base = changes.isEmpty ? nil : reason(triggerTitle: triggerTitle, changes: changes)
        guard !unfit.isEmpty else { return base ?? "The remaining day is tight." }
        let doesNotFit: String
        if unfit.count == 1 {
            doesNotFit = unfit[0].deadline == nil
                ? "\(unfit[0].title) doesn't fit today or tomorrow."
                : "\(unfit[0].title) no longer fits before its deadline."
        } else {
            doesNotFit = "\(unfit.count) items don't fit today or tomorrow."
        }
        guard let base else { return doesNotFit }
        return "\(base) \(doesNotFit)"
    }

    static func reason(triggerTitle: String?, changes: [PlanChange]) -> String {
        let moved = changes.filter { $0.kind == .moved }.map(\.title)
        let deferred = changes.filter { $0.kind == .deferred }.map(\.title)
        if let triggerTitle, !moved.isEmpty, deferred.isEmpty {
            let direction = changes.allSatisfy(\.isEarlier) ? "earlier" : "later"
            if moved.count == 1 {
                return "This overlaps \(triggerTitle). I can move \(moved[0]) \(direction) today."
            }
            return "This overlaps \(triggerTitle). I can move \(moved.count) flexible items \(direction) today."
        }
        if !deferred.isEmpty, moved.isEmpty {
            if deferred.count == 1 {
                return "Tonight is tight. I can move \(deferred[0]) to tomorrow."
            }
            return "Tonight is tight. I can move \(deferred.count) flexible items to tomorrow."
        }
        if !changes.isEmpty {
            return "The remaining day is tight. I can move flexible items and leave fixed commitments in place."
        }
        return "The remaining day is tight."
    }
}
