import SwiftUI

/// First-run flow: two intro pages, then the notification priming screen.
/// The whole point of onboarding is earning the notification opt-in —
/// without it, Undo is just a list. (Duezy milestone-4 pattern.)
struct OnboardingView: View {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var page = 0

    var body: some View {
        TabView(selection: $page) {
            WelcomePage(onContinue: { page = 1 })
                .tag(0)
            HowItWorksPage(onContinue: { page = 2 })
                .tag(1)
            NotificationPrimingView(onComplete: { hasCompletedOnboarding = true })
                .tag(2)
        }
        .tabViewStyle(.page)
        .indexViewStyle(.page(backgroundDisplayMode: .always))
    }
}
