//
//  AppRoute.swift
//  wristband
//
//  App-level route enum. Pure value type — no SwiftUI import needed.
//  Owned by AppRouter and consumed by AppRootView.
//
//  F1-01: splash → welcome (signed out) or shell (signed in).
//  F1-05 will add sign-out-returns-to-splash behavior.
//

/// The three top-level routes of the app.
enum AppRoute: Equatable, Hashable {
    /// A00 Splash — shown on cold launch for SplashView.holdSeconds, then advances.
    case splash
    /// A04 Welcome — shown when the user has no active session. F1-02 replaces the placeholder.
    case welcome
    /// App shell — the floating-pill tab bar (RootView). Shown when signed in.
    case shell
}
