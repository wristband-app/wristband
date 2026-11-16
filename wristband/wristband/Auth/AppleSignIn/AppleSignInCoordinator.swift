//
//  AppleSignInCoordinator.swift
//  wristband
//
//  @MainActor @Observable coordinator that wraps ASAuthorizationController in an
//  async/await interface.
//
//  F1-03: Apple sign-in wiring.
//
//  Public surface:
//    func start() async throws -> AppleIdentityToken
//
//  Internal:
//    enum AppleSignInError
//    static func mapError(_:) -> AppleSignInError   (exposed for unit tests via @testable)
//
//  Presentation anchor: resolved from the foreground-active UIWindowScene's keyWindow.
//  Fallback: a zero-size offscreen UIWindow (should never occur in a running app).
//
//  Re-entry guard: a second call to start() while one is in-flight throws an
//  .authorization error. AuthStore swallows this silently.
//

import AuthenticationServices
import OSLog
import UIKit

private let logger = Logger(subsystem: "com.wristband.wristband", category: "AppleSignIn")

// MARK: - AppleSignInCoordinator

@MainActor
@Observable
final class AppleSignInCoordinator: NSObject {

    // MARK: - Errors

    /// Errors that the coordinator can surface via `start()`.
    enum AppleSignInError: Error {
        /// The user cancelled the Apple ID sheet. No UI response required.
        case canceled
        /// The Apple credential arrived without an identity token.
        case missingIdentityToken
        /// An authorization or system error from `ASAuthorizationController`.
        case authorization(Error)
    }

    // MARK: - Private state

    // Retained while a sign-in is in-flight; nil otherwise.
    private var currentContinuation: CheckedContinuation<AppleIdentityToken, Error>?
    // Raw nonce stored only during an in-flight request. Never logged.
    private var currentRawNonce: String?
    // Presentation anchor captured on the main actor before handing off to the system.
    // nonisolated(unsafe) because presentationAnchor(for:) is called on the main thread
    // from an ObjC delegate — safe, but Swift cannot statically verify actor isolation.
    nonisolated(unsafe) private var cachedPresentationAnchor: ASPresentationAnchor?
    // Retained for the lifetime of the in-flight request; a local var would be
    // released immediately after performRequests() returns.
    private var currentController: ASAuthorizationController?

    // MARK: - Public API

    /// Presents the native Apple ID sheet and returns the identity token + raw nonce on success.
    ///
    /// Throws `AppleSignInError.canceled` when the user dismisses the sheet.
    /// Throws `AppleSignInError.missingIdentityToken` when Apple returns a credential
    /// without a token (rare; indicates misconfigured credentials).
    /// Throws `AppleSignInError.authorization(_)` for any other error.
    ///
    /// - Precondition: Only one call may be in-flight at a time. A second overlapping
    ///   call throws `.authorization` immediately.
    func start() async throws -> AppleIdentityToken {
        guard currentContinuation == nil else {
            throw AppleSignInError.authorization(
                NSError(
                    domain: "AppleSignInCoordinator",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Sign-in already in progress"]
                )
            )
        }

        var rng = SystemRandomNumberGenerator()
        let rawNonce = AppleNonce.makeRawNonce(rng: &rng)
        let hashedNonce = AppleNonce.sha256Hex(rawNonce)
        currentRawNonce = rawNonce
        cachedPresentationAnchor = resolveKeyWindow()

        let provider = ASAuthorizationAppleIDProvider()
        let request = provider.createRequest()
        request.requestedScopes = [.email, .fullName]
        request.nonce = hashedNonce

        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        currentController = controller

        return try await withCheckedThrowingContinuation { continuation in
            currentContinuation = continuation
            controller.performRequests()
        }
    }

    // MARK: - Internal error mapper (exposed for unit tests via @testable import)

    /// Maps an error from `ASAuthorizationController` to `AppleSignInError`.
    ///
    /// A `ASAuthorizationError.canceled` becomes `.canceled`; everything else is
    /// wrapped in `.authorization(_)`.
    ///
    /// `nonisolated` because it is a pure mapping function with no access to actor-isolated
    /// state; this also allows unit tests to call it without an `await`.
    nonisolated static func mapError(_ error: Error) -> AppleSignInError {
        if let authError = error as? ASAuthorizationError,
           authError.code == .canceled {
            return .canceled
        }
        return .authorization(error)
    }

    // MARK: - Private helpers

    private func resolveKeyWindow() -> ASPresentationAnchor {
        for scene in UIApplication.shared.connectedScenes {
            if let windowScene = scene as? UIWindowScene,
               windowScene.activationState == .foregroundActive,
               let window = windowScene.keyWindow {
                return window
            }
        }
        logger.warning("AppleSignInCoordinator: no foreground scene found, using fallback window")
        let fallback = UIWindow(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        return fallback
    }
}

// MARK: - ASAuthorizationControllerDelegate

extension AppleSignInCoordinator: ASAuthorizationControllerDelegate {

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard let continuation = currentContinuation else { return }
        currentContinuation = nil
        currentController = nil

        guard
            let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
            let tokenData = credential.identityToken,
            let idToken = String(data: tokenData, encoding: .utf8),
            let rawNonce = currentRawNonce
        else {
            currentRawNonce = nil
            continuation.resume(throwing: AppleSignInError.missingIdentityToken)
            return
        }
        currentRawNonce = nil

        continuation.resume(returning: AppleIdentityToken(idToken: idToken, rawNonce: rawNonce))
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        guard let continuation = currentContinuation else { return }
        currentContinuation = nil
        currentController = nil
        currentRawNonce = nil
        // Log only the error code, never credential data.
        if let authError = error as? ASAuthorizationError {
            logger.error("Apple sign-in failed: code \(authError.code.rawValue)")
        } else {
            logger.error("Apple sign-in failed with non-auth error")
        }
        continuation.resume(throwing: Self.mapError(error))
    }
}

// MARK: - ASAuthorizationControllerPresentationContextProviding

extension AppleSignInCoordinator: ASAuthorizationControllerPresentationContextProviding {

    nonisolated func presentationAnchor(
        for controller: ASAuthorizationController
    ) -> ASPresentationAnchor {
        // cachedPresentationAnchor is set on the MainActor in start() before the
        // controller is created. The ObjC runtime calls this on the main thread, so
        // the read is safe even though Swift cannot statically verify it.
        cachedPresentationAnchor ?? UIWindow()
    }
}
