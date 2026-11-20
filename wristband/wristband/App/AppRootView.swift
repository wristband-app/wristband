//
//  AppRootView.swift
//  wristband
//
//  Top-level SwiftUI root hosted by wristbandApp. Reads AppRouter from the
//  environment and switches between the four app-level routes:
//    .splash   → SplashView
//    .welcome  → WelcomeView (native SignInWithAppleButton; auth logic in AuthStore)
//    .username → UsernameView (F1-04 username picker)
//    .shell    → RootView (floating-pill tab bar)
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
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await pendingStore?.flush() }
            }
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
        case .username:
            UsernameView()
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
