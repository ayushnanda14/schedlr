import Foundation

/// A timeline block as the briefing needs it (PLAN-007).
struct BriefingBlock: Equatable, Sendable {
    enum Role: Equatable, Sendable {
        /// A fixed commitment: a meeting, a class, work.
        case commitment
        /// An exercise commitment or a fitness goal session; covered by the gym item.
        case exercise
        /// A goal session (not fitness).
        case goalSession
        /// Sleep, buffers and ordinary task blocks: not in the briefing.
        case other
    }

    var id: UUID
    var title: String
    var startAt: Date
    var endAt: Date
    var role: Role
    /// For goal sessions: kind and topic, "Study · Graphs".
    var detail: String? = nil
    /// Completed, skipped, or its task closed.
    var isDone: Bool = false
}

struct BriefingDeadline: Equatable, Sendable {
    var id: UUID
    var title: String
    var deadline: Date
}

/// Everything the briefing for one morning is built from. Plain values, so the composer is pure.
struct BriefingInputs: Equatable, Sendable {
    /// Any time on the morning's day.
    var day: Date
    /// When the briefing is read or delivered; "in 2 h" is measured from here.
    var now: Date
    var mode: AppMode = .normal
    /// Last night's sleep window, if a sleep schedule exists.
    var lastNight: SleepWindow? = nil
    var blocks: [BriefingBlock] = []
    /// Open tasks with a deadline.
    var deadlines: [BriefingDeadline] = []
    /// Titles of house tasks due today or overdue, already filtered for the mode.
    var dueHouseTasks: [String] = []
    /// Today's gym split, if one is set for this weekday.
    var gymDay: GymReminderDay? = nil
    /// Trained or skipped already today.
    var gymSettled: Bool = false
    /// Active goals, for the empty-day line.
    var goalTitles: [String] = []
    /// Blocks in today's suggested day while it isn't accepted (PLAN-019 task 7).
    var proposedBlocks: Int? = nil
}

struct BriefingItem: Equatable, Identifiable, Sendable {
    enum Kind: Int, Equatable, Comparable, Sendable {
        case night
        case firstCommitment
        case deadline
        case goalSession
        case houseTasks
        case gym

        static func < (lhs: Kind, rhs: Kind) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    var id: String
    var kind: Kind
    var title: String
    var detail: String
    /// Why it is in the briefing (VoiceOver hint and the item's footnote).
    var reason: String
    /// A few words for the one-line summary.
    var short: String
}

struct MorningBriefing: Equatable, Sendable {
    var day: Date
    var items: [BriefingItem]
    /// Items left out by the cap; shown as "+N more in Today".
    var moreCount: Int
    /// Shown when there are no items.
    var emptyMessage: String?
    /// Blocks in today's suggested day while it isn't accepted.
    var proposedBlocks: Int? = nil

    /// The notification body, computed when it is scheduled: one line, then the suggested day.
    var summary: String {
        guard let proposedBlocks, proposedBlocks > 0 else { return itemsLine }
        let line = "Your day is ready — \(proposedBlocks) \(proposedBlocks == 1 ? "block" : "blocks"). Review it in Anchor."
        return items.isEmpty ? line : "\(itemsLine)\n\(line)"
    }

    private var itemsLine: String {
        guard !items.isEmpty else { return emptyMessage ?? MorningBriefingComposer.clearDay }
        let shown = items.prefix(MorningBriefingComposer.summaryItems)
        let left = items.count - shown.count + moreCount
        var parts = shown.map(\.short)
        if left > 0 { parts.append("+\(left) more") }
        return parts.joined(separator: " · ")
    }

    var moreLine: String? {
        moreCount > 0 ? "+\(moreCount) more in Today" : nil
    }
}

/// Builds the morning briefing (PLAN-007 P5-A): at most six items in a fixed order — last night
/// if it changed, the first fixed commitment, deadlines today or tomorrow, goal sessions, due house
/// tasks as one line, and the gym day. No streaks, no missed counts.
struct MorningBriefingComposer {
    static let maxItems = 6
    static let summaryItems = 3
    static let clearDay = "A clear day."
    static let notificationTitle = "Good morning"

