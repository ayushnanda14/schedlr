import Foundation

/// The kinds of goal (PLAN-006, P4-A). Interview preparation adds topics, revision and mock
/// interviews; the rest share the weekly target and milestones.
enum GoalKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case interviewPrep
    case fitness
    case learning
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .interviewPrep: return "Interview preparation"
        case .fitness: return "Fitness"
        case .learning: return "Learning and reading"
        case .other: return "Other"
        }
    }

    /// The kind of the goal's `Activity`: fitness sessions are exercise, so the gym reminder
    /// follows them like any exercise block.
    var activityKind: ActivityKind {
        self == .fitness ? .exercise : .personal
    }

    var usesTopics: Bool { self == .interviewPrep }

    /// The session kind a planned session gets when it has no topic.
    var defaultSessionKind: GoalSessionKind {
        switch self {
        case .interviewPrep, .learning: return .study
        case .fitness: return .workout
        case .other: return .practice
        }
    }
}

/// When in the day a goal's sessions are preferred (P4-B). Falls back to any free time.
enum GoalPreferredTime: String, Codable, CaseIterable, Identifiable, Sendable {
    case morning
    case afternoon
    case evening
    case any

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .morning: return "Morning"
        case .afternoon: return "Afternoon"
        case .evening: return "Evening"
        case .any: return "Any time"
        }
    }

    /// Hours of the day [start, end) for the preference; nil for any time.
    var hours: Range<Int>? {
        switch self {
        case .morning: return 0..<12
        case .afternoon: return 12..<17
        case .evening: return 17..<24
        case .any: return nil
        }
    }

    /// The preferred part of `window` on `day`, or nil when they don't meet.
    func interval(within window: DateInterval, day: Date, calendar: Calendar) -> DateInterval? {
        guard let hours else { return window }
        // Wall-clock hours, so a daylight-saving day doesn't shift them.
        let dayStart = calendar.startOfDay(for: day)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
        func clock(_ hour: Int) -> Date? {
            hour >= 24 ? nextDay : calendar.date(bySettingHour: hour, minute: 0, second: 0, of: dayStart)
        }
        guard let start = clock(hours.lowerBound), let end = clock(hours.upperBound) else { return nil }
        let lower = max(start, window.start)
        let upper = min(end, window.end)
        return upper > lower ? DateInterval(start: lower, end: upper) : nil
    }
}

enum GoalSessionKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case study
    case revision
    case mockInterview
    case practice
    case workout

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .study: return "Study"
        case .revision: return "Revision"
        case .mockInterview: return "Mock interview"
        case .practice: return "Practice"
        case .workout: return "Workout"
        }
    }
}

struct WeeklyTarget: Equatable, Sendable {
    var sessions: Int
    var minutesPerSession: Int
}

