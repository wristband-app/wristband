//
//  AuthStoreSignedInTests.swift
//  wristbandTests
//
//  Swift Testing suite for F1-01 AuthStore.isSignedIn acceptance criteria.
//  Spec: .pipeline/f1-splash-screen/spec.md — Testing Strategy, AuthStoreSignedInTests.
//
//  Mocking a non-nil Supabase User is not possible without constructing internal SDK
//  types; the signed-in branch of isSignedIn is covered by SplashRouteTests
//  (advanceFromSplash with isSignedIn: true). Only the nil case is tested here.
//

import Testing
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("AuthStore isSignedIn")
struct AuthStoreSignedInTests {

    @Test("AuthStore with no client is not signed in")
    func noClientIsNotSignedIn() {
        let store = AuthStore(client: nil)
        #expect(store.isSignedIn == false,
                "AuthStore(client: nil) must not be signed in (AC-7, spec edge case 3)")
    }
}
