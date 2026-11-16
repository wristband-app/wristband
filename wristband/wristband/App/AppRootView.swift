//
//  AppRootView.swift
//  wristband
//
//  Top-level SwiftUI root hosted by wristbandApp. Reads AppRouter from the
//  environment and switches between the three app-level routes:
//    .splash   → SplashView
//    .welcome  → WelcomeView (F1-02; F1-03 wires the real Apple sign-in action)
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
/// Requires `AppRouter` and `AuthStore` in the SwiftUI environment.
/// Both are injected by `wristbandApp`.
struct AppRootView: View {

    // MARK: - Environment

    @Environment(AppRouter.self) private var router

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
        case .splash:   SplashView()
        case .welcome:  WelcomeView()  // F1-02: real Welcome screen; F1-03 wires onContinueWithApple
        case .shell:    RootView()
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
