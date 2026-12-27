//
//  AuthDestination.swift
//  wristband
//
//  Navigation destinations pushed from WelcomeView's NavigationStack.
//

import Foundation

enum AuthDestination: Hashable {
    /// Email sign-up and sign-in on one screen.
    case email
    /// A07 6-digit email verification (`V4Verify.dc.html`).
    case verify(email: String)
    /// A08 Forgot password (`V4Forgot.dc.html`).
    case forgotPassword(prefilledEmail: String)
}
