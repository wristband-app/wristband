//
//  AppRouterAgeCheckTests.swift
//  wristbandTests
//
//  The age check runs after sign-in, before the username (AppRoute.ageCheck).
//

import Foundation
import Testing
@testable import wristband

@MainActor
@Suite("AppRouter age check")
struct AppRouterAgeCheckTests {

    private func router(at route: AppRoute) -> AppRouter {
        let router = AppRouter()
        router.route = route
        return router
    }

    @Test("sign-in: an unconfirmed user goes to the age check before the username")
    func signInAgeCheck() {
        let r = router(at: .welcome)
        r.advanceAfterSignIn(needsUsername: true, needsOnboarding: true, needsAgeCheck: true)
        #expect(r.route == .ageCheck)
    }

    @Test("sign-in: a confirmed user skips the check")
    func signInConfirmed() {
        let r = router(at: .welcome)
        r.advanceAfterSignIn(needsUsername: true, needsAgeCheck: false)
        #expect(r.route == .username)
    }

    @Test("launch: the age check comes before username and onboarding; signed out goes to welcome")
    func splash() {
        let r = router(at: .splash)
        r.advanceFromSplash(isSignedIn: true, needsUsername: true, needsOnboarding: true, needsAgeCheck: true)
        #expect(r.route == .ageCheck)

        let signedOut = router(at: .splash)
        signedOut.advanceFromSplash(isSignedIn: false, needsAgeCheck: true)
        #expect(signedOut.route == .welcome)
    }

    @Test("passing the check continues like a normal sign-in")
    func afterCheck() {
        let toUsername = router(at: .ageCheck)
        toUsername.advanceAfterAgeCheck(needsUsername: true, needsOnboarding: true)
        #expect(toUsername.route == .username)

        let toOnboarding = router(at: .ageCheck)
        toOnboarding.advanceAfterAgeCheck(needsUsername: false, needsOnboarding: true)
        #expect(toOnboarding.route == .onboarding)

        let toShell = router(at: .ageCheck)
        toShell.advanceAfterAgeCheck(needsUsername: false)
        #expect(toShell.route == .shell)
    }

    @Test("advancing from the age check is a no-op on any other route")
    func guarded() {
        let r = router(at: .shell)
        r.advanceAfterAgeCheck(needsUsername: true)
        #expect(r.route == .shell)
    }

    @Test("needsAgeCheck is false when signed out or already passed")
    func needsAgeCheck() {
        #expect(AuthStore(client: nil).needsAgeCheck == false)
        #expect(AuthStore.needsAgeCheck(isSignedIn: false, status: .unknown) == false)
        #expect(AuthStore.needsAgeCheck(isSignedIn: true, status: .passed) == false)
        #expect(AuthStore.needsAgeCheck(isSignedIn: true, status: .unknown))
        #expect(AuthStore.needsAgeCheck(isSignedIn: true, status: .tooYoung))
    }

    @Test("too young, then the next sign-in asks again; a pass doesn't")
    func retryAfterTooYoung() {
        let name = "AppRouterAgeCheckTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }
        let store = AgeGateStore(defaults: defaults)
        #expect(store.confirm(birthday: .now) == .tooYoung)
        let needsCheck = AuthStore.needsAgeCheck(isSignedIn: true, status: store.status)
        #expect(needsCheck)
        let r = router(at: .welcome)
        r.advanceAfterSignIn(needsUsername: true, needsAgeCheck: needsCheck)
        #expect(r.route == .ageCheck)

        let passed = AgeGateStore(defaults: defaults)
        #expect(passed.confirm(birthday: .distantPast) == .passed)
        #expect(AuthStore.needsAgeCheck(isSignedIn: true, status: passed.status) == false)
    }
}
