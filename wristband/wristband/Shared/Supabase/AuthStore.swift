//
//  AuthStore.swift
//  wristband
//
//  Observable store for the current Supabase auth session.
//  Injected into the SwiftUI environment at the app root so F1 can subscribe
//  to `currentUser` without additional plumbing.
//  When `client` is nil (no config), the store remains inert: no session is
//  read, no background task is started, and signOut sets lastError and returns.
//

import Supabase
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "AuthStore")

@MainActor
@Observable
final class AuthStore {

    var currentUser: User?
    var isLoading = false
    var lastError: String?

    /// `true` when there is an active session. Used by `AppRouter.advanceFromSplash`.
    var isSignedIn: Bool { currentUser != nil }

    private let client: SupabaseClient?
    // nonisolated(unsafe): Task<Void,Never> is Sendable; cancel() is safe from deinit.
    // `unsafe` is required because this is a stored var; nonisolated alone only applies to
    // immutable stored properties or non-stored declarations.
    nonisolated(unsafe) private var authTask: Task<Void, Never>?

    init(client: SupabaseClient? = SupabaseClientProvider.shared) {
        self.client = client
        if let client {
            currentUser = client.auth.currentUser
            authTask = Task { [weak self] in
                for await (_, session) in client.auth.authStateChanges {
                    self?.currentUser = session?.user
                }
            }
        }
    }

    deinit {
        authTask?.cancel()
    }

    func signOut() async {
        guard let client else {
            lastError = "Supabase not configured"
            return
        }
        isLoading = true
        lastError = nil
        do {
            try await client.auth.signOut()
        } catch {
            logger.error("Sign out failed: \(error.localizedDescription)")
            lastError = error.localizedDescription
        }
        isLoading = false
    }
}
