import SwiftUI
import SwiftData

/// Settings → Checklist (PLAN-019, gallery screen 3): turn items on or off, rename them, and add
/// or delete your own. Seeded items have no Delete; turning one off keeps its history.
struct ChecklistSettingsView: View {
    @Environment(LocalSwiftDataStore.self) private var store
    @Query(
        filter: #Predicate<DailyChecklistItem> { $0.isDeleted == false },
        sort: ChecklistSettingsView.order
    ) private var items: [DailyChecklistItem]
    /// Seeded order first, then your own items as you added them.
    private static let order: [SortDescriptor<DailyChecklistItem>] = [SortDescriptor(\.createdAt), SortDescriptor(\.title)]
    @Query(filter: #Predicate<UserProfile> { $0.isDeleted == false }) private var profiles: [UserProfile]
    @State private var adding = false
    @State private var newTitle = ""

    var body: some View {
        AnchorForm {
            AnchorFormSection(footer: "Turned-off items leave Today and your streaks. Their history stays.") {
                ForEach(items, id: \.persistentModelID) { item in
                    ChecklistItemRow(
                        item: item,
                        note: item.readsAsWorkoutAtHome && profiles.first?.trainingPlace == .home
                            ? "Shows as Workout at home" : nil,
                        onRename: { store.renameChecklistItem(item, to: $0) },
                        onToggle: { store.setChecklistItem(item, active: $0) }
                    )
                    .swipeActions {
                        if item.category == .custom {
                            Button("Delete", role: .destructive) { store.deleteChecklistItem(item) }
                        }
                    }
                }
                Button {
                    newTitle = ""
                    adding = true
                } label: {
                    Label("Add item", systemImage: "plus")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .foregroundStyle(AnchorColor.accentStrong)
                .accessibilityIdentifier("checklist.add")
            }
        }
        .navigationTitle("Checklist")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Add item", isPresented: $adding) {
            TextField("Item name", text: $newTitle)
            Button("Add") { store.addChecklistItem(title: newTitle) }
            Button("Cancel", role: .cancel) {}
        }
    }
}

/// One item: tap the name to rename it; the switch is labelled with the name for VoiceOver.
private struct ChecklistItemRow: View {
    let item: DailyChecklistItem
    /// Quiet footnote under the name, such as how Today shows it.
    let note: String?
    let onRename: (String) -> Void
    let onToggle: (Bool) -> Void
    @State private var draft = ""
    @FocusState private var isEditing: Bool

    var body: some View {
        HStack(spacing: AnchorSpacing.md) {
            // Vertical so long names wrap at large text sizes; Return ends the edit instead of a new line.
            VStack(alignment: .leading, spacing: 4) {
                TextField("Item name", text: $draft, axis: .vertical)
                    .focused($isEditing)
                    .submitLabel(.done)
                    .onChange(of: draft) { _, text in
                        guard text.contains("\n") else { return }
                        draft = text.replacingOccurrences(of: "\n", with: "")
                        isEditing = false
                    }
                    .accessibilityLabel("Rename \(item.title)")
                if let note {
                    Text(note)
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                }
            }
            Toggle(item.title, isOn: Binding(get: { item.isActive }, set: onToggle))
                .labelsHidden()
                .accessibilityIdentifier("checklist.toggle.\(item.title)")
        }
        .frame(minHeight: 44)
        .onAppear { draft = item.title }
        .onChange(of: isEditing) { _, editing in
            if !editing { commit() }
        }
    }

    /// A blank name puts the old one back.
    private func commit() {
        onRename(draft)
        draft = item.title
    }
}
