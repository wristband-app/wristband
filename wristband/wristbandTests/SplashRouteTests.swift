//
//  SplashRouteTests.swift
//  wristbandTests
//
//  The router starts at splash and never leaves a later route through it.
//

import Testing
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("Splash routing")
struct SplashRouteTests {

    // MARK: - Initial state

    @Test("AppRouter starts at .splash")
    func routerStartsAtSplash() {
        let router = AppRouter()
        #expect(router.route == .splash,
                "Fresh AppRouter must start at .splash (F1-01 spec, Architecture section)")
    }

    // MARK: - advanceFromSplash decisions

    @Test("advanceFromSplash does nothing once past .splash")
    func advanceDoesNotLeaveShell() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true)   // → .shell
        router.advanceFromSplash(isSignedIn: false)  // must be ignored
        #expect(router.route == .shell,
                "guard route == .splash must prevent leaving .shell (review fix #2)")
    }
}
