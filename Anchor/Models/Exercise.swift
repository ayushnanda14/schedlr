import Foundation
import SwiftData

@Model
final class Exercise {
    var name: String
    var splitDayRaw: String
    var targetSetCount: Int
    var repRangeLow: Int
    var repRangeHigh: Int
    var orderIndex: Int
    /// Gym or home program (PLAN-016; schema V7). Existing exercises are gym.
    var placeRaw: String = TrainingPlace.gym.rawValue
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var isDeleted: Bool = false
    var syncStatusRaw: String = SyncStatus.notSynced.rawValue

    var splitDay: SplitDay {
        get { SplitDay(rawValue: splitDayRaw) ?? .rest }
        set { splitDayRaw = newValue.rawValue }
    }

    var place: TrainingPlace {
        get { TrainingPlace(rawValue: placeRaw) ?? .gym }
        set { placeRaw = newValue.rawValue }
    }

    init(
        name: String,
        splitDay: SplitDay,
        targetSetCount: Int,
        repRangeLow: Int,
        repRangeHigh: Int,
        orderIndex: Int
    ) {
        self.name = name
        self.splitDayRaw = splitDay.rawValue
        self.targetSetCount = targetSetCount
        self.repRangeLow = repRangeLow
        self.repRangeHigh = repRangeHigh
        self.orderIndex = orderIndex
    }

    var isRepBased: Bool { repRangeHigh > 0 }

    var targetLabel: String {
        if isRepBased {
            if repRangeLow == repRangeHigh {
                return "\(targetSetCount)×\(repRangeLow)"
            }
            return "\(targetSetCount)×\(repRangeLow)–\(repRangeHigh)"
        }
        return "\(targetSetCount) sets"
    }
}

extension Exercise: SyncableRecord {}

extension Exercise {
    /// PLAN-016's seeded home holds stored a seconds range in `repRangeLow/High`, so only their
    /// names mark them timed. Home exercises logged since PLAN-019 store `repRangeHigh` 0 instead.
    static let legacyTimedHomeNames: Set<String> = ["Plank hold", "Side plank", "Wall sit", "Hollow hold"]

    /// A home exercise whose sets hold seconds in `reps`.
    var isTimedHold: Bool {
        place == .home && (!isRepBased || Self.legacyTimedHomeNames.contains(name))
    }
}
