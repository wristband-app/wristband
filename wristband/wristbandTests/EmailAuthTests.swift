//
//  EmailAuthTests.swift
//  wristbandTests
//
//  Swift Testing suite for email/password/OTP validation, AuthDeepLink parsing,
//  and AuthStore email/Google/account-update behavior with nil client.
//

import AuthenticationServices
import Foundation
import Testing
@testable import wristband

// MARK: - Validation tests

@Suite("EmailAuthValidation")
struct EmailAuthValidationTests {

    @Test("normalizeEmail trims whitespace and lowercases")
    func normalizeEmail() {
        #expect(EmailAuthValidation.normalizeEmail("  Jordan@UAlberta.CA \n") == "jordan@ualberta.ca")
    }

    @Test("isValidEmail accepts standard addresses",
          arguments: [
            "jordan@ualberta.ca",
            "user+tag@sub.domain.co",
            "  a.b_c@example.com  ",
          ])
    func validEmails(email: String) {
        #expect(EmailAuthValidation.isValidEmail(email))
    }

    @Test("isValidEmail rejects malformed addresses",
          arguments: [
            "",
            "jordan",
            "jordan@",
            "@ualberta.ca",
            "jordan@localhost",
            "jordan@ualberta.c",
            "jordan..a@ualberta.ca",
            "jordan@ualberta..ca",
            "jor dan@ualberta.ca",
            ".jordan@ualberta.ca",
          ])
    func invalidEmails(email: String) {
        #expect(!EmailAuthValidation.isValidEmail(email))
    }

    @Test("PasswordValidation requires 8+ chars and at least one digit")
    func passwordValidation() {
        let tooShort = PasswordValidation.evaluate("encore7")
        #expect(!tooShort.hasMinLength)
        #expect(tooShort.hasNumber)
        #expect(!tooShort.isValid)

        let noDigit = PasswordValidation.evaluate("encoreencore")
        #expect(noDigit.hasMinLength)
        #expect(!noDigit.hasNumber)
        #expect(!noDigit.isValid)

        let valid = PasswordValidation.evaluate("encore77")
        #expect(valid.hasMinLength)
        #expect(valid.hasNumber)
        #expect(valid.isValid)
    }

    @Test("sanitizeOTP strips non-digits and caps at 6")
    func sanitizeOTP() {
        #expect(EmailAuthValidation.sanitizeOTP("48-17 9200") == "481792")
        #expect(EmailAuthValidation.sanitizeOTP("abc12") == "12")
        #expect(EmailAuthValidation.isValidOTP("481792"))
        #expect(!EmailAuthValidation.isValidOTP("48179"))
        #expect(!EmailAuthValidation.isValidOTP("48179a"))
    }

    @Test("isWebAuthCancellation detects ASWebAuthenticationSessionError.canceledLogin")
    func webAuthCancelDetection() {
        let canceled = NSError(
            domain: ASWebAuthenticationSessionErrorDomain,
            code: ASWebAuthenticationSessionError.canceledLogin.rawValue
        )
        let other = NSError(domain: "OtherDomain", code: 1)

        #expect(EmailAuthValidation.isWebAuthCancellation(canceled))
        #expect(!EmailAuthValidation.isWebAuthCancellation(other))
    }

    @Test("friendlyErrorMessage maps common Supabase auth errors")
    func friendlyErrorMapping() {
        let invalidCreds = NSError(domain: "Auth", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid login credentials"])
        #expect(EmailAuthValidation.friendlyErrorMessage(for: invalidCreds, fallback: "fallback") == "Incorrect email or password.")

        let unconfirmed = NSError(domain: "Auth", code: 400, userInfo: [NSLocalizedDescriptionKey: "Email not confirmed"])
        #expect(EmailAuthValidation.isEmailNotConfirmed(unconfirmed))
        #expect(EmailAuthValidation.friendlyErrorMessage(for: unconfirmed, fallback: "fallback") == "Confirm your email address before signing in.")

        let exists = NSError(domain: "Auth", code: 422, userInfo: [NSLocalizedDescriptionKey: "User already registered"])
        #expect(EmailAuthValidation.friendlyErrorMessage(for: exists, fallback: "fallback") == "An account with this email already exists. Try signing in.")

        let rateLimit = NSError(domain: "Auth", code: 429, userInfo: [NSLocalizedDescriptionKey: "over_email_send_rate_limit"])
        #expect(EmailAuthValidation.friendlyErrorMessage(for: rateLimit, fallback: "fallback") == "Too many attempts. Wait a moment and try again.")

        let unknown = NSError(domain: "Auth", code: 500, userInfo: [NSLocalizedDescriptionKey: "Something weird"])
        #expect(EmailAuthValidation.friendlyErrorMessage(for: unknown, fallback: "Fallback copy.") == "Fallback copy.")
    }
}

// MARK: - Deep link tests

@Suite("AuthDeepLink")
struct AuthDeepLinkTests {

