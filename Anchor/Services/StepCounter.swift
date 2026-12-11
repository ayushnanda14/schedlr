import CoreMotion
import Foundation

/// Today's step count from the phone's motion chip (PLAN-016, P16-B), so tests can use a fake.
/// Nothing here leaves the phone. Never throws: nil means "not known".
protocol StepCounting: Sendable {
    /// False when the phone can't count steps or Motion & Fitness is off for Anchor.
    var canCount: Bool { get }
    /// Steps since the start of `now`'s day. The first call asks for Motion & Fitness.
    func stepsToday(now: Date, calendar: Calendar) async -> Int?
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

    var canCount: Bool {
        guard CMPedometer.isStepCountingAvailable() else { return false }
        let status = CMPedometer.authorizationStatus()
        return status != .denied && status != .restricted
    }

    func stepsToday(now: Date, calendar: Calendar) async -> Int? {
        guard canCount else { return nil }
        return await withCheckedContinuation { continuation in
            pedometer.queryPedometerData(from: calendar.startOfDay(for: now), to: now) { data, error in
                continuation.resume(returning: error == nil ? data?.numberOfSteps.intValue : nil)
            }
        }
    }
}
