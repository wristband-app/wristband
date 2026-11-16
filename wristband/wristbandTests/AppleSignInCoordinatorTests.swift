//
//  AppleSignInCoordinatorTests.swift
//  wristbandTests
//
//  Swift Testing suite for F1-03 AppleSignInCoordinator error mapping.
//  Spec: .pipeline/f1-apple-signin/spec.md — Testing Strategy, AppleSignInCoordinatorTests.
//
//  The coordinator's `start()` path requires a real UI and Apple credentials, so it cannot
//  run in CI. These tests cover the internal `mapError(_:)` static function instead.
//
//  Verified via @testable import and the internal `mapError(_:)` static func.
//

import AuthenticationServices
import Testing
@testable import wristband

// MARK: - Suite

@Suite("AppleSignInCoordinator error mapping")
struct AppleSignInCoordinatorTests {

    // MARK: - Canceled mapping

    @Test("mapError maps ASAuthorizationError.canceled to .canceled")
    func mapsCanceledError() throws {
        let canceledError = ASAuthorizationError(.canceled)
        let result = AppleSignInCoordinator.mapError(canceledError)
        guard case .canceled = result else {
            Issue.record("Expected .canceled, got \(result)")
            return
        }
    }

    // MARK: - Non-cancel ASAuthorizationError mapping

    @Test("mapError maps ASAuthorizationError.failed to .authorization(_)")
    func mapsFailedAuthError() throws {
        let failedError = ASAuthorizationError(.failed)
        let result = AppleSignInCoordinator.mapError(failedError)
        guard case .authorization = result else {
            Issue.record("Expected .authorization(_), got \(result)")
            return
        }
    }

    @Test("mapError wraps any non-ASAuthorizationError in .authorization(_)")
    func mapsArbitraryError() throws {
        let arbitrary = NSError(domain: "TestDomain", code: 42, userInfo: nil)
        let result = AppleSignInCoordinator.mapError(arbitrary)
        guard case .authorization = result else {
            Issue.record("Expected .authorization(_), got \(result)")
            return
        }
    }

    @Test("mapError preserves the original error in .authorization(_)")
    func mapsPreservesOriginalError() throws {
        let original = NSError(domain: "TestDomain", code: 99, userInfo: nil)
        let result = AppleSignInCoordinator.mapError(original)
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