/// "This week" for goals: the calendar's week, so it starts on the locale's first weekday (P4-B).
enum GoalWeek {
    static func interval(containing date: Date, calendar: Calendar) -> DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 7 * 86_400)
    }

    /// The start of each day from `now`'s day to the end of its week.
    static func remainingDays(from now: Date, calendar: Calendar) -> [Date] {
        let week = interval(containing: now, calendar: calendar)
        var days: [Date] = []
        var day = calendar.startOfDay(for: now)
        while day < week.end {
            days.append(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return days
    }
}

// MARK: - Topics and revision (P4-E)

enum GoalTopicState: String, Equatable, Sendable {
    case notStarted
    case learning
    case revise
    case confident

    var displayName: String {
        switch self {
        case .notStarted: return "Not started"
        case .learning: return "Learning"
        case .revise: return "Revise"
        case .confident: return "Confident"
        }
    }
}

/// A topic as the domain sees it, without SwiftData.
struct GoalTopicSnapshot: Equatable, Sendable {
    var id: UUID
    var title: String
    var sortOrder: Int
    var lastStudiedAt: Date?
    var studyCount: Int
    var isConfident: Bool
}

/// Fixed revision intervals: a topic comes back 3 days after it was first studied, 7 after the
/// second session and 21 after every later one, until you mark it confident.
enum RevisionSchedule {
    static let intervalDays = [3, 7, 21]

    static func dueDate(for topic: GoalTopicSnapshot, calendar: Calendar) -> Date? {
        guard !topic.isConfident, topic.studyCount > 0, let last = topic.lastStudiedAt else { return nil }
        let days = intervalDays[min(topic.studyCount - 1, intervalDays.count - 1)]
        return calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: last))
    }

    static func state(of topic: GoalTopicSnapshot, now: Date, calendar: Calendar) -> GoalTopicState {
        if topic.isConfident { return .confident }
        guard topic.studyCount > 0 else { return .notStarted }
        if let due = dueDate(for: topic, calendar: calendar), due <= now { return .revise }
        return .learning
    }

    /// Topics for the next `count` sessions: revisions that are due (longest overdue first), then
    /// topics not started yet (in your order), then topics still being learned (least recent first).
    /// Each topic at most once.
    static func nextTopics(
        _ topics: [GoalTopicSnapshot],
        count: Int,
        now: Date,
        calendar: Calendar
    ) -> [GoalTopicAssignment] {
        guard count > 0 else { return [] }
        let due = topics
            .filter { state(of: $0, now: now, calendar: calendar) == .revise }
            .sorted { (dueDate(for: $0, calendar: calendar) ?? now) < (dueDate(for: $1, calendar: calendar) ?? now) }
            .map { GoalTopicAssignment(topicID: $0.id, kind: .revision) }
        let fresh = topics
            .filter { state(of: $0, now: now, calendar: calendar) == .notStarted }
            .sorted { $0.sortOrder < $1.sortOrder }
            .map { GoalTopicAssignment(topicID: $0.id, kind: .study) }
        let learning = topics
            .filter { state(of: $0, now: now, calendar: calendar) == .learning }
            .sorted { ($0.lastStudiedAt ?? .distantPast) < ($1.lastStudiedAt ?? .distantPast) }
            .map { GoalTopicAssignment(topicID: $0.id, kind: .study) }
        return Array((due + fresh + learning).prefix(count))
    }
}

// MARK: - Week progress (P4-D)

/// One of a goal's sessions this week, from its time block and completion.
struct GoalSessionRecord: Equatable, Sendable {
    var blockID: UUID
    var startAt: Date
    var endAt: Date
    var isCompleted: Bool
}

/// Where a goal stands this week. A session whose time passed without being done simply doesn't
/// count: nothing carries over, and there is deliberately no "missed" total to show (P4-D).
struct GoalWeekProgress: Equatable, Sendable {
    var target: WeeklyTarget
    var completedSessions: Int
    var completedMinutes: Int
    /// Sessions planned from now on (including one in progress) that aren't done yet.
    var upcomingSessions: Int
    /// Past sessions that weren't done; used only to offer a later slot once.
    var lapsedBlockIDs: [UUID]

    /// How many more sessions the rest of the week needs.
    var sessionsToPlan: Int {
        max(0, target.sessions - completedSessions - upcomingSessions)
    }

    var isBehind: Bool { sessionsToPlan > 0 }

    init(target: WeeklyTarget, sessions: [GoalSessionRecord], now: Date) {
        self.target = target
        let completed = sessions.filter(\.isCompleted)
        completedSessions = completed.count
        completedMinutes = completed.reduce(0) { $0 + max(0, Int($1.endAt.timeIntervalSince($1.startAt) / 60)) }
        upcomingSessions = sessions.filter { !$0.isCompleted && $0.endAt > now }.count
        lapsedBlockIDs = sessions.filter { !$0.isCompleted && $0.endAt <= now }.map(\.blockID)
    }
}

/// Goals whose Today offer you dismissed with "Not now" (P4-D). Stored as
/// "yyyy-MM-dd|uuid,uuid"; only today's entry counts, so it clears itself the next day.
enum GoalOfferDismissals {
    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func dismissed(in stored: String, on date: Date, calendar: Calendar) -> Set<UUID> {
        let parts = stored.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0] == dayKey(date, calendar: calendar) else { return [] }
        return Set(parts[1].split(separator: ",").compactMap { UUID(uuidString: String($0)) })
    }

    static func adding(_ goalID: UUID, to stored: String, on date: Date, calendar: Calendar) -> String {
        let ids = dismissed(in: stored, on: date, calendar: calendar).union([goalID])
        return dayKey(date, calendar: calendar) + "|" + ids.map(\.uuidString).sorted().joined(separator: ",")
    }
}
