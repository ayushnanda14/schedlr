import SwiftUI
import WidgetKit

// PLAN-018 step 11: a placeholder widget; the real design comes in step 12.
// Reads only the snapshot file the app writes; never the store (ADR-002).

@main
struct AnchorWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NowWidget()
        NowLiveActivity()
    }
}

struct NowEntry: TimelineEntry {
    let date: Date
    let title: String?
}

struct NowProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowEntry {
        NowEntry(date: .now, title: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (NowEntry) -> Void) {
        completion(entry(at: .now, snapshot: WidgetSnapshot.read(from: WidgetSnapshot.groupFileURL)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowEntry>) -> Void) {
        let now = Date.now
        let snapshot = WidgetSnapshot.read(from: WidgetSnapshot.groupFileURL)
        let dates = [now] + (snapshot?.reloadDates(after: now) ?? [])
        completion(Timeline(
            entries: dates.map { entry(at: $0, snapshot: snapshot) },
            policy: .after(now.addingTimeInterval(15 * 60))
        ))
    }

    private func entry(at date: Date, snapshot: WidgetSnapshot?) -> NowEntry {
        NowEntry(date: date, title: snapshot?.display(at: date).now?.title)
    }
}

struct NowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Now", provider: NowProvider()) { entry in
            Text(entry.title ?? "Nothing planned right now")
                .font(.headline)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Now")
        .description("What you're doing now.")
        .supportedFamilies([.systemSmall])
    }
}
