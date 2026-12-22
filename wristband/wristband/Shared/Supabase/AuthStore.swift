//
//  AuthStore.swift
//  wristband
//
//  Observable store for the current Supabase auth session.
//  Injected into the SwiftUI environment at the app root so F1 can subscribe
//  to `currentUser` without additional plumbing.
//  When `client` is nil (no config), the store remains inert: no session is
//  read, no background task is started, and signOut clears local state and
//  routes to splash without raising a user-visible error.
//
//  F1-03: adds currentUsername, isProfileLoaded, needsUsername, ensureProfileLoaded().
//  F1-03b: replaces signInWithApple(coordinator:router:) with configureAppleRequest(_:)
//          and completeAppleSignIn(result:router:) so WelcomeView can use the native
//          SignInWithAppleButton without a coordinator intermediary.
//

import AuthenticationServices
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

    /// Device-level minimum-age outcome (AgeGate.swift), checked right after sign-in.
    let ageGate = AgeGateStore()

    /// Temporary VM / Debug walkthrough. True after Continue as guest, including a
    /// local guest when Supabase is missing or anonymous sign-in is unavailable.
    var isGuest = false

    // MARK: - Computed

    /// `true` when signed in but the age check has not passed on this device. Read only at sign-in
    /// and at launch, so an existing session is never interrupted mid-use.
    /// Guest walkthroughs skip the check so the VM can reach the shell immediately.
    var needsAgeCheck: Bool {
        if isGuest { return false }
        return Self.needsAgeCheck(isSignedIn: isSignedIn, status: ageGate.status)
    }

    nonisolated static func needsAgeCheck(isSignedIn: Bool, status: AgeGateStatus) -> Bool {
        isSignedIn && status != .passed
    }

    /// `true` when there is an active session or a local guest walkthrough.
    /// Used by `AppRouter.advanceFromSplash`.
    var isSignedIn: Bool { currentUser != nil || isGuest }

    /// The signed-in user's id, so views need not import the Auth module.
    /// Local guests without a Supabase session use `Self.localGuestID`.
    var currentUserID: UUID? {
        if let id = currentUser?.id { return id }
        return isGuest ? Self.localGuestID : nil
    }

    /// `true` when signed in, the profile has been loaded, and `username` is still NULL.
    /// Used by `AppRouter` to route first-time Apple sign-in users to the username screen.
    /// Guests skip the picker and keep a generated `guest…` name.
    var needsUsername: Bool { isSignedIn && isProfileLoaded && currentUsername == nil && !isGuest }

    /// `true` when signed in with a username and an onboarding step is still pending.
    /// The flag is only written when a username is saved in this app, so existing
    /// accounts (no flag) never see onboarding. Guests skip onboarding.
    var needsOnboarding: Bool {
        guard !isGuest, isSignedIn, currentUsername != nil, let id = currentUser?.id else { return false }
        return onboardingProgress.pendingStep(for: id) != nil
    }

    /// Marks the current user as needing onboarding. No-op when signed out.
    func beginOnboarding() {
        guard let id = currentUser?.id else { return }
        onboardingProgress.begin(for: id)
    }

    // MARK: - Private

    private let client: SupabaseClient?
    /// Per-user pending onboarding step (F9). Handed to `OnboardingView`.
    let onboardingProgress: OnboardingProgressStore
    /// Persists a local guest walkthrough across launches on this device.
    private let guestDefaults: UserDefaults
    static let guestDefaultsKey = "wb.debug.guest"
    /// Stable id for a local guest when there is no Supabase session.
    static let localGuestID = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!
    // nonisolated(unsafe): Task<Void,Never> is Sendable; cancel() is safe from deinit.
    // `unsafe` is required because this is a stored var; nonisolated alone only applies to
    // immutable stored properties or non-stored declarations.
    @ObservationIgnored nonisolated(unsafe) private var authTask: Task<Void, Never>?
    // Raw nonce stored only for the duration of a sign-in request. Never logged.
    // Internal (not private) so wristbandTests can verify it is cleared via @testable import.
    var pendingRawNonce: String?

    // MARK: - Init / deinit

    init(client: SupabaseClient? = SupabaseClientProvider.shared,
         onboardingProgress: OnboardingProgressStore = OnboardingProgressStore(),
         guestDefaults: UserDefaults = .standard) {
        self.client = client
        self.onboardingProgress = onboardingProgress
        self.guestDefaults = guestDefaults
        if let client {
            currentUser = client.auth.currentUser
            if currentUser?.isAnonymous == true {
                isGuest = true
            }
            authTask = Task { [weak self] in
                for await (_, session) in client.auth.authStateChanges {
                    guard let self else { return }
                    let reload = Self.needsProfileReload(from: self.currentUser?.id, to: session?.user.id,
                                                         isProfileLoaded: self.isProfileLoaded)
                    self.currentUser = session?.user
                    if session?.user.isAnonymous == true {
                        self.isGuest = true
                    }
                    guard reload else { continue }
                    // Reset profile state when the user changes and reload.
                    self.isProfileLoaded = false
                    self.currentUsername = nil
                    await self.ensureProfileLoaded()
                }
            }
        }
        // Unit tests share the host app's UserDefaults. Skip restore unless a test
        // injects its own suite, so existing signed-out AuthStore tests stay signed out.
        let runningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if guestDefaults !== UserDefaults.standard || !runningTests {
            restoreLocalGuestIfNeeded()
        }
    }

    /// Reopens a local guest walkthrough after relaunch when there is no Supabase user.
    private func restoreLocalGuestIfNeeded() {
        guard currentUser == nil, guestDefaults.bool(forKey: Self.guestDefaultsKey) else { return }
        isGuest = true
        currentUsername = currentUsername ?? "guest"
        isProfileLoaded = true
    }

    deinit {
        authTask?.cancel()
    }

    /// Token refreshes and repeat sign-in events for an already-loaded user keep the profile, so a
    /// refresh landing mid-splash can't blank `currentUsername` and skip onboarding.
    nonisolated static func needsProfileReload(from oldID: UUID?, to newID: UUID?, isProfileLoaded: Bool) -> Bool {
        oldID != newID || !isProfileLoaded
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

    /// Configures an `ASAuthorizationAppleIDRequest` for the native sign-in button.
    ///
    /// Called from `WelcomeView`'s `SignInWithAppleButton.onRequest` closure.
    /// Generates a fresh raw nonce, stores it on `pendingRawNonce` for the duration
    /// of the request, hashes it and assigns it to `request.nonce`, and sets the
    /// requested scopes.
    func configureAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        isLoading = true // disable the button now so a second tap can't swap the nonce; completeAppleSignIn resets it
        var rng = SystemRandomNumberGenerator()
        let rawNonce = AppleNonce.makeRawNonce(rng: &rng)
        pendingRawNonce = rawNonce
        request.nonce = AppleNonce.sha256Hex(rawNonce)
        request.requestedScopes = [.email, .fullName]
    }

    /// Handles the result of the native Sign in with Apple button.
    ///
    /// Called from `WelcomeView`'s `SignInWithAppleButton.onCompletion` closure.
    ///
    /// - On success: extracts the identity token using the stored `pendingRawNonce`,
    ///   calls `signInWithIdToken` to establish a Supabase session, loads the profile,
    ///   and advances the router.
    /// - On `.canceled`: swallows silently (no error shown, button re-enabled).
    /// - On any other error: sets `lastError` with a user-visible message.
    ///
    /// `pendingRawNonce` is always cleared before returning via `defer`.
    ///
    /// - Parameters:
    ///   - result: The `Result` from the native button's completion handler.
    ///   - router: The `AppRouter` to advance after a successful sign-in.
    func completeAppleSignIn(result: Result<ASAuthorization, Error>, router: AppRouter) async {
        isLoading = true
        lastError = nil
        defer {
            pendingRawNonce = nil
            isLoading = false
        }
        do {
            // Map the system error to SignInError before throwing so the catch below
            // can pattern-match on it without a secondary mapping step.
            let authorization = try result.mapError { AppleSignInSupport.mapError($0) }.get()
            guard let rawNonce = pendingRawNonce else {
                lastError = "We couldn't sign you in. Please try again."
                return
            }
            let token = try AppleSignInSupport.extractIdentityToken(
                from: authorization,
                rawNonce: rawNonce
            )
            guard let client else {
                lastError = "We couldn't sign you in. Please try again."
                return
            }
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
                router.advanceAfterSignIn(
                    needsUsername: needsUsername, needsOnboarding: needsOnboarding, needsAgeCheck: needsAgeCheck)
            }
        } catch let signInError as AppleSignInSupport.SignInError {
            switch signInError {
            case .canceled:
                // Silent cancel: user dismissed the sheet. No log, no error shown.
                break
            case .missingIdentityToken, .authorization:
                logger.error("Apple sign-in failed: \(String(describing: signInError))")
                lastError = "We couldn't sign you in. Please try again."
            }
        } catch {
            logger.error("Apple sign-in failed: \(error)")
            lastError = "We couldn't sign you in. Please try again."
        }
    }

    // MARK: - Guest walkthrough

    /// Temporary Debug path: enter the app without Sign in with Apple.
    ///
    /// Prefers an anonymous Supabase session so Feed, Explore, log and profile
    /// keep working. If that is unavailable, opens a local guest shell so the
    /// VM can still walk the tabs. Remove this before shipping.
    func continueAsGuest(router: AppRouter) async {
        isLoading = true
        lastError = nil
        defer { isLoading = false }

        if let client {
            do {
                let session = try await client.auth.signInAnonymously()
                currentUser = session.user
                isGuest = true
                isProfileLoaded = false
                currentUsername = nil
                await ensureProfileLoaded()
                await assignGuestUsernameIfNeeded()
            } catch {
                logger.error("Guest anonymous sign-in failed: \(error)")
                enterLocalGuest()
            }
        } else {
            enterLocalGuest()
        }

        guestDefaults.set(true, forKey: Self.guestDefaultsKey)
        passAgeGateForGuest()
        router.advanceAfterSignIn(
            needsUsername: needsUsername,
            needsOnboarding: needsOnboarding,
            needsAgeCheck: needsAgeCheck
        )
    }

    /// Local guest used when the hosted project cannot mint an anonymous session.
    private func enterLocalGuest() {
        isGuest = true
        currentUser = nil
        currentUsername = "guest"
        isProfileLoaded = true
        lastError = nil
    }

    /// Gives an anonymous session a unique username so routing can skip A09.
    private func assignGuestUsernameIfNeeded() async {
        guard currentUsername == nil, let client, let userID = currentUser?.id else {
            if currentUsername == nil { currentUsername = "guest" }
            return
        }
        let suffix = userID.uuidString.replacingOccurrences(of: "-", with: "").prefix(8).lowercased()
        let candidate = "guest\(suffix)"
        do {
            try await client
                .from("profiles")
                .update(["username": candidate])
                .eq("id", value: userID.uuidString)
                .execute()
            currentUsername = candidate
        } catch {
            logger.error("Guest username save failed: \(error)")
            currentUsername = candidate
        }
        isProfileLoaded = true
    }

    /// Marks the device age gate passed so guest routing is not blocked on Welcome.
    private func passAgeGateForGuest() {
        guard ageGate.status != .passed else { return }
        let birthday = Calendar(identifier: .gregorian)
            .date(byAdding: .year, value: -21, to: .now) ?? .now
        _ = ageGate.confirm(birthday: birthday)
    }

    // MARK: - Sign out

    /// Signs out the current user, clears all local auth state, and routes back to splash.
    ///
    /// Local-first: supabase-swift clears the persisted session before the network leg
    /// returns, so the user is always returned to splash even on network failure.
    /// Any error from `client.auth.signOut()` is logged via OSLog and swallowed —
    /// never surfaced to the UI. (F1-05 reviewer fix for F1-03: removes the
    /// "Supabase not configured" `lastError` path.)
    ///
    /// - Parameter router: The `AppRouter` to route back to splash after clearing state.
    func signOut(router: AppRouter) async {
        isLoading = true
        defer { isLoading = false }

        // supabase-swift clears the local session on its own, even if the
        // network leg fails. We still catch to prevent a thrown error from
        // bubbling out of the method.
        // Stop pushes to this phone for the account leaving (needs the session, so first).
        await PushRegistrar.shared.removeForSignOut()

        if let client {
            do {
                try await client.auth.signOut()
            } catch {
                logger.error("Sign out network leg failed (local session still cleared): \(error)")
            }
        }

        // Explicitly reset local state so the next sign-in starts clean and so we
        // do not depend on the authStateChanges listener firing within this
        // main-actor turn. Resetting isProfileLoaded = false ensures the next
        // session re-runs ensureProfileLoaded().
        currentUser = nil
        currentUsername = nil
        isProfileLoaded = false
        isGuest = false
        lastError = nil
        guestDefaults.removeObject(forKey: Self.guestDefaultsKey)

        router.returnToSplash()
    }
}
