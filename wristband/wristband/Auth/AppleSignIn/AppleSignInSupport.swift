//
//  AppleSignInSupport.swift
//  wristband
//
//  Pure namespace for Apple Sign In error mapping and identity token extraction.
//  Replaces AppleSignInCoordinator; retains only the pure, side-effect-free pieces.
//
//  F1-03b: native Sign in with Apple button.
//
//  Public surface:
//    enum SignInError
//    static func mapError(_:) -> SignInError
//    static func extractIdentityToken(from:rawNonce:) -> AppleIdentityToken   (throws)
//

import AuthenticationServices

// MARK: - AppleSignInSupport

/// Pure namespace for Apple Sign In helper functions.
///
/// No instances; no stored state. All members are static.
enum AppleSignInSupport {

    // MARK: - Errors

    /// Errors from the Apple sign-in flow.
    enum SignInError: Error {
        /// The user cancelled the Apple ID sheet. No UI response required.
        case canceled
        /// The Apple credential arrived without an identity token.
        case missingIdentityToken
        /// An authorization or system error from the system.
        case authorization(Error)
    }

    // MARK: - Error mapping

    /// Maps an arbitrary error from the sign-in result to `SignInError`.
    ///
    /// An `ASAuthorizationError.canceled` becomes `.canceled`; everything else is
    /// wrapped in `.authorization(_)`.
    static func mapError(_ error: Error) -> SignInError {
        if let authError = error as? ASAuthorizationError,
           authError.code == .canceled {
            return .canceled
        }
        return .authorization(error)
    }

    // MARK: - Token extraction

    /// Extracts an `AppleIdentityToken` from a successful `ASAuthorization`.
    ///
    /// - Parameters:
    ///   - authorization: The successful authorization from the native sign-in button.
    ///   - rawNonce: The unhashed nonce used when the request was configured.
    /// - Throws: `SignInError.missingIdentityToken` when the credential or token is absent.
    static func extractIdentityToken(
        from authorization: ASAuthorization,
        rawNonce: String
    ) throws -> AppleIdentityToken {
        guard
            let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
            let tokenData = credential.identityToken,
            let idToken = String(data: tokenData, encoding: .utf8)
        else {
            throw SignInError.missingIdentityToken
        }
        return AppleIdentityToken(idToken: idToken, rawNonce: rawNonce)
    }
}
