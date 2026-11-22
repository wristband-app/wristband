//
//  AppRouter.swift
//  wristband
//
//  App-level router. Owns the current route and the advance decision.
//  Injected into the SwiftUI environment at the app root.
//
//  No SwiftUI import — this type only depends on AppRoute so it is
//  fully testable in isolation.
//
//  F1-03: adds `needsUsername` parameter to advanceFromSplash and
//         adds advanceAfterSignIn(needsUsername:) for post-Apple-sign-in routing.
//  F1-04: adds advanceAfterUsernameSet() for the username → shell transition.
//  F1-05: adds returnToSplash() so sign-out can return to the splash screen.
//  Launch: adds the .ageCheck route between sign-in and the username.
//  F9-01: adds the .onboarding route (needsOnboarding params default to false) and finishOnboarding().
//

import Observation

/// App-level router. Holds the current top-level route and the logic
/// for advancing between top-level routes.
///
/// Inject via `.environment(router)` at the app root and read with
/// `@Environment(AppRouter.self)` in child views.
@MainActor
@Observable
final class AppRouter {

    /// The currently active route. Views observe this directly.
    var route: AppRoute = .splash

    // MARK: - Navigation

    /// Advances from the splash to the appropriate next route.
    ///
    /// Decision table:
    /// | isSignedIn | needsUsername | needsOnboarding | route       |
    /// | false      | —             | —               | .welcome    |
    /// | true       | —             | —               | .ageCheck when needsAgeCheck |
    /// | true       | true          | —               | .username   |
    /// | true       | false         | true            | .onboarding |
    /// | true       | false         | false           | .shell      |
    ///
    /// This is the single decision point so it is unit-testable without SwiftUI.
    /// - Parameters:
    ///   - isSignedIn: Pass `auth.isSignedIn` at the moment the splash hold ends.
    ///   - needsUsername: Pass `auth.needsUsername`. Defaults to `false` so callers
    ///     compiled before F1-03 (and existing tests) continue to work.
    ///   - needsOnboarding: Pass `auth.needsOnboarding`. Defaults to `false`.
    func advanceFromSplash(
        isSignedIn: Bool, needsUsername: Bool = false, needsOnboarding: Bool = false, needsAgeCheck: Bool = false
    ) {
        guard route == .splash else { return }
        if !isSignedIn {
            route = .welcome
        } else if needsAgeCheck {
            route = .ageCheck
        } else if needsUsername {
            route = .username
        } else if needsOnboarding {
            route = .onboarding
        } else {
            route = .shell
        }
    }

    /// Advances after a successful Apple sign-in, transitioning from `.welcome`.
    ///
    /// Only transitions when the current route is `.welcome`; a no-op otherwise
    /// (defensive: prevents overwriting `.shell` or `.username` if entered via
    /// a different path).
    ///
    /// - Parameters:
    ///   - needsUsername: When `true`, routes to `.username` (beats `needsOnboarding`).
    ///   - needsOnboarding: When `true` and a username exists, routes to `.onboarding`; otherwise `.shell`.
    func advanceAfterSignIn(needsUsername: Bool, needsOnboarding: Bool = false, needsAgeCheck: Bool = false) {
        guard route == .welcome else { return }
        if needsAgeCheck {
            route = .ageCheck
        } else if needsUsername {
            route = .username
        } else {
            route = needsOnboarding ? .onboarding : .shell
        }
    }

    /// Advances from the age check once the user is confirmed old enough, to the same place a
    /// sign-in without the check would have gone. No-op unless the route is `.ageCheck`.
    func advanceAfterAgeCheck(needsUsername: Bool, needsOnboarding: Bool = false) {
        guard route == .ageCheck else { return }
        if needsUsername {
            route = .username
        } else {
            route = needsOnboarding ? .onboarding : .shell
        }
    }

    /// Advances from the username screen after a username is saved: to `.onboarding`
    /// when `needsOnboarding`, otherwise the main shell.
    ///
    /// No-op unless the current route is `.username`; prevents overwriting any other
    /// route if called from a stale async context.
    func advanceAfterUsernameSet(needsOnboarding: Bool = false) {
        guard route == .username else { return }
        route = needsOnboarding ? .onboarding : .shell
    }

    /// Leaves onboarding for the shell. No-op unless the current route is `.onboarding`.
    func finishOnboarding() {
        guard route == .onboarding else { return }
        route = .shell
    }

    /// Resets the app to the splash screen. Used by sign-out.
    ///
    /// Unconditional: any route may return to splash. The splash's own
    /// `advanceFromSplash` logic then re-decides the next route based on
    /// the current (now-cleared) `AuthStore` state.
    func returnToSplash() {
        route = .splash
    }
}
