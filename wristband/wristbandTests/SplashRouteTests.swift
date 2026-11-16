//
//  SplashRouteTests.swift
//  wristbandTests
//
//  Swift Testing suite for F1-01 splash-screen routing acceptance criteria.
//  Spec: .pipeline/f1-splash-screen/spec.md — Testing Strategy, Unit tests.
//
//  Verifies AppRouter route decisions and SplashView hold constant.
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

    @Test("advanceFromSplash(isSignedIn: true) → .shell")
    func advanceSignedInGoesToShell() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true)
        #expect(router.route == .shell,
                "Signed-in user must land on .shell (AC-6)")
    }

    @Test("advanceFromSplash(isSignedIn: false) → .welcome")
    func advanceSignedOutGoesToWelcome() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: false)
        #expect(router.route == .welcome,
                "Signed-out user must land on .welcome (AC-6)")
    }

    @Test("advanceFromSplash is idempotent")
    func advanceIsIdempotent() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: false)
        router.advanceFromSplash(isSignedIn: false)
        #expect(router.route == .welcome,
                "Calling advanceFromSplash twice with the same arg must leave .route unchanged")
    }

    @Test("advanceFromSplash does nothing once past .splash")
    func advanceDoesNotLeaveShell() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true)   // → .shell
        router.advanceFromSplash(isSignedIn: false)  // must be ignored
        #expect(router.route == .shell,
                "guard route == .splash must prevent leaving .shell (review fix #2)")
    }

    // MARK: - SplashView hold constant

    @Test("SplashView.holdSeconds == 1.0")
    func holdSecondsIsOne() {
        #expect(SplashView.holdSeconds == 1.0,
                "holdSeconds is pinned so tweaks are deliberate (spec open question Q1)")
    }
}
