import SwiftUI

/// Onboarding page 2: how it works, in three lines.
struct HowItWorksPage: View {
    let onContinue: () -> Void

    private let steps: [(icon: String, title: String, detail: String)] = [
        ("plus.circle.fill", "Add it in 20 seconds",
         "Pick a store or a service, set the date — done."),
        ("bell.fill", "We nag you at 7, 3, 1, and 0 days",
         "Reminders land at 9 AM as the deadline closes in."),
        ("arrow.uturn.backward.circle.fill", "Act before it closes",
         "Return it, cancel it, or keep it — your call, made in time."),
    ]

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Text("How it works")
                .font(.largeTitle)
                .bold()

            VStack(alignment: .leading, spacing: 20) {
                ForEach(steps, id: \.title) { step in
                    HStack(spacing: 16) {
                        Image(systemName: step.icon)
                            .font(.title2)
                            .foregroundStyle(.blue)
                            .frame(width: 32)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(step.title)
                                .font(.headline)
                            Text(step.detail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(.horizontal, 32)

            Spacer()

            Button("Continue", action: onContinue)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.bottom, 48)
        }
        .padding()
    }
}
