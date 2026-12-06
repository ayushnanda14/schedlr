import Foundation

/// The statuses the user can report from Now (PLAN-005 P3-C).
enum StatusKind: String, Codable, CaseIterable, Identifiable, Equatable, Sendable {
    case working
    case meeting
    case studying
    case exercising
    case onBreak
    case travelling
    case runningLate
    case unavailable
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .working: return "Working"
        case .meeting: return "In a meeting"
        case .studying: return "Studying"
        case .exercising: return "Exercising"
        case .onBreak: return "On a break"
        case .travelling: return "Travelling"
        case .runningLate: return "Running late"
        case .unavailable: return "Unavailable"
        case .custom: return "Something else"
        }
    }

    /// Statuses that make the user busy until their estimated end, so the planner works around them.
    var occupiesTime: Bool {
        switch self {
        case .working, .meeting, .studying, .exercising, .travelling, .unavailable, .custom: return true
        case .onBreak, .runningLate: return false
        }
    }
}
