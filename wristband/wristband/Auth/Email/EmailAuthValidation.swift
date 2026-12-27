//
//  EmailAuthValidation.swift
//  wristband
//
//  Pure validation and error-mapping helpers for email/password sign-up,
//  sign-in, 6-digit OTP verification, and password reset.
//  Rules match design/v4/screens/V4SignUp.dc.html and V4Verify.dc.html.
//

import AuthenticationServices
import Foundation
import Supabase

// MARK: - PasswordValidation

struct PasswordValidation: Equatable, Sendable {
    let hasMinLength: Bool
    let hasNumber: Bool

    var isValid: Bool { hasMinLength && hasNumber }

    nonisolated static let minLength = 8

    nonisolated static func evaluate(_ password: String) -> PasswordValidation {
        PasswordValidation(
            hasMinLength: password.count >= minLength,
            hasNumber: password.unicodeScalars.contains { $0.value >= 48 && $0.value <= 57 }
        )
    }
}

// MARK: - EmailAuthValidation

enum EmailAuthValidation {

    /// Number of digits in a Supabase email verification code.
    nonisolated static let otpLength = 6

    /// Trims surrounding whitespace/newlines and lowercases the email address.
    nonisolated static func normalizeEmail(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Lightweight structural email validation: non-empty local part, one `@`,
    /// domain containing a dot and a 2+ character TLD, and no internal whitespace.
    nonisolated static func isValidEmail(_ raw: String) -> Bool {
        let email = normalizeEmail(raw)
        guard !email.isEmpty,
              !email.contains(where: \.isWhitespace) else {
            return false
        }
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        let local = parts[0]
        let domain = parts[1]
        guard !local.isEmpty, !domain.isEmpty,
              !local.hasPrefix("."), !local.hasSuffix("."),
              !local.contains(".."),
              !domain.hasPrefix("."), !domain.hasSuffix("."),
              !domain.contains("..") else {
            return false
        }
        let domainLabels = domain.split(separator: ".", omittingEmptySubsequences: false)
        guard domainLabels.count >= 2,
              domainLabels.allSatisfy({ !$0.isEmpty }),
              let tld = domainLabels.last,
              tld.count >= 2 else {
            return false
        }
        return true
    }

    /// Keeps only ASCII digits, truncated to `otpLength` (6).
    nonisolated static func sanitizeOTP(_ raw: String) -> String {
        let digits = raw.unicodeScalars.filter { $0.value >= 48 && $0.value <= 57 }
        return String(String.UnicodeScalarView(digits.prefix(otpLength)))
    }

    /// `true` when `code` is exactly 6 ASCII digits.
    nonisolated static func isValidOTP(_ code: String) -> Bool {
        code.count == otpLength
            && code.unicodeScalars.allSatisfy { $0.value >= 48 && $0.value <= 57 }
    }

    /// Returns `true` when `error` represents a user-cancelled `ASWebAuthenticationSession`.
    nonisolated static func isWebAuthCancellation(_ error: Error) -> Bool {
        if let webError = error as? ASWebAuthenticationSessionError,
           webError.code == .canceledLogin {
            return true
        }
        let nsError = error as NSError
        return nsError.domain == ASWebAuthenticationSessionErrorDomain
            && nsError.code == ASWebAuthenticationSessionError.canceledLogin.rawValue
    }

    /// Returns `true` when the error indicates the email address has not been confirmed yet.
    nonisolated static func isEmailNotConfirmed(_ error: Error) -> Bool {
        let message = error.localizedDescription.lowercased()
        return message.contains("email not confirmed") || message.contains("email_not_confirmed")
    }

    /// Maps Supabase / network errors to concise, user-friendly copy.
    nonisolated static func friendlyErrorMessage(for error: Error, fallback: String) -> String {
        let message = error.localizedDescription.lowercased()
        if message.contains("invalid login credentials") || message.contains("invalid_credentials") {
            return "Incorrect email or password."
        }
        if message.contains("email not confirmed") || message.contains("email_not_confirmed") {
            return "Confirm your email address before signing in."
        }
        if message.contains("user already registered") || message.contains("already been registered") {
            return "An account with this email already exists. Try signing in."
        }
        if message.contains("rate limit") || message.contains("too many requests") || message.contains("over_email_send_rate_limit") {
            return "Too many attempts. Wait a moment and try again."
        }
        if message.contains("token has expired") || message.contains("otp_expired") || message.contains("invalid otp") || message.contains("invalid token") {
            return "That code is invalid or expired. Check it or request a new one."
        }
        if message.contains("same password") || message.contains("different from the old password") {
            return "Choose a password you haven't used before."
        }
        if message.contains("password") && message.contains("weak") {
            return "Choose a stronger password and try again."
        }
        if message.contains("network") || message.contains("offline") || message.contains("timed out") {
            return "You appear to be offline. Check your connection and try again."
        }
        return fallback
    }
}
