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
//  F1-05 will extend this router to support sign-out-returns-to-splash.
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
    /// | isSignedIn | needsUsername | route     |
    /// | false      | —             | .welcome  |
    /// | true       | true          | .username |
    /// | true       | false         | .shell    |
    ///
    /// This is the single decision point so it is unit-testable without SwiftUI.
    /// - Parameters:
    ///   - isSignedIn: Pass `auth.isSignedIn` at the moment the splash hold ends.
    ///   - needsUsername: Pass `auth.needsUsername`. Defaults to `false` so callers
    ///     compiled before F1-03 (and existing tests) continue to work.
    func advanceFromSplash(isSignedIn: Bool, needsUsername: Bool = false) {
        guard route == .splash else { return }
        if !isSignedIn {
            route = .welcome
        } else if needsUsername {
            route = .username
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
    /// - Parameter needsUsername: When `true`, routes to `.username`; otherwise `.shell`.
    func advanceAfterSignIn(needsUsername: Bool) {
        guard route == .welcome else { return }
        route = needsUsername ? .username : .shell
    }

    // F1-05: add `func returnToSplash()` for sign-out routing.
}