    @Test("callbackURL and passwordResetURL match expected custom scheme")
    func callbackURLs() {
        #expect(AuthDeepLink.isAuthCallback(AuthDeepLink.callbackURL))
        #expect(!AuthDeepLink.isPasswordReset(AuthDeepLink.callbackURL))

        #expect(AuthDeepLink.isAuthCallback(AuthDeepLink.passwordResetURL))
        #expect(AuthDeepLink.isPasswordReset(AuthDeepLink.passwordResetURL))

        let unrelated = URL(string: "https://example.com/auth/reset-password")!
        #expect(!AuthDeepLink.isAuthCallback(unrelated))
        #expect(!AuthDeepLink.isPasswordReset(unrelated))
    }
}

// MARK: - AuthStore email & Google offline behavior

@MainActor
@Suite("AuthStore email and Google methods")
struct AuthStoreMultiProviderTests {

    @Test("signUpWithEmail rejects invalid email or password before touching network")
    func signUpValidationGuards() async {
        let store = AuthStore(client: nil)
        let router = AppRouter()

        let badEmail = await store.signUpWithEmail("not-an-email", password: "password1", router: router)
        #expect(badEmail == nil)
        #expect(store.lastError == "Enter a valid email address.")
        #expect(!store.isLoading)

        let badPassword = await store.signUpWithEmail("jordan@ualberta.ca", password: "short", router: router)
        #expect(badPassword == nil)
        #expect(store.lastError == "Password must be at least 8 characters and include a number.")
        #expect(!store.isLoading)
    }

    @Test("signInWithEmail with nil client returns .failed and resets isLoading")
    func signInNilClient() async {
        let store = AuthStore(client: nil)
        let router = AppRouter()

        let outcome = await store.signInWithEmail("jordan@ualberta.ca", password: "password1", router: router)
        #expect(outcome == .failed)
        #expect(store.lastError == "We couldn't sign you in. Please try again.")
        #expect(!store.isLoading)
    }

    @Test("signInWithGoogle with nil client sets lastError and resets isLoading")
    func googleNilClient() async {
        let store = AuthStore(client: nil)
        let router = AppRouter()

        await store.signInWithGoogle(router: router)
        #expect(store.lastError == "We couldn't sign you in. Please try again.")
        #expect(!store.isLoading)
    }

    @Test("verifyEmailOTP rejects short codes before touching network")
    func verifyOTPShortCode() async {
        let store = AuthStore(client: nil)
        let router = AppRouter()

        let ok = await store.verifyEmailOTP(email: "jordan@ualberta.ca", code: "123", router: router)
        #expect(!ok)
        #expect(store.lastError == "Enter the 6-digit code from your email.")
        #expect(!store.isLoading)
    }

    @Test("handleIncomingURL flags isPendingPasswordReset for reset-password deep links")
    func handlePasswordResetURL() {
        let store = AuthStore(client: nil)
        #expect(!store.isPendingPasswordReset)

        store.handleIncomingURL(AuthDeepLink.callbackURL)
        #expect(!store.isPendingPasswordReset)

        store.handleIncomingURL(AuthDeepLink.passwordResetURL)
        #expect(store.isPendingPasswordReset)
    }

    @Test("signOut clears isPendingPasswordReset")
    func signOutClearsResetFlag() async {
        let store = AuthStore(client: nil)
        let router = AppRouter()
        store.isPendingPasswordReset = true

        await store.signOut(router: router)
        #expect(!store.isPendingPasswordReset)
    }
}
