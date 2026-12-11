import CoreMotion
import Foundation

/// Today's step count from the phone's motion chip (PLAN-016, P16-B), so tests can use a fake.
/// Nothing here leaves the phone. Never throws: nil means "not known".
protocol StepCounting: Sendable {
    var access: StepCountAccess { get }
    /// Steps since the start of `now`'s day. While `access` is `.notDetermined` this shows the
    /// Motion & Fitness prompt, so only Allow on the explainer calls it then; passive reads
    /// check `.authorized` first.
    func stepsToday(now: Date, calendar: Calendar) async -> Int?
}

enum StepCountAccess: Equatable, Sendable {
    /// This iPhone can't count steps.
    case unavailable
    case notDetermined
    /// Motion & Fitness is off for Anchor (denied, or restricted by the device).
    case denied
    case authorized
}

/// The CoreMotion pedometer. `MotionStepCounter` is the only caller of `CMPedometer`.
final class MotionStepCounter: StepCounting, @unchecked Sendable {
    static let shared = MotionStepCounter()

    /// The real pedometer, except in unit and UI tests: the simulator has none, and unit tests
    /// inject a fake.
    static var system: (any StepCounting)? {
        let insideUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        guard !insideUnitTests, !LaunchMode.isUITesting else { return nil }
        return shared
    }

    private let pedometer = CMPedometer()

    var access: StepCountAccess {
        guard CMPedometer.isStepCountingAvailable() else { return .unavailable }
        switch CMPedometer.authorizationStatus() {
        case .authorized: return .authorized
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    func stepsToday(now: Date, calendar: Calendar) async -> Int? {
        guard access == .authorized || access == .notDetermined else { return nil }
        return await withCheckedContinuation { continuation in
            pedometer.queryPedometerData(from: calendar.startOfDay(for: now), to: now) { data, error in
                continuation.resume(returning: error == nil ? data?.numberOfSteps.intValue : nil)
            }
        }
    }
}
