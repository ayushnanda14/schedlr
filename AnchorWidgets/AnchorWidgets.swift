import SwiftUI
import WidgetKit

// PLAN-018 step 12b: the Now and Goals widgets, drawn by the approved views in Shared/WidgetViews.
// Reads only the snapshot file the app writes; never the store (ADR-002).

@main
struct AnchorWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NowWidget()
        GoalsWidget()
        NowLiveActivity()
    }
}

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

/// The Now widget's timeline: see `WidgetSnapshot.timelineDates`.
struct NowProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: .now, snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: .now, snapshot: WidgetSnapshot.read(from: WidgetSnapshot.groupFileURL)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date.now
        let snapshot = WidgetSnapshot.read(from: WidgetSnapshot.groupFileURL)
        let dates = WidgetSnapshot.timelineDates(for: snapshot, from: now)
        let midnight = WidgetSnapshot.nextMidnight(after: now)
        // Reload at the last entry before midnight: past the cap, that's where the steps stop.
        completion(Timeline(
            entries: dates.map { SnapshotEntry(date: $0, snapshot: snapshot) },
            policy: .after(dates.last(where: { $0 > now && $0 < midnight }) ?? midnight)
        ))
    }
}

/// The Goals widget changes only when the app writes a new snapshot, or at midnight
/// (a new week clears last week's counts).
struct GoalsProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: .now, snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: .now, snapshot: WidgetSnapshot.read(from: WidgetSnapshot.groupFileURL)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date.now
        let snapshot = WidgetSnapshot.read(from: WidgetSnapshot.groupFileURL)
        let midnight = WidgetSnapshot.nextMidnight(after: now)
        completion(Timeline(
            entries: [now, midnight].map { SnapshotEntry(date: $0, snapshot: snapshot) },
            policy: .after(midnight)
        ))
    }
}

struct NowWidget: Widget {
    var body: some WidgetConfiguration {
        // "Now" is the step 11 kind: a widget already on the home screen keeps working.
        StaticConfiguration(kind: "Now", provider: NowProvider()) { entry in
            NowWidgetView(entry: entry)
        }
        .configurationDisplayName("Now")
        .description("What you're doing now and what's next.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

struct NowWidgetView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family

    /// The snapshot's later rows that haven't started at this entry's time (same day only).
    private var laterRows: [WidgetSnapshot.Item] {
        guard let snapshot = entry.snapshot, snapshot.isCurrent(at: entry.date), !snapshot.isAway else { return [] }
        return (snapshot.later ?? []).filter { ($0.startAt ?? .distantPast) > entry.date }
    }

    var body: some View {
        switch family {
        case .systemMedium:
            NowMediumWidgetView(snapshot: entry.snapshot, date: entry.date)
                .containerBackground(AnchorColor.surface, for: .widget)
        case .systemLarge:
            NowLargeWidgetView(snapshot: entry.snapshot, later: laterRows, date: entry.date)
                .containerBackground(AnchorColor.surface, for: .widget)
        case .accessoryRectangular:
            NowRectangularWidgetView(snapshot: entry.snapshot, date: entry.date)
                .containerBackground(.clear, for: .widget)
        case .accessoryInline:
            NowInlineWidgetView(snapshot: entry.snapshot, date: entry.date)
                .containerBackground(.clear, for: .widget)
        default:
            NowSmallWidgetView(snapshot: entry.snapshot, date: entry.date)
                .containerBackground(AnchorColor.surface, for: .widget)
        }
    }
}

struct GoalsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Goals", provider: GoalsProvider()) { entry in
            GoalsWidgetView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Goals")
        .description("This week's goals.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular])
    }
}

struct GoalsWidgetView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if family == .accessoryCircular {
            GoalsCircularWidgetView(snapshot: entry.snapshot, date: entry.date)
        } else {
            GoalsRectangularWidgetView(snapshot: entry.snapshot, date: entry.date)
        }
    }
}
