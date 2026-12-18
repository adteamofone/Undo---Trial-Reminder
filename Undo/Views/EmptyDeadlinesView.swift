import SwiftUI

/// First-run / fully-empty state: no active deadlines and no history.
/// Two big buttons — each opens the add form with its kind
/// preselected, so the first deadline takes seconds, not a tour.
struct EmptyDeadlinesView: View {
    let onAdd: (DeadlineKind) -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.uturn.backward.circle")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("Every purchase gives you a deadline")
                .font(.title2)
                .bold()
                .multilineTextAlignment(.center)
            Text("Track a return window or a free trial, and Undo nags you before the money's gone.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            VStack(spacing: 12) {
                Button {
                    onAdd(.returnItem)
                } label: {
                    Label("Track a return", systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    onAdd(.trial)
                } label: {
                    Label("Track a free trial", systemImage: "hourglass")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 8)
        }
        .padding(40)
    }
}
