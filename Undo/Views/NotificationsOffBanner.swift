import SwiftUI
import UIKit

/// Persistent banner shown above the deadline list when notifications
/// are off (denied, or never granted during onboarding). Without
/// notifications Undo can't warn anyone — the banner says so plainly
/// and deep-links to Settings. Duezy's BillListView banner, extracted
/// as its own view; visibility is decided by the caller.
struct NotificationsOffBanner: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.slash.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Notifications are off")
                    .font(.headline)
                Text("Undo can't warn you before a deadline")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Turn on") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.12))
    }
}
