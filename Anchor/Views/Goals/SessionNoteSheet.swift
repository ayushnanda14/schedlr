import SwiftUI

/// After a mock interview is marked done (P4-E): an optional note on how it went. Skipping
/// is fine; the session counts either way.
struct SessionNoteSheet: View {
    @Environment(LocalSwiftDataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let eventID: UUID
    let title: String
    @State private var note = ""

    var body: some View {
        NavigationStack {
            AnchorForm {
                AnchorFormSection(
                    "How did it go?",
                    footer: "What went well, and what to practise next. Only you see this."
                ) {
                    TextField("Optional note", text: $note, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityIdentifier("sessionNote.text")
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.setCompletionNote(eventID: eventID, note: note)
                        dismiss()
                    }
                    .disabled(note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
