import Foundation
import SwiftData

@Model
final class UserProfile {
    var weightKg: Double
    var heightCm: Double
    var age: Int
    var sexRaw: String
    var activityMultiplier: Double
    var currentModeRaw: String
    var lateNightModeActiveToday: Bool
    var lateNightActivatedOn: Date?
    /// Where you train (PLAN-016; schema V7). Starts on gym so nothing changes until you switch.
    var trainingPlaceRaw: String = TrainingPlace.gym.rawValue
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var isDeleted: Bool = false
    var syncStatusRaw: String = SyncStatus.notSynced.rawValue

    var sex: Sex {
        get { Sex(rawValue: sexRaw) ?? .male }
        set { sexRaw = newValue.rawValue }
    }

    var currentMode: AppMode {
        get { AppMode(rawValue: currentModeRaw) ?? .normal }
        set { currentModeRaw = newValue.rawValue }
    }

    var trainingPlace: TrainingPlace {
        get { TrainingPlace(rawValue: trainingPlaceRaw) ?? .gym }
        set { trainingPlaceRaw = newValue.rawValue }
    }

    init(
        weightKg: Double = 85,
        heightCm: Double = 179,
        age: Int = 25,
        sex: Sex = .male,
        activityMultiplier: Double = 1.4,
        currentMode: AppMode = .normal,
        lateNightModeActiveToday: Bool = false,
        lateNightActivatedOn: Date? = nil
    ) {
        self.weightKg = weightKg
        self.heightCm = heightCm
        self.age = age
        self.sexRaw = sex.rawValue
        self.activityMultiplier = activityMultiplier
        self.currentModeRaw = currentMode.rawValue
        self.lateNightModeActiveToday = lateNightModeActiveToday
        self.lateNightActivatedOn = lateNightActivatedOn
    }

    func resetLateNightIfNeeded(now: Date = Date(), calendar: Calendar = .current) {
        guard lateNightModeActiveToday else { return }
        guard let activatedOn = lateNightActivatedOn else {
            lateNightModeActiveToday = false
            return
        }
        if !calendar.isDate(activatedOn, inSameDayAs: now) {
            lateNightModeActiveToday = false
            lateNightActivatedOn = nil
            markDirty(at: now)
        }
    }

    func activateLateNightMode(at now: Date = Date()) {
        lateNightModeActiveToday = true
        lateNightActivatedOn = now
        markDirty(at: now)
    }
}

extension UserProfile: SyncableRecord {}
