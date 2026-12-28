//
//  AppRootView.swift
//  wristband
//
//  Top-level SwiftUI root hosted by wristbandApp. Reads AppRouter from the
//  environment and switches between the six app-level routes:
//    .splash   → SplashView
//    .welcome  → WelcomeView (native SignInWithAppleButton; auth logic in AuthStore)
//    .ageCheck → AgeCheckView (birthday check after sign-in)
//    .username → UsernameView (F1-04 username picker)
//    .onboarding → OnboardingView (F9 intro slides and later steps)
//    .shell    → RootView (native tab bar)
//
//  The route switch is wrapped in a cross-fade via .wbAnimation(Motion.standard, value:),
//  which automatically falls back to the 0.2s Motion.reduced easing when
//  accessibilityReduceMotion or the \.wbReduceMotion override is enabled. NF5, AC-5.
//

import SwiftUI

// MARK: - AppRootView

/// App root. Switches between top-level routes with a cross-fade transition.
///
/// Requires `AppRouter`, `AuthStore`, and `PendingWristbandWritesStore` in the
/// SwiftUI environment. All three are injected by `wristbandApp`.
/// Triggers a queue flush on first appear and on each transition to `.active`
/// so pending writes post as soon as the app foregrounds.
struct AppRootView: View {

    // MARK: - Environment

    @Environment(AppRouter.self) private var router
    @Environment(AuthStore.self) private var auth
    @Environment(AppShell.self) private var shell: AppShell?
    // F4-02: optional so previews that omit the store compile without crashing.
    @Environment(PendingWristbandWritesStore.self) private var pendingStore: PendingWristbandWritesStore?
    @Environment(\.scenePhase) private var scenePhase

    // MARK: - Body

    var body: some View {
        ZStack {
            currentRoute
                .transition(.opacity)
        }
        .wbAnimation(Motion.standard, value: router.route)
        .onAppear {
            Task { await pendingStore?.flush() }
        }
        // Sign-out and account deletion both route away from the shell; the next session starts on Feed.
        .onChange(of: router.route) { _, route in
            if route != .shell { shell?.resetForNewSession() }
        }
        .onChange(of: auth.currentUserID) { _, ownerID in
            guard scenePhase == .active, let ownerID else { return }
            Task { await pendingStore?.flushAfterSignIn(for: ownerID) }
        }
        // Deep-link sign-in (e.g. tapping the email confirmation link while on Welcome / Verify):
        // once the session and profile are loaded, advance automatically out of `.welcome`.
        .onChange(of: auth.isProfileLoaded) { _, loaded in
            guard loaded, auth.isSignedIn, router.route == .welcome else { return }
            router.advanceAfterSignIn(
                needsUsername: auth.needsUsername,
                needsOnboarding: auth.needsOnboarding,
                needsAgeCheck: auth.needsAgeCheck
            )
        }
        // Push: save this phone's token for whoever signs in (no-op until a token exists).
        .task(id: auth.currentUserID) {
            if auth.currentUserID != nil { await PushRegistrar.shared.saveForCurrentUser() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await pendingStore?.flush() }
            }
        }
        .sheet(isPresented: Binding(
            get: { auth.isPendingPasswordReset },
            set: { auth.isPendingPasswordReset = $0 }
        )) {
            SetNewPasswordSheet()
        }
        .alert("A saved wristband couldn't be sent", isPresented: Binding(
            get: { pendingStore?.rejectedWrite != nil },
            set: { if !$0 { pendingStore?.rejectedWrite = nil } }
        ), presenting: pendingStore?.rejectedWrite) { write in
            Button("Keep on this phone", role: .cancel) {}
            Button("Delete", role: .destructive) { pendingStore?.discard(eventID: write.eventID) }
        } message: { write in
            let score = write.score.map { "You rated it \($0). " } ?? ""
            let note = write.note.isEmpty ? "" : "Your note: \u{201C}\(write.note.prefix(120))\u{201D} "
            Text("\(score)\(note)If you keep it, we'll try again next time you open the app.")
        }
    }

    // MARK: - Private

    /// Builds the view for the current route.
    @ViewBuilder
    private var currentRoute: some View {
        switch router.route {
        case .splash:
            SplashView()
        case .welcome:
            WelcomeView()
        case .ageCheck:
            AgeCheckView()
        case .username:
            UsernameView()
        case .onboarding:
            OnboardingView(userID: auth.currentUserID, progress: auth.onboardingProgress)
        case .shell:
            RootView()
        }
    }
}

// MARK: - Previews

#Preview("AppRootView — Default") {
    AppRootView()
        .environment(AppRouter())
        .environment(AuthStore())
        .environment(AppShell())
}

#Preview("AppRootView — Onboarding") {
    let router = AppRouter()
    router.route = .onboarding
    return AppRootView()
        .environment(router)
        .environment(AuthStore(client: nil))
        .environment(AppShell())
}

#Preview("AppRootView — AX5") {
    AppRootView()
        .environment(AppRouter())
        .environment(AuthStore())
        .environment(AppShell())
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("AppRootView — Reduce Motion") {
    AppRootView()
        .environment(AppRouter())
        .environment(AuthStore())
        .environment(AppShell())
        .environment(\.wbReduceMotion, true)
}
