//
//  SignOutTests.swift
//  wristbandTests
//
//  Swift Testing suite for F1-05 sign-out acceptance criteria.
//  Spec: .pipeline/f1-sign-out/spec.md — Testing Strategy, SignOutTests.
//
//  Covers:
//    - AppRouter.returnToSplash() across all four starting routes
//    - AuthStore.signOut(router:) local-state reset (nil-client path only)
//
//  The signed-in branch of signOut (where client != nil) cannot be unit-tested
//  without a real SupabaseClient + user session. That branch is covered by
//  manual verification (spec steps 3–5). Same nil-client-only pattern as
//  AuthStoreSignedInTests.swift and AuthStoreProfileTests.swift.
//

import Testing
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("Sign out")
struct SignOutTests {

    // MARK: AppRouter.returnToSplash

    @Test("returnToSplash() from .shell → .splash")
    func returnFromShell() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true)   // → .shell
        router.returnToSplash()
        #expect(router.route == .splash)
    }

    @Test("returnToSplash() from .welcome → .splash")
    func returnFromWelcome() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: false)  // → .welcome
        router.returnToSplash()
        #expect(router.route == .splash)
    }

    @Test("returnToSplash() from .username → .splash")
    func returnFromUsername() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true, needsUsername: true)  // → .username
        router.returnToSplash()
        #expect(router.route == .splash)
    }

    @Test("returnToSplash() from .splash is a no-op")
    func returnFromSplash() {
        let router = AppRouter()
        // route is already .splash on a fresh AppRouter.
        router.returnToSplash()
        #expect(router.route == .splash)
    }

    // MARK: AuthStore.signOut(router:) — nil-client path only

    @Test("signOut with no client leaves lastError nil")
    func signOutNoClientNoError() async {
        let store = AuthStore(client: nil)
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true)   // .shell (artificial, no real session)
        await store.signOut(router: router)
        #expect(store.lastError == nil,
                "signOut must not surface the 'not configured' error (F1-03 reviewer fix)")
    }

    @Test("signOut with no client routes to .splash")
    func signOutNoClientRoutesToSplash() async {
        let store = AuthStore(client: nil)
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true)   // → .shell
        await store.signOut(router: router)
        #expect(router.route == .splash)
    }

    @Test("signOut clears currentUsername and resets isProfileLoaded")
    func signOutClearsProfileState() async {
        let store = AuthStore(client: nil)
        // Simulate a previous session having loaded a profile.
        store.currentUsername = "someone"
        store.isProfileLoaded = true
        store.lastError = "stale error"
        let router = AppRouter()
        await store.signOut(router: router)
        #expect(store.currentUsername == nil)
        #expect(store.isProfileLoaded == false,
                "isProfileLoaded must reset so the next session re-runs ensureProfileLoaded()")
        #expect(store.lastError == nil)
    }

    @Test("signOut resets isLoading on exit")
    func signOutResetsIsLoading() async {
        let store = AuthStore(client: nil)
        let router = AppRouter()
        await store.signOut(router: router)
        #expect(store.isLoading == false,
                "defer { isLoading = false } must leave isLoading false")
    }
}
