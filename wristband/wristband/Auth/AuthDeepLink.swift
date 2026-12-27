//
//  AuthDeepLink.swift
//  wristband
//
//  Custom URL scheme callbacks for Supabase OAuth (Google) and email
//  verification / password-recovery deep links.
//  Registered in wristband/Info.plist under CFBundleURLTypes.
//

import Foundation

enum AuthDeepLink {
    /// Registered custom URL scheme matching the app bundle identifier.
    nonisolated static let scheme = "com.wristband.wristband"

    /// Redirect URL for OAuth (Google) and email confirmation callbacks.
    nonisolated static let callbackURL = URL(string: "\(scheme)://auth/callback")!

    /// Redirect URL for password-reset emails.
    nonisolated static let passwordResetURL = URL(string: "\(scheme)://auth/reset-password")!

    /// Returns `true` when `url` belongs to Wristband's auth callback scheme.
    nonisolated static func isAuthCallback(_ url: URL) -> Bool {
        url.scheme?.caseInsensitiveCompare(scheme) == .orderedSame
            && url.host?.caseInsensitiveCompare("auth") == .orderedSame
    }

    /// Returns `true` when `url` is the password-reset deep link.
    nonisolated static func isPasswordReset(_ url: URL) -> Bool {
        isAuthCallback(url) && url.path.lowercased().contains("reset-password")
    }
}