    let calendar: Calendar

    init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    func compose(_ inputs: BriefingInputs) -> MorningBriefing {
        let dayStart = calendar.startOfDay(for: inputs.day)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
        let todays = inputs.blocks.filter { !$0.isDone && $0.startAt < dayEnd && $0.endAt > dayStart }

        var candidates: [BriefingItem] = []
        if let night = inputs.lastNight, let item = nightItem(night) {
            candidates.append(item)
        }
        if let item = commitmentItem(todays.filter { $0.role == .commitment && $0.endAt > inputs.now }, now: inputs.now) {
            candidates.append(item)
        }
        candidates += deadlineItems(inputs.deadlines, dayStart: dayStart)
        candidates += todays
            .filter { $0.role == .goalSession && $0.endAt > inputs.now }
            .sorted { $0.startAt < $1.startAt }
            .map(goalItem)
        if let item = houseTasksItem(inputs.dueHouseTasks) {
            candidates.append(item)
        }
        if inputs.mode != .away, !inputs.gymSettled,
           let item = gymItem(inputs.gymDay, exercise: todays.filter { $0.role == .exercise }) {
            candidates.append(item)
        }

        let items = Array(candidates.prefix(Self.maxItems))
        return MorningBriefing(
            day: dayStart,
            items: items,
            moreCount: candidates.count - items.count,
            emptyMessage: items.isEmpty ? emptyMessage(goals: inputs.goalTitles) : nil,
            proposedBlocks: inputs.proposedBlocks
        )
    }

    // MARK: - Items

    private func nightItem(_ night: SleepWindow) -> BriefingItem? {
        if night.wakeMoved {
            return BriefingItem(
                id: "night",
                kind: .night,
                title: "Wake moved to \(time(night.wake))",
                detail: "Late work last night moved your bedtime to \(time(night.bedtime)), so you still get your minimum sleep.",
                reason: "Your sleep plan moved after late work.",
                short: "Wake \(time(night.wake))"
            )
        }
        guard night.bedtimeMoved else { return nil }
        return BriefingItem(
            id: "night",
            kind: .night,
            title: "Bedtime moved to \(time(night.bedtime)) last night",
            detail: "Late work ran past your wind-down. Your wake time stayed the same.",
            reason: "Your sleep plan moved after late work.",
            short: "Late night"
        )
    }

    private func commitmentItem(_ commitments: [BriefingBlock], now: Date) -> BriefingItem? {
        let sorted = commitments.sorted { $0.startAt < $1.startAt }
        guard let first = sorted.first else { return nil }
        var detail: String
        if first.startAt <= now {
            detail = "Now, until \(time(first.endAt))."
        } else {
            let minutes = Int(first.startAt.timeIntervalSince(now) / 60)
            detail = "At \(time(first.startAt)), in \(DurationFormatting.string(max(minutes, DurationFormatting.minimumMinutes)))."
        }
        if sorted.count > 1 {
            detail += " \(sorted.count) fixed commitments today."
        }
        return BriefingItem(
            id: "commitment.\(first.id.uuidString)",
            kind: .firstCommitment,
            title: first.title,
            detail: detail,
            reason: "Your first fixed commitment today.",
            short: "\(first.title) \(time(first.startAt))"
        )
    }

