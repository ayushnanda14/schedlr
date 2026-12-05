import SwiftUI

/// The undo notice outside Today (Today uses its notice slot directly).
struct UndoBanner: View {
    let message: String
    var onUndo: (() -> Void)?

    var body: some View {
        AnchorNotice(
            systemImage: "arrow.uturn.backward",
            message: message,
            tone: .accent,
            actionTitle: onUndo == nil ? nil : "Undo",
            action: onUndo
        )
        .accessibilityIdentifier("undo.banner")
    }
}
