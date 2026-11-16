//
//  AppRootView.swift
//  wristband
//
//  Top-level SwiftUI root hosted by wristbandApp. Reads AppRouter from the
//  environment and switches between the four app-level routes:
//    .splash   → SplashView
//    .welcome  → WelcomeView (F1-02; F1-03 wires the real Apple sign-in action)
//    .username → UsernameView (F1-03 placeholder; F1-04 replaces with real picker)
//    .shell    → RootView (floating-pill tab bar)
//
//  The route switch is wrapped in a cross-fade via .wbAnimation(Motion.standard, value:),
//  which automatically falls back to the 0.2s Motion.reduced easing when
//  accessibilityReduceMotion or the \.wbReduceMotion override is enabled. NF5, AC-5.
//
//  F1-03: owns AppleSignInCoordinator as @State so its continuation state survives
//  re-renders, and passes a wired onContinueWithApple closure to WelcomeView.
//

import SwiftUI

// MARK: - AppRootView

/// App root. Switches between top-level routes with a cross-fade transition.
///
/// Requires `AppRouter` and `AuthStore` in the SwiftUI environment.
/// Both are injected by `wristbandApp`.
struct AppRootView: View {

    // MARK: - Environment

    @Environment(AppRouter.self) private var router
    @Environment(AuthStore.self) private var auth

    // MARK: - Private state

    /// Owned here so the continuation state inside the coordinator survives re-renders.
    @State private var appleSignInCoordinator = AppleSignInCoordinator()

    // MARK: - Body

    var body: some View {
        ZStack {
            currentRoute
                .transition(.opacity)
        }
        .wbAnimation(Motion.standard, value: router.route)
    }

    // MARK: - Private

    /// Builds the view for the current route.
    @ViewBuilder
    private var currentRoute: some View {
        switch router.route {
        case .splash:
            SplashView()
        case .welcome:
            WelcomeView(onContinueWithApple: {
                Task { await auth.signInWithApple(coordinator: appleSignInCoordinator,
                                                   router: router) }
            })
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
}

#Preview("AppRootView — AX5") {
    AppRootView()
        .environment(AppRouter())
        .environment(AuthStore())
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("AppRootView — Reduce Motion") {
    AppRootView()
        .environment(AppRouter())
        .environment(AuthStore())
        .environment(\.wbReduceMotion, true)
}
