//
//  AppleIdentityToken.swift
//  wristband
//
//  Plain value type that carries the Apple ID token and the raw (unhashed) nonce
//  from AppleSignInSupport.extractIdentityToken to AuthStore.completeAppleSignIn.
//
//  F1-03: Apple sign-in wiring.
//

/// The Apple identity token and its matching raw nonce, returned by
/// `AppleSignInSupport.extractIdentityToken(from:rawNonce:)` on a successful Apple ID authorization.
///
/// Both values are required when exchanging the Apple credential for a Supabase
/// session via `signInWithIdToken(credentials:)`.
struct AppleIdentityToken {
    /// The JWT identity token issued by Apple.
    let idToken: String
    /// The unhashed nonce. Must match the SHA-256 nonce sent in the original
    /// `ASAuthorizationAppleIDRequest`.
    let rawNonce: String
}
