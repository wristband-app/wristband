//
//  SupabaseClientProvider.swift
//  wristband
//
//  Singleton Supabase client for the app.
//  Returns nil when config is unavailable (e.g., no Config.xcconfig on a fresh clone).
//  Callers must handle the optional; AuthStore is inert when given nil.
//

import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.wristband.wristband", category: "Supabase")

enum SupabaseClientProvider {
    // nonisolated: SupabaseClient? is Sendable, so reads are safe from any context.
    // Plain `nonisolated` (not `unsafe`) is accepted here because the type is Sendable.
    nonisolated static let shared: SupabaseClient? = {
        do {
            let resolved = try SupabaseConfig.resolveFromBundle()
            // Emit the stored session at launch even if expired (the SDK refreshes it and then emits
            // tokenRefreshed, or signedOut if the refresh token is dead). Matches AuthStore.init, which
            // already reads currentUser synchronously, and silences the SDK's v3 migration warning.
            return SupabaseClient(
                supabaseURL: resolved.url,
                supabaseKey: resolved.key,
                options: SupabaseClientOptions(
                    auth: .init(
                        redirectToURL: AuthDeepLink.callbackURL,
                        emitLocalSessionAsInitialSession: true
                    )
                )
            )
        } catch let error as SupabaseConfig.SupabaseConfigError {
            logger.error("Supabase client not configured: \(error)")
            return nil
        } catch {
            logger.error("Supabase client not configured: \(error)")
            return nil
        }
    }()

    /// The project URL the client was built with (the client does not expose it).
    nonisolated static let projectURL: URL? = try? SupabaseConfig.resolveFromBundle().url
}
