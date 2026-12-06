import SwiftUI

struct ScheduleChangePreview: View {
    let proposal: PlanProposal
    var onApply: () -> Void
    var onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(proposal.reason)
                        .font(AnchorFont.subheadline)
                        .foregroundStyle(AnchorColor.textSecondary)
                        .listRowBackground(Color.clear)
                }
                if !proposal.changes.isEmpty {
                    AnchorFormSection("Changes") {
                        ForEach(proposal.changes) { change in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(change.title)
                                    .font(AnchorFont.subheadlineEmphasized)
                                Text("\(rangeLabel(change.beforeStartAt, change.beforeEndAt)) → \(afterLabel(change))")
                                    .font(AnchorFont.footnote)
                                    .foregroundStyle(AnchorColor.textSecondary)
                                Text(change.kind == .deferred ? "Move to tomorrow" : (change.isEarlier ? "Move earlier today" : "Move later today"))
                                    .font(AnchorFont.micro)
                                    .foregroundStyle(AnchorColor.textSecondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if !proposal.unfit.isEmpty {
                    AnchorFormSection("Doesn't fit", footer: "No free time today or tomorrow before wind-down. These stay where they are.") {
                        ForEach(proposal.unfit) { item in
                            Text(item.title)
                                .font(AnchorFont.subheadlineEmphasized)
                        }
                    }
                }
            }
            .navigationTitle("Schedule change")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Dismiss") {
                        onDismiss()
                        dismiss()
                    }
                    .accessibilityIdentifier("proposal.preview.dismiss")
                }
                if !proposal.changes.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Apply") {
                            onApply()
                            dismiss()
                        }
                        .accessibilityIdentifier("proposal.preview.apply")
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func afterLabel(_ change: PlanChange) -> String {
        guard let start = change.afterStartAt, let end = change.afterEndAt else {
            return "unscheduled"
        }
        return rangeLabel(start, end)
    }

    private func rangeLabel(_ start: Date, _ end: Date) -> String {
        "\(start.formatted(date: .omitted, time: .shortened))–\(end.formatted(date: .omitted, time: .shortened))"
    }
}
