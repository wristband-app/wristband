//
//  AuthStoreGuestTests.swift
//  wristbandTests
//
//  Temporary Debug guest walkthrough: Continue as guest skips Apple sign-in
//  and lands in the shell. Isolated UserDefaults so other suites stay signed out.
//

import Foundation
import Testing
@testable import wristband

@MainActor
@Suite("AuthStore guest walkthrough")
struct AuthStoreGuestTests {

    private func isolatedDefaults() -> UserDefaults {
        let name = "wb.tests.guest.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("Continue as guest with no client signs in locally and opens the shell")
    func localGuestOpensShell() async {
        let defaults = isolatedDefaults()
        let store = AuthStore(client: nil, guestDefaults: defaults)
        let router = AppRouter()
        router.route = .welcome

        await store.continueAsGuest(router: router)

        #expect(store.isGuest)
        #expect(store.isSignedIn)
        #expect(store.needsUsername == false)
        #expect(store.needsOnboarding == false)
        #expect(store.needsAgeCheck == false)
        #expect(store.currentUsername == "guest")
        #expect(store.currentUserID == AuthStore.localGuestID)
        #expect(router.route == .shell)
        #expect(defaults.bool(forKey: AuthStore.guestDefaultsKey))
    }

    @Test("Sign out clears the local guest walkthrough")
    func signOutClearsGuest() async {
        let defaults = isolatedDefaults()
        let store = AuthStore(client: nil, guestDefaults: defaults)
        let router = AppRouter()
        router.route = .welcome
        await store.continueAsGuest(router: router)

        await store.signOut(router: router)

        #expect(store.isGuest == false)
        #expect(store.isSignedIn == false)
        #expect(router.route == .splash)
        #expect(defaults.bool(forKey: AuthStore.guestDefaultsKey) == false)
    }

    @Test("A stored local guest restores as signed in")
    func storedGuestRestores() {
        let defaults = isolatedDefaults()
        defaults.set(true, forKey: AuthStore.guestDefaultsKey)
        let store = AuthStore(client: nil, guestDefaults: defaults)
        #expect(store.isGuest)
        #expect(store.isSignedIn)
        #expect(store.currentUsername == "guest")
    }
}
