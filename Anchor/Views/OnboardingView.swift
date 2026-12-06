import SwiftUI

struct OnboardingView: View {
    @State private var age = 25
    @State private var sex: Sex = .male

    let onComplete: (Int, Sex) -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: AnchorSpacing.section) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Welcome to Anchor")
                        .font(AnchorFont.display)
                        .foregroundStyle(AnchorColor.textPrimary)
                    Text("A calm daily system for gym, tasks, nutrition, and the day as it actually unfolds. Everything stays on this device.")
                        .font(AnchorFont.body)
                        .foregroundStyle(AnchorColor.textSecondary)
                }

                VStack(alignment: .leading, spacing: AnchorSpacing.md) {
                    AnchorSectionHeader(title: "About you")
                    Stepper("Age: \(age)", value: $age, in: 16...80)
                        .font(AnchorFont.body)
                    Picker("Sex", selection: $sex) {
                        ForEach(Sex.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .accessibilityLabel("Sex")
                    Text("Weight defaults to 85 kg and height to 179 cm. You can change these later in Settings.")
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }


                Spacer()

                Button("Continue") {
                    onComplete(age, sex)
                }
                .buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))
                .accessibilityIdentifier("onboarding.continue")
            }
            .padding(AnchorSpacing.xl)
            .background(AnchorScreenBackground())
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(AnchorColor.accentStrong)
    }
}

#Preview {
    OnboardingView { _, _ in }
}
