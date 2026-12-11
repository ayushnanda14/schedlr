import Foundation

/// What the widgets show, written by the app into the app-group folder (ADR-002). The extension
/// reads only this file; it never opens the store. Foundation only: compiled into the app and
/// the widget extension.
struct WidgetSnapshot: Codable, Equatable, Sendable {
    struct Item: Codable, Equatable, Sendable {
        var title: String
        var startAt: Date?
        var endAt: Date?
    }

    struct Status: Codable, Equatable, Sendable {
        var title: String
        var since: Date
    }

    struct Goal: Codable, Equatable, Sendable {
        var title: String
        var done: Int
        var target: Int
    }

    static let currentVersion = 1
    static let groupID = "group.com.ayushnanda.Anchor"
    static let fileName = "widget-snapshot.json"

    /// The snapshot file in the app group, or nil when the group isn't available.
    static var groupFileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent(fileName)
    }

    var version = WidgetSnapshot.currentVersion
    var generatedAt: Date
    var isAway: Bool
    var current: Item?
    var next: Item?
    var status: Status?
    var goals: [Goal]
    /// Today's timed items after `next`, in order, at most 5 (large widget). Optional so a file
    /// written before PLAN-019 still decodes; absent means none. No version bump for that reason:
    /// bumping would blank every widget until the app next writes.
    var later: [Item]?

    init(generatedAt: Date, isAway: Bool = false, current: Item? = nil, next: Item? = nil, status: Status? = nil, goals: [Goal] = [], later: [Item]? = nil) {
        self.generatedAt = generatedAt
        self.isAway = isAway
        self.current = current
        self.next = next
        self.status = status
        self.goals = goals
        self.later = later
    }

    // MARK: - File

    /// Nil for a missing file, unreadable JSON or another version: the widget shows its empty state.
    static func read(from url: URL?) -> WidgetSnapshot? {
        guard let url, let data = try? Data(contentsOf: url),
              let snapshot = try? decoder.decode(WidgetSnapshot.self, from: data),
              snapshot.version == currentVersion else { return nil }
        return snapshot
    }

    func write(to url: URL) throws {
        try Self.encoder.encode(self).write(to: url, options: .atomic)
    }

    /// Same content apart from `generatedAt`, compared as written (ISO-8601 keeps whole seconds).
    func hasSameContent(as other: WidgetSnapshot) -> Bool {
        var other = other
        other.generatedAt = generatedAt
        return (try? Self.encoder.encode(self)) == (try? Self.encoder.encode(other))
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    // MARK: - Display

    /// What a widget shows at `date`. The current item stays until it ends; then the next one
    /// moves up once it has started. Items that have ended are dropped, and so is everything on
    /// a later day than `generatedAt` (an open-ended item would otherwise stay overnight).
    func display(at date: Date, calendar: Calendar = .current) -> (now: Item?, next: Item?) {
        guard isCurrent(at: date, calendar: calendar) else { return (nil, nil) }
        func live(_ item: Item?) -> Item? {
            guard let item else { return nil }
            return (item.endAt.map { date < $0 } ?? true) ? item : nil
        }
        let current = live(current)
        let next = live(next)
        if let current { return (current, next) }
        if let next, let start = next.startAt, start <= date { return (next, nil) }
        return (nil, next)
    }

    /// The large widget's day at `date`: items that have ended are dropped from current, next and
    /// `later`; the first started one is Now, the first not yet started is Next, the rest (at most
    /// 5) is Later. So rows advance between timeline entries without the app. Empty on another day.
    func day(at date: Date, calendar: Calendar = .current) -> (now: Item?, next: Item?, later: [Item]) {
        guard isCurrent(at: date, calendar: calendar) else { return (nil, nil, []) }
        let live = ([current, next].compactMap { $0 } + (later ?? [])).filter { item in item.endAt.map { date < $0 } ?? true }
        func started(_ item: Item) -> Bool { item.startAt.map { $0 <= date } ?? true }
        let upcoming = live.filter { !started($0) }
        return (live.first(where: started), upcoming.first, Array(upcoming.dropFirst().prefix(5)))
    }

    /// Whether `date` is on the snapshot's day. On a later day nothing in it is shown.
    func isCurrent(at date: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(date, inSameDayAs: generatedAt)
    }

    /// The future times where `display` changes, for timeline entries.
    func reloadDates(after date: Date) -> [Date] {
        let laterDates = (later ?? []).flatMap { [$0.startAt, $0.endAt] }
        return Set(([current?.endAt, next?.startAt, next?.endAt] + laterDates).compactMap { $0 }.filter { $0 > date }).sorted()
    }

    /// The Now widget's timeline (PLAN-018 step 12b): `now`, every change point, the next
    /// midnight (the same-day rule clears the day), and every 15 minutes while a block with a
    /// start and end is in progress, so the progress bar moves. At most 8 entries, midnight
    /// always among them; the widget reloads at the last entry before midnight.
    static func timelineDates(for snapshot: WidgetSnapshot?, from now: Date, calendar: Calendar = .current) -> [Date] {
        let midnight = nextMidnight(after: now, calendar: calendar)
        var dates = Set((snapshot?.reloadDates(after: now) ?? []).filter { $0 < midnight } + [now, midnight])
        if let snapshot, !snapshot.isAway {
            var step = now.addingTimeInterval(15 * 60)
            while step < midnight {
                if let block = snapshot.display(at: step, calendar: calendar).now,
                   let start = block.startAt, let end = block.endAt, start <= step, step < end {
                    dates.insert(step)
                }
                step = step.addingTimeInterval(15 * 60)
            }
        }
        let sorted = dates.sorted()
        // Over the cap: keep the last slot for midnight, so the day always clears.
        return sorted.count <= 8 ? sorted : Array(sorted.prefix(7)) + [midnight]
    }

    static func nextMidnight(after date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date.addingTimeInterval(86_400)
    }

    /// This week's goals at `date`: none once the week of `generatedAt` is over, so the widget
    /// doesn't show last week's counts. The calendar's week, as Goals uses (`GoalWeek`).
    func goals(at date: Date, calendar: Calendar = .current) -> [Goal] {
        // Not `contains`: it includes the interval's end, the next week's first instant.
        guard let week = calendar.dateInterval(of: .weekOfYear, for: generatedAt),
              week.start <= date, date < week.end else { return [] }
        return goals
    }
}
