//
//  AppRoute.swift
//  wristband
//
//  App-level route enum. Pure value type — no SwiftUI import needed.
//  Owned by AppRouter and consumed by AppRootView.
//
//  F1-01: splash → welcome (signed out) or shell (signed in).
//  F1-03: adds .username for first-time Apple sign-in users (no username yet).
//  F1-05 will add sign-out-returns-to-splash behavior.
//

/// The six top-level routes of the app.
///
/// Route transitions:
///  - `.splash` auto-advances after `SplashView.holdSeconds`.
///  - `.welcome` is shown when no session exists.
///  - `.ageCheck` is shown to a signed-in user who hasn't confirmed their age (fresh sign-in, or next launch).
///  - `.username` is shown when signed in but `profiles.username` is NULL (first-time Apple sign-in).
///  - `.onboarding` is shown to a brand-new account after it picks a username (F9).
///  - `.shell` is shown when signed in with a username set and onboarding finished.
enum AppRoute: Equatable, Hashable {
    /// A00 Splash — shown on cold launch for SplashView.holdSeconds, then advances.
    case splash
    /// A04 Welcome — shown when the user has no active session.
    case welcome
    /// Minimum-age check, right after sign-in and before the username. Skipped once confirmed.
    case ageCheck
    /// A09 Username — shown when signed in but no username has been chosen yet.
    /// F1-04 replaces the placeholder `UsernameView` with the real username-picker.
    case username
    /// Onboarding flow (F9): intro slides, then later steps. Shown once per new account.
    case onboarding
    /// App shell — the native tab bar (RootView). Shown when signed in with a username.
    case shell
}
