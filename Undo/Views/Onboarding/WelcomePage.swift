import SwiftUI

/// Onboarding page 1: the promise — every purchase and every trial
/// comes with a deadline attached.
struct WelcomePage: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "calendar.badge.exclamationmark")
                .font(.system(size: 72))
                .foregroundStyle(.blue)

            VStack(spacing: 12) {
                Text("Every purchase gives you a deadline")
                    .font(.largeTitle)
                    .bold()
                    .multilineTextAlignment(.center)
                Text("A return window at Amazon. A free trial that starts charging on Friday. Undo tracks both — and warns you before the money's gone.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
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
