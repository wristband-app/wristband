//
//  AuthDestination.swift
//  wristband
//
//  Navigation destinations pushed from WelcomeView's NavigationStack.
//

import Foundation

enum AuthDestination: Hashable {
    /// A05 Email sign-up (`V4SignUp.dc.html`).
    case signUp
    /// A06 Email sign-in (`V4SignIn.dc.html`).
    case signIn
    /// A07 6-digit email verification (`V4Verify.dc.html`).
    case verify(email: String)
    /// A08 Forgot password (`V4Forgot.dc.html`).
    case forgotPassword(prefilledEmail: String)
}
