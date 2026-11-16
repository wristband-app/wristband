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
//  F1-05 will extend this router to support sign-out-returns-to-splash.
//

import Observation

/// App-level router. Holds the current top-level route and the logic
/// for advancing past the splash screen.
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
    /// This is the single decision point so it is unit-testable without SwiftUI.
    /// - Parameter isSignedIn: Pass `auth.isSignedIn` at the moment the splash hold ends.
    func advanceFromSplash(isSignedIn: Bool) {
        guard route == .splash else { return }
        route = isSignedIn ? .shell : .welcome
    }
    // F1-05: add `func returnToSplash()` for sign-out routing.
}