    private func deadlineItems(_ deadlines: [BriefingDeadline], dayStart: Date) -> [BriefingItem] {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
        let dayAfter = calendar.date(byAdding: .day, value: 1, to: tomorrow) ?? tomorrow
        return deadlines
            .filter { $0.deadline >= dayStart && $0.deadline < dayAfter }
            .sorted { $0.deadline < $1.deadline }
            .map { item in
                let today = item.deadline < tomorrow
                let detail = today ? "Due today at \(time(item.deadline))." : "Due tomorrow at \(time(item.deadline))."
                return BriefingItem(
                    id: "deadline.\(item.id.uuidString)",
                    kind: .deadline,
                    title: item.title,
                    detail: detail,
                    reason: today ? "Its deadline is today." : "Its deadline is tomorrow.",
                    short: today ? "\(item.title) due today" : "\(item.title) due tomorrow"
                )
            }
    }

    private func goalItem(_ block: BriefingBlock) -> BriefingItem {
        let parts = [block.detail, time(block.startAt)].compactMap { $0 }
        return BriefingItem(
            id: "goal.\(block.id.uuidString)",
            kind: .goalSession,
            title: block.title,
            detail: parts.joined(separator: " · "),
            reason: "A goal session in today's plan.",
            short: "\(block.title) \(time(block.startAt))"
        )
    }

    private func houseTasksItem(_ titles: [String]) -> BriefingItem? {
        guard let first = titles.first else { return nil }
        let title = titles.count == 1 ? "\(first) is due" : "\(titles.count) house tasks due"
        var names = titles.prefix(2).joined(separator: " and ")
        if titles.count > 2 { names += ", plus \(titles.count - 2) more" }
        return BriefingItem(
            id: "houseTasks",
            kind: .houseTasks,
            title: title,
            detail: titles.count == 1 ? "Due today." : names + ".",
            reason: "House tasks due today or overdue.",
            short: titles.count == 1 ? "\(first) due" : "\(titles.count) house tasks"
        )
    }

    /// The gym item follows the day's first open exercise block when there is one, and otherwise
    /// the split for this weekday. A rest day with no exercise block gives nothing.
    private func gymItem(_ gymDay: GymReminderDay?, exercise: [BriefingBlock]) -> BriefingItem? {
        let block = exercise.min { $0.startAt < $1.startAt }
        let split = gymDay.flatMap { $0.isRest ? nil : $0.title }
        guard block != nil || split != nil else { return nil }
        let atHome = gymDay?.place == .home
        // At home there's no program, so no split name (PLAN-019 P19-D).
        let title = atHome && split != nil ? "Home workout" : split.map { "Gym day: \($0)" } ?? (block?.title ?? (atHome ? "Home workout" : "Gym"))
        let detail = block.map { "At \(time($0.startAt))." } ?? "No time planned yet."
        return BriefingItem(
            id: "gym",
            kind: .gym,
            title: title,
            detail: detail,
            reason: split != nil
                ? (atHome ? "Today is a workout day." : "Today is a gym day in your split.")
                : "Your timeline has exercise planned.",
            short: atHome ? "Home workout" : split.map { "Gym: \($0)" } ?? "Gym"
        )
    }

    private func emptyMessage(goals: [String]) -> String {
        guard !goals.isEmpty else { return Self.clearDay }
        return "Nothing fixed today. Your goals: \(goals.joined(separator: ", "))."
    }

    private func time(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, timeZone: calendar.timeZone)
        style.locale = calendar.locale ?? .current
        style.calendar = calendar
        return date.formatted(style)
    }
}

/// When Today shows the Morning section (PLAN-007 P5-D): from this morning's wake until midday,
/// unless you tapped Done today or the briefing is off.
struct MorningSectionRule {
    static let endHour = 12

    let calendar: Calendar

    func isVisible(now: Date, wake: Date, enabled: Bool, doneDay: String) -> Bool {
        guard enabled, doneDay != Self.dayKey(now, calendar: calendar) else { return false }
        let noon = calendar.date(bySettingHour: Self.endHour, minute: 0, second: 0, of: now) ?? now
        return now >= wake && now < noon
    }

    /// `yyyy-MM-dd` in the calendar's time zone, for the "Done today" marker.
    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
