//
//  AuthStoreProfileTests.swift
//  wristbandTests
//
//  Swift Testing suite for F1-03 AuthStore profile-loading acceptance criteria.
//  Spec: .pipeline/f1-apple-signin/spec.md — Testing Strategy, AuthStoreProfileTests.
//
//  Verified with client == nil so no Supabase network calls are made.
//

import Testing
import Foundation
import Supabase
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("AuthStore profile loading")
struct AuthStoreProfileTests {

    // MARK: - Auth events

    @Test("Profile reload only when the user changes or the profile isn't loaded yet")
    func needsProfileReload() {
        let a = UUID(), b = UUID()
        #expect(AuthStore.needsProfileReload(from: a, to: a, isProfileLoaded: true) == false) // token refresh
        #expect(AuthStore.needsProfileReload(from: a, to: a, isProfileLoaded: false))         // first load
        #expect(AuthStore.needsProfileReload(from: a, to: b, isProfileLoaded: true))          // user switch
        #expect(AuthStore.needsProfileReload(from: a, to: nil, isProfileLoaded: true))        // signed out
        #expect(AuthStore.needsProfileReload(from: nil, to: a, isProfileLoaded: true))        // signed in
    }

    @Test("a failed profile read never asks for a username: picking one would replace the real name")
    func failedReadDoesNotAskForUsername() async throws {
        // Nothing listens on port 1, so the read fails at once.
        let client = SupabaseClient(supabaseURL: try #require(URL(string: "http://127.0.0.1:1")), supabaseKey: "test")
        let store = AuthStore(client: client)
        while !store.isProfileLoaded { try await Task.sleep(for: .milliseconds(5)) } // the client's first "signed out" event
        store.currentUser = User(id: UUID(), appMetadata: [:], userMetadata: [:], aud: "authenticated",
                                 createdAt: Date(), updatedAt: Date())
        #expect(store.needsUsername) // signed in, read fine, no name

        await store.ensureProfileLoaded()

        #expect(store.isProfileLoaded)
        #expect(store.profileLoadFailed)
        #expect(!store.needsUsername)
    }

    // MARK: - F9-01 onboarding

    @Test("AuthStore(client: nil).needsOnboarding is false")
    func needsOnboardingIsFalseWithNoClient() {
        #expect(AuthStore(client: nil).needsOnboarding == false)
    }

    @Test("beginOnboarding with no user writes nothing")
    func beginOnboardingWithoutUserWritesNothing() {
        let name = "AuthStoreProfileTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let store = AuthStore(client: nil, onboardingProgress: OnboardingProgressStore(defaults: defaults))
        store.beginOnboarding()
        #expect(defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix(OnboardingProgressStore.keyPrefix) } == false)
    }

    // MARK: - needsUsername when no client

    @Test("AuthStore(client: nil).needsUsername is false before ensureProfileLoaded")
    func needsUsernameIsFalseWithNoClient() {
        let store = AuthStore(client: nil)
        #expect(store.needsUsername == false,
                "needsUsername requires isSignedIn; a nil-client store is never signed in")
    }

    @Test("AuthStore(client: nil).needsUsername is false when currentUser is nil")
    func needsUsernameIsFalseWhenCurrentUserIsNil() {
        let store = AuthStore(client: nil)
        #expect(store.currentUser == nil)
        #expect(store.needsUsername == false,
                "needsUsername must be false when currentUser is nil (AC-10)")
    }

    // MARK: - ensureProfileLoaded with no client

    @Test("ensureProfileLoaded with nil client sets isProfileLoaded = true")
    func ensureProfileLoadedSetsLoadedWithNoClient() async {
        let store = AuthStore(client: nil)
        #expect(store.isProfileLoaded == false,
                "isProfileLoaded starts false")
        await store.ensureProfileLoaded()
        #expect(store.isProfileLoaded == true,
                "ensureProfileLoaded must set isProfileLoaded = true even with no client (AC-10)")
    }

    @Test("ensureProfileLoaded with nil client does not set lastError")
    func ensureProfileLoadedDoesNotErrorWithNoClient() async {
        let store = AuthStore(client: nil)
        await store.ensureProfileLoaded()
        #expect(store.lastError == nil,
                "ensureProfileLoaded with no client must not set lastError (no network attempt)")
    }

    @Test("needsUsername is false after ensureProfileLoaded with nil client")
    func needsUsernameIsFalseAfterLoadWithNoClient() async {
        let store = AuthStore(client: nil)
        await store.ensureProfileLoaded()
        #expect(store.needsUsername == false,
                "needsUsername must be false after a nil-client profile load (no current user)")
    }
}
