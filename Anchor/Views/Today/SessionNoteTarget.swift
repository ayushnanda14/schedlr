import SwiftUI

/// The completion a session note is written against (PLAN-006, P4-E).
struct SessionNoteTarget: Identifiable {
    var id: UUID
    var title: String
}
