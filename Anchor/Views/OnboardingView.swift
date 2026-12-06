import SwiftUI

struct OnboardingView: View {
    @State private var age = 25
    @State private var sex: Sex = .male
    /// Second step: the one-time wake-alarm offer (PLAN-007, your decision P5-B).
    @State private var asksAlarm = false

    /// Age, sex, and whether you want the wake alarm.
    let onComplete: (Int, Sex, Bool) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if asksAlarm {
                    BriefingAlarmOfferStep { allow in onComplete(age, sex, allow) }
                } else {
                    aboutYou
                }
            }
            .padding(AnchorSpacing.xl)
            .background(AnchorScreenBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if asksAlarm {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Back") { asksAlarm = false }
                            .accessibilityIdentifier("onboarding.back")
                    }
                }
            }
        }
        .tint(AnchorColor.accentStrong)
    }

    /// As laid out when it fits; scrolls at the largest text sizes, so Continue stays reachable (TD-017).
    private var aboutYou: some View {
        ViewThatFits(in: .vertical) {
            aboutYouContent
            ScrollView {
                aboutYouContent
            }
            .scrollIndicators(.hidden)
        }
    }

    private var aboutYouContent: some View {
            VStack(alignment: .leading, spacing: AnchorSpacing.section) {
                VStack(alignment: .leading, spacing: 10) {
                    // Wrap at the largest text sizes instead of truncating (TD-017).
                    Text("Welcome to Anchor")
                        .font(AnchorFont.display)
                        .foregroundStyle(AnchorColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("A calm daily system for gym, tasks, nutrition, and the day as it actually unfolds. Everything stays on this device.")
                        .font(AnchorFont.body)
                        .foregroundStyle(AnchorColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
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
                    .anchorSegmentedPicker()
                    .labelsHidden()
                    .accessibilityLabel("Sex")
                    Text("Weight defaults to 85 kg and height to 179 cm. You can change these later in Settings.")
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }


                Spacer()

                Button("Continue") {
                    asksAlarm = true
                }
                .buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))
                .accessibilityIdentifier("onboarding.continue")
            }
    }
}

#Preview {
    OnboardingView { _, _, _ in }
}
