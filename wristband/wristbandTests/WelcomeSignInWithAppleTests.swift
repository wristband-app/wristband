//
//  WelcomeSignInWithAppleTests.swift
//  wristbandTests
//
//  Swift Testing suite for F1-03b native Sign in with Apple integration.
//  Spec: .pipeline/siwa-native-button/spec.md — Testing Strategy, WelcomeSignInWithAppleTests.
//
//  All tests use AuthStore(client: nil) so no Supabase network calls are made.
//
//  `pendingRawNonce` is an internal property accessed via @testable import.
//

import AuthenticationServices
import Testing
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("WelcomeView Sign in with Apple integration")
struct WelcomeSignInWithAppleTests {

    // MARK: - WelcomeView construction

    @Test("WelcomeView can be constructed with zero arguments")
    func welcomeViewHasNoRequiredArguments() {
        // Compile-time proof: WelcomeView() builds without arguments.
        // onContinueWithApple was removed in F1-03b; auth and router come from environment.
        _ = WelcomeView()
    }

    // MARK: - configureAppleRequest

    @Test("configureAppleRequest sets requestedScopes and nonce, stores pendingRawNonce")
    func configureAppleRequestPopulatesRequest() {
        let store = AuthStore(client: nil)
        let request = ASAuthorizationAppleIDProvider().createRequest()

        store.configureAppleRequest(request)

        // Scopes: both .email and .fullName must be present.
        let scopes = request.requestedScopes ?? []
        #expect(scopes.contains(.email),
                "configureAppleRequest must request .email scope")
        #expect(scopes.contains(.fullName),
                "configureAppleRequest must request .fullName scope")

        // Nonce: 64-character lowercase hex SHA-256.
        let nonce = request.nonce ?? ""
        #expect(nonce.count == 64,
                "request.nonce must be a 64-character SHA-256 hex digest, got \(nonce.count) chars")
        let hexCharset = CharacterSet(charactersIn: "0123456789abcdef")
        #expect(nonce.unicodeScalars.allSatisfy { hexCharset.contains($0) },
                "request.nonce must be lowercase hex")

        // Raw nonce: stored and 32 characters long.
        #expect(store.pendingRawNonce != nil,
                "configureAppleRequest must store a non-nil pendingRawNonce")
        #expect(store.pendingRawNonce?.count == 32,
                "pendingRawNonce must be 32 characters (default makeRawNonce length)")

        // Button disabled from request start so a second tap can't swap the nonce.
        #expect(store.isLoading == true)
    }

    // MARK: - completeAppleSignIn — cancel

    @Test("completeAppleSignIn with .canceled is silent: no lastError, pendingRawNonce cleared")
    func canceledCompletionIsSilent() async {
        let store = AuthStore(client: nil)
        let router = AppRouter()
        // Pre-seed a nonce to verify it is cleared even on cancel.
        store.pendingRawNonce = "seeded-nonce"

        await store.completeAppleSignIn(
            result: .failure(ASAuthorizationError(.canceled)),
            router: router
        )

        #expect(store.lastError == nil,
                "A .canceled completion must not set lastError (AC-7)")
        #expect(store.pendingRawNonce == nil,
                "pendingRawNonce must be cleared on cancel (AC-13)")
        #expect(router.route == .splash,
                "A .canceled completion must not advance the router")
    }

    // MARK: - completeAppleSignIn — generic error

    @Test("completeAppleSignIn with a non-cancel error sets lastError and clears pendingRawNonce")
    func genericErrorSetsLastError() async {
        let store = AuthStore(client: nil)
        let router = AppRouter()
        store.pendingRawNonce = "seeded-nonce"
        let arbitraryError = NSError(domain: "TestDomain", code: 42, userInfo: nil)

        await store.completeAppleSignIn(
            result: .failure(arbitraryError),
            router: router
        )

        #expect(store.lastError == "We couldn't sign you in. Please try again.",
                "A non-cancel error must set lastError with the standard copy (AC-8)")
        #expect(store.pendingRawNonce == nil,
                "pendingRawNonce must be cleared on error (AC-13)")
        #expect(router.route == .splash,
                "A non-cancel error must not advance the router")
    }

    // MARK: - isLoading reset

    @Test("completeAppleSignIn always resets isLoading to false on return")
    func isLoadingResetAfterCancel() async {
        let store = AuthStore(client: nil)
        let router = AppRouter()

        await store.completeAppleSignIn(
            result: .failure(ASAuthorizationError(.canceled)),
            router: router
        )

        #expect(store.isLoading == false,
                "isLoading must be false after completeAppleSignIn returns (AC-9)")
    }
}
