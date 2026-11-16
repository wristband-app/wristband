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
//  F1-03: adds currentUsername, isProfileLoaded, needsUsername, ensureProfileLoaded(),
//         and signInWithApple(coordinator:router:). The authStateChanges observation
//         now re-runs ensureProfileLoaded() on every session change.
//

import Supabase
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "AuthStore")

// MARK: - ProfileRow

/// Decodable row shape for reading `profiles.username`.
private struct ProfileRow: Decodable {
    let username: String?
}

// MARK: - AuthStore

@MainActor
@Observable
final class AuthStore {

    // MARK: - Observed state

    var currentUser: User?
    var isLoading = false
    var lastError: String?

    /// The username from `public.profiles` for the current user.
    /// `nil` when not loaded, when no session exists, or when the profile has no username yet.
    var currentUsername: String?

    /// `true` once the first `ensureProfileLoaded()` call completes for the current session.
    /// Starts `false`; set to `true` even when the fetch errors (fail-open so the app does
    /// not dead-lock on a network issue).
    var isProfileLoaded = false

    // MARK: - Computed

    /// `true` when there is an active session. Used by `AppRouter.advanceFromSplash`.
    var isSignedIn: Bool { currentUser != nil }

    /// `true` when signed in, the profile has been loaded, and `username` is still NULL.
    /// Used by `AppRouter` to route first-time Apple sign-in users to the username screen.
    var needsUsername: Bool { isSignedIn && isProfileLoaded && currentUsername == nil }

    // MARK: - Private

    private let client: SupabaseClient?
    // nonisolated(unsafe): Task<Void,Never> is Sendable; cancel() is safe from deinit.
    // `unsafe` is required because this is a stored var; nonisolated alone only applies to
    // immutable stored properties or non-stored declarations.
    nonisolated(unsafe) private var authTask: Task<Void, Never>?

    // MARK: - Init / deinit

    init(client: SupabaseClient? = SupabaseClientProvider.shared) {
        self.client = client
        if let client {
            currentUser = client.auth.currentUser
            authTask = Task { [weak self] in
                for await (_, session) in client.auth.authStateChanges {
                    guard let self else { return }
                    self.currentUser = session?.user
                    // Reset profile state on every session change and reload.
                    self.isProfileLoaded = false
                    self.currentUsername = nil
                    await self.ensureProfileLoaded()
                }
            }
        }
    }

    deinit {
        authTask?.cancel()
    }

    // MARK: - Profile loading

    /// Fetches `profiles.username` for the current user and stores it.
    ///
    /// - If `currentUser` is nil, marks the profile as loaded (no fetch needed) and returns.
    /// - On network or Supabase error, marks the profile as loaded and sets `lastError`.
    ///   This fail-open approach prevents the splash from hanging on a network issue.
    /// - An empty result (no row) is treated as `currentUsername = nil`, not an error.
    func ensureProfileLoaded() async {
        guard let client, let user = currentUser else {
            isProfileLoaded = true
            return
        }
        do {
            // limit(1) + decode to [ProfileRow]: empty array → username stays nil.
            let response: PostgrestResponse<[ProfileRow]> = try await client
                .from("profiles")
                .select("username")
                .eq("id", value: user.id)
                .limit(1)
                .execute()
            currentUsername = response.value.first?.username
        } catch {
            logger.error("ensureProfileLoaded failed: \(error)")
            lastError = "We couldn't load your profile. Please try again."
        }
        isProfileLoaded = true
    }

    // MARK: - Apple sign-in

    /// Runs the full Apple Sign In → Supabase exchange flow.
    ///
    /// - Presents the Apple ID sheet via `coordinator`.
    /// - On Apple success, calls `signInWithIdToken` to establish a Supabase session.
    /// - On success, loads the user's profile and advances the router.
    /// - `.canceled` is swallowed silently (no error shown, button re-enabled).
    /// - Any other error sets `lastError` with a user-visible message.
    ///
    /// - Parameters:
    ///   - coordinator: The `AppleSignInCoordinator` owned by `AppRootView`.
    ///   - router: The `AppRouter` to advance after a successful sign-in.
    func signInWithApple(coordinator: AppleSignInCoordinator, router: AppRouter) async {
        guard let client else {
            lastError = "Supabase not configured"
            return
        }
        isLoading = true
        lastError = nil
        do {
            let token = try await coordinator.start()
            let session = try await client.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(
                    provider: .apple,
                    idToken: token.idToken,
                    nonce: token.rawNonce
                )
            )
            // Set currentUser immediately from the response so ensureProfileLoaded
            // can query profiles. authStateChanges may fire later but we cannot rely
            // on its timing before the profile fetch runs.
            currentUser = session.user
            await ensureProfileLoaded()
            // If the profile fetch failed, lastError is already set with friendly copy;
            // leave the user on Welcome so they see the error and can retry.
            if lastError == nil {
                router.advanceAfterSignIn(needsUsername: needsUsername)
            }
        } catch let error as AppleSignInCoordinator.AppleSignInError {
            switch error {
            case .canceled:
                // Silent cancel: user dismissed the sheet. No log, no error shown.
                break
            case .missingIdentityToken, .authorization:
                logger.error("Apple sign-in failed: \(String(describing: error))")
                lastError = "We couldn't sign you in. Please try again."
            }
        } catch {
            logger.error("Apple sign-in failed: \(error)")
            lastError = "We couldn't sign you in. Please try again."
        }
        isLoading = false
    }

    // MARK: - Sign out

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
