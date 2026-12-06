import Foundation

/// The weight figure shown in Progress: the latest weigh-in and how it moved against the
/// last weigh-in at least `windowDays` old. Pure, so it is computed outside the view and tested.
struct WeightTrend: Equatable {
    struct Point: Equatable {
        var date: Date
        var kg: Double
    }

    var latest: Point?
    /// Latest minus the comparison weigh-in, or nil when there is nothing old enough.
    var change: Double?
    var comparedTo: Date?

    init(points: [Point], windowDays: Int = 28, calendar: Calendar = .current) {
        let sorted = points.sorted { $0.date < $1.date }
        latest = sorted.last
        guard let latest,
              let cutoff = calendar.date(byAdding: .day, value: -windowDays, to: latest.date),
              let baseline = sorted.last(where: { $0.date <= cutoff }) else {
            change = nil
            comparedTo = nil
            return
        }
        change = latest.kg - baseline.kg
        comparedTo = baseline.date
    }

    /// "−1.2 kg", "+0.4 kg" or "No change".
    var changeText: String? {
        guard let change else { return nil }
        let rounded = (change * 10).rounded() / 10
        if rounded == 0 { return "No change" }
        let sign = rounded > 0 ? "+" : "\u{2212}"
        return "\(sign)\(String(format: "%.1f", abs(rounded))) kg"
    }
}
