//
//  AppleSignInSupportTests.swift
//  wristbandTests
//
//  Swift Testing suite for F1-03b AppleSignInSupport error mapping.
//  Spec: .pipeline/siwa-native-button/spec.md — Testing Strategy, AppleSignInSupportTests.
//
//  Replaces AppleSignInCoordinatorTests.swift.
//
//  `extractIdentityToken(from:rawNonce:)` requires a real `ASAuthorization` with an
//  `ASAuthorizationAppleIDCredential`, which is not publicly constructible in tests.
//  That path is accepted as a test gap; see spec Open Questions 3.
//
//  All four `mapError` tests are retained, re-pointed to `AppleSignInSupport`.
//

import AuthenticationServices
import Testing
@testable import wristband

// MARK: - Suite

@Suite("AppleSignInSupport error mapping")
struct AppleSignInSupportTests {

    // MARK: - Canceled mapping

    @Test("mapError maps ASAuthorizationError.canceled to .canceled")
    func mapsCanceledError() throws {
        let canceledError = ASAuthorizationError(.canceled)
        let result = AppleSignInSupport.mapError(canceledError)
        guard case .canceled = result else {
            Issue.record("Expected .canceled, got \(result)")
            return
        }
    }

    // MARK: - Non-cancel ASAuthorizationError mapping

    @Test("mapError maps ASAuthorizationError.failed to .authorization(_)")
    func mapsFailedAuthError() throws {
        let failedError = ASAuthorizationError(.failed)
        let result = AppleSignInSupport.mapError(failedError)
        guard case .authorization = result else {
            Issue.record("Expected .authorization(_), got \(result)")
            return
        }
    }

    @Test("mapError wraps any non-ASAuthorizationError in .authorization(_)")
    func mapsArbitraryError() throws {
        let arbitrary = NSError(domain: "TestDomain", code: 42, userInfo: nil)
        let result = AppleSignInSupport.mapError(arbitrary)
        guard case .authorization = result else {
            Issue.record("Expected .authorization(_), got \(result)")
            return
        }
    }

    @Test("mapError preserves the original error in .authorization(_)")
    func mapsPreservesOriginalError() throws {
        let original = NSError(domain: "TestDomain", code: 99, userInfo: nil)
        let result = AppleSignInSupport.mapError(original)
        if case .authorization(let wrapped) = result {
            let wrappedNS = wrapped as NSError
            #expect(wrappedNS.domain == "TestDomain",
                    ".authorization must wrap the original error unchanged")
            #expect(wrappedNS.code == 99,
                    ".authorization must preserve the original error code")
        } else {
            Issue.record("Expected .authorization(_), got \(result)")
        }
    }
}
