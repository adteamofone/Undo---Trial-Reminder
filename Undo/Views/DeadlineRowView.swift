import SwiftUI

/// One row in the active deadline list: kind icon, name, provider,
/// amount, big days-left label, deadline date. Trial rows use
/// "converts" wording (spec R2) via `Formatting.daysLeftLabel`.
/// The row itself is display-only; the list wraps it in a
/// NavigationLink to `DeadlineDetailView`.
struct DeadlineRowView: View {
    let item: DeadlineItem

    private var daysLeft: Int {
        DeadlineMath.daysLeft(deadline: item.deadline, now: Date())
    }

    private var group: UrgencyGroup {
        DeadlineMath.group(daysLeft: daysLeft)
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: kindIcon)
                .foregroundStyle(.secondary)
                .imageScale(.large)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.headline)
                Text(secondaryText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text(Formatting.currency(item.amount, code: item.currencyCode))
                    .font(.headline)
                Text(Formatting.daysLeftLabel(daysLeft: daysLeft, kind: item.kind))
                    .font(.caption)
                    .bold()
                    .foregroundStyle(urgencyColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(urgencyColor.opacity(0.12))
                    .clipShape(Capsule())
            }
        }
        .contentShape(Rectangle())
    }

    private var kindIcon: String {
        switch item.kind {
        case .returnItem: "arrow.uturn.backward"
        case .trial: "hourglass"
        }
    }

    /// "Amazon · Return by Fri, Dec 25" / "Spotify · Converts Fri, Jan 2".
    private var secondaryText: String {
        let date = Formatting.deadlineDate(item.deadline)
        let deadlineText = switch item.kind {
        case .returnItem: "Return by \(date)"
        case .trial: "Converts \(date)"
        }
        return item.provider.isEmpty ? deadlineText : "\(item.provider) · \(deadlineText)"
    }

    private var urgencyColor: Color {
        switch group {
        case .overdue: .red
        case .dueToday: .orange
        case .thisWeek: .orange
        case .later: .secondary
        }
    }
}
