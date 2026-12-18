import SwiftUI
import UIKit
import UserNotifications

/// Onboarding page 3: THE screen. Earns the notification opt-in with a clear
/// value prop *before* iOS shows the system prompt — priming first, system
/// dialog second. This CTA is the only place in the app that calls
/// `requestAuthorization()`. If the user already denied, guides them to
/// Settings instead; either way they can continue into the app.
struct NotificationPrimingView: View {
    let onComplete: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var status: UNAuthorizationStatus = .notDetermined

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            switch status {
            case .authorized, .provisional, .ephemeral:
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(.green)
                VStack(spacing: 12) {
                    Text("You're all set")
                        .font(.largeTitle)
                        .bold()
                    Text("Notifications are already on. Undo will warn you before every deadline.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 32)

                Spacer()

                Button("Get started", action: onComplete)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

            case .denied:
                Image(systemName: "bell.slash.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(.orange)
                VStack(spacing: 12) {
                    Text("Notifications are off")
                        .font(.largeTitle)
                        .bold()
                        .multilineTextAlignment(.center)
                    Text("Undo can't warn you without them — a deadline you never hear about is money gone. Flip the switch in Settings anytime.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 32)

                Spacer()

                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("Continue anyway", action: onComplete)
                    .foregroundStyle(.secondary)

            default:
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(.blue)
                VStack(spacing: 12) {
                    Text("Turn on notifications")
                        .font(.largeTitle)
                        .bold()
                        .multilineTextAlignment(.center)
                    Text("This is how Undo protects your money. Reminders land at 7, 3, 1, and 0 days before each deadline — before the return window closes or the trial starts charging.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 32)

                Spacer()

                Button("Enable notifications") {
                    Task {
                        await NotificationManager.shared.requestAuthorization()
                        status = await NotificationManager.shared.authorizationStatus()
                        if status == .authorized || status == .provisional {
                            onComplete()
                        }
                        // If denied, the view re-renders into the denied state above.
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("Not now", action: onComplete)
                    .foregroundStyle(.secondary)
            }

            Spacer()
                .frame(height: 48)
        }
        .padding()
        .task {
            status = await NotificationManager.shared.authorizationStatus()
        }
    }
}
