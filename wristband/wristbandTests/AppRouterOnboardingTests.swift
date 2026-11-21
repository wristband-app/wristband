//
//  AppRouterOnboardingTests.swift
//  wristbandTests
//
//  F9-01: router decision table for `.onboarding`.
//

import Testing
@testable import wristband

@MainActor
@Suite("AppRouter onboarding")
struct AppRouterOnboardingTests {

    private func router(at route: AppRoute) -> AppRouter {
        let router = AppRouter()
        router.route = route
        return router
    }

    @Test("splash: needsOnboarding routes to onboarding")
    func splashOnboarding() {
        let r = router(at: .splash)
        r.advanceFromSplash(isSignedIn: true, needsUsername: false, needsOnboarding: true)
        #expect(r.route == .onboarding)
    }

    @Test("splash: needsUsername beats needsOnboarding")
    func splashUsernameWins() {
        let r = router(at: .splash)
        r.advanceFromSplash(isSignedIn: true, needsUsername: true, needsOnboarding: true)
        #expect(r.route == .username)
    }

    @Test("splash: signed out ignores needsOnboarding")
    func splashSignedOut() {
        let r = router(at: .splash)
        r.advanceFromSplash(isSignedIn: false, needsUsername: false, needsOnboarding: true)
        #expect(r.route == .welcome)
    }

    @Test("splash: default is shell")
    func splashDefault() {
        let r = router(at: .splash)
        r.advanceFromSplash(isSignedIn: true)
        #expect(r.route == .shell)
    }

    @Test("sign-in: onboarding, username-wins and default")
    func signIn() {
        let a = router(at: .welcome)
        a.advanceAfterSignIn(needsUsername: false, needsOnboarding: true)
        #expect(a.route == .onboarding)
        let b = router(at: .welcome)
        b.advanceAfterSignIn(needsUsername: true, needsOnboarding: true)
        #expect(b.route == .username)
        let c = router(at: .welcome)
        c.advanceAfterSignIn(needsUsername: false)
        #expect(c.route == .shell)
    }

    @Test("username set: onboarding vs default shell")
    func usernameSet() {
        let a = router(at: .username)
        a.advanceAfterUsernameSet(needsOnboarding: true)
        #expect(a.route == .onboarding)
        let b = router(at: .username)
        b.advanceAfterUsernameSet()
        #expect(b.route == .shell)
    }

    @Test("finishOnboarding only moves onboarding to shell")
    func finish() {
        let a = router(at: .onboarding)
        a.finishOnboarding()
        #expect(a.route == .shell)
        for route in [AppRoute.splash, .welcome, .username, .shell] {
            let r = router(at: route)
            r.finishOnboarding()
            #expect(r.route == route)
        }
    }

    @Test("returnToSplash works from onboarding")
    func returnToSplash() {
        let r = router(at: .onboarding)
        r.returnToSplash()
        #expect(r.route == .splash)
    }
}
