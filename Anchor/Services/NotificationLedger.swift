import Foundation
import SwiftData

/// PLAN-008 M3: which reminders were scheduled, and which a refresh took back before their time,
/// so a reminder that fired and was cleared before Anchor ran still counts as delivered. Kept in
/// `NotificationEvent` with the `scheduled` and `withdrawn` outcomes; no schema change.
enum NotificationLedger {
    /// One `scheduled` or `withdrawn` entry, as the inference reads it.
    struct Entry: Equatable, Sendable {
        var identifier: String
        var kind: NotificationKind
        var outcome: NotificationOutcome
        var fireAt: Date
        var createdAt: Date
        var relatedRecordID: UUID?
    }

    /// A reminder Anchor scheduled whose time passed while it was still scheduled.
    struct InferredDelivery: Equatable, Sendable {
        var identifier: String
        var kind: NotificationKind
        var fireAt: Date
        var relatedRecordID: UUID?
    }

    /// How far back a refresh looks for the latest entry per reminder: the planning horizon plus a day.
    static let lookbackDays = NotificationPlanner.horizonDays + 1

    /// Records what is scheduled now and what was just taken back. Idempotent: an entry is only
    /// added when it changes that reminder's latest entry, so repeated refreshes add nothing.
    @MainActor
    static func record(
        scheduled: [ScheduledNotification],
        withdrawn: [ScheduledNotification],
        context: ModelContext,
        now: Date
    ) {
        guard !scheduled.isEmpty || !withdrawn.isEmpty else { return }
        let cutoff = now.addingTimeInterval(-Double(lookbackDays) * 86_400)
        let scheduledRaw = NotificationOutcome.scheduled.rawValue
        let withdrawnRaw = NotificationOutcome.withdrawn.rawValue
        let existing = ((try? context.fetch(FetchDescriptor<NotificationEvent>(
            predicate: #Predicate {
                $0.createdAt >= cutoff && ($0.outcomeRaw == scheduledRaw || $0.outcomeRaw == withdrawnRaw)
            }
        ))) ?? []).filter { !$0.isSoftDeleted }
        var latest: [String: NotificationEvent] = [:]
        for event in existing where (latest[event.requestIdentifier]?.createdAt ?? .distantPast) <= event.createdAt {
            latest[event.requestIdentifier] = event
        }

        var added = false
        for item in scheduled {
            guard let fireAt = item.fireAt, fireAt > now else { continue }
            if let last = latest[item.identifier], last.outcome == .scheduled, sameMinute(last.plannedFireAt, fireAt) {
                continue
            }
            context.insert(entry(item, fireAt: fireAt, outcome: .scheduled, now: now))
            added = true
        }
        for item in withdrawn {
            guard let fireAt = item.fireAt, fireAt > now else { continue }
            // Nothing to take back unless its latest entry says it's scheduled.
            guard let last = latest[item.identifier], last.outcome == .scheduled else { continue }
            context.insert(entry(item, fireAt: fireAt, outcome: .withdrawn, now: now))
            added = true
        }
        if added {
            LocalSwiftDataStore(context: context).save("notificationLedger")
        }
    }

    /// Each scheduled entry whose time has passed counts as delivered, unless the next entry for
    /// the same reminder (a replacement or a withdrawal) came before that time.
    static func inferredDeliveries(_ entries: [Entry], now: Date) -> [InferredDelivery] {
        var result: [InferredDelivery] = []
        for (_, group) in Dictionary(grouping: entries, by: \.identifier) {
            let ordered = group.sorted { $0.createdAt < $1.createdAt }
            for (index, entry) in ordered.enumerated() where entry.outcome == .scheduled && entry.fireAt <= now {
                if index + 1 < ordered.count, ordered[index + 1].createdAt < entry.fireAt { continue }
                if result.contains(where: { $0.identifier == entry.identifier && sameMinute($0.fireAt, entry.fireAt) }) {
                    continue
                }
                result.append(InferredDelivery(identifier: entry.identifier, kind: entry.kind,
                                               fireAt: entry.fireAt, relatedRecordID: entry.relatedRecordID))
            }
        }
        return result.sorted { $0.fireAt < $1.fireAt }
    }

    static func sameMinute(_ lhs: Date, _ rhs: Date) -> Bool {
        floor(lhs.timeIntervalSince1970 / 60) == floor(rhs.timeIntervalSince1970 / 60)
    }

    private static func entry(_ item: ScheduledNotification, fireAt: Date, outcome: NotificationOutcome, now: Date) -> NotificationEvent {
        NotificationEvent(
            requestIdentifier: item.identifier,
            kind: item.payload.kind,
            title: item.title,
            body: "",
            plannedFireAt: fireAt,
            relatedRecordID: item.payload.relatedIDs.first,
            outcome: outcome,
            createdAt: now
        )
    }
}
