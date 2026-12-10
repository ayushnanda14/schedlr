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

    init(generatedAt: Date, isAway: Bool = false, current: Item? = nil, next: Item? = nil, status: Status? = nil, goals: [Goal] = []) {
        self.generatedAt = generatedAt
        self.isAway = isAway
        self.current = current
        self.next = next
        self.status = status
        self.goals = goals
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

    /// Whether `date` is on the snapshot's day. On a later day nothing in it is shown.
    func isCurrent(at date: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(date, inSameDayAs: generatedAt)
    }

    /// The future times where `display` changes, for timeline entries.
    func reloadDates(after date: Date) -> [Date] {
        Set([current?.endAt, next?.startAt, next?.endAt].compactMap { $0 }.filter { $0 > date }).sorted()
    }
}
