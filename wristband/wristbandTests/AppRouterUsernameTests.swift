//
//  AppRouterUsernameTests.swift
//  wristbandTests
//
//  Swift Testing suite for F1-03 AppRouter routing decisions with the new
//  `needsUsername` parameter.
//  Spec: .pipeline/f1-apple-signin/spec.md — Testing Strategy, AppRouterUsernameTests.
//
//  Verifies:
//    - advanceFromSplash(isSignedIn:needsUsername:) decision table
//    - advanceAfterSignIn(needsUsername:) transitions and guards
//

import Testing
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("AppRouter username routing")
struct AppRouterUsernameTests {

    // MARK: - advanceFromSplash decision table

    @Test("advanceFromSplash(isSignedIn: false, needsUsername: false) → .welcome")
    func signedOutGoesToWelcome() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: false, needsUsername: false)
        #expect(router.route == .welcome,
                "Signed-out user must land on .welcome regardless of needsUsername")
    }

    @Test("advanceFromSplash(isSignedIn: false, needsUsername: true) → .welcome (defensive)")
    func signedOutWithNeedsUsernameGoesToWelcome() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: false, needsUsername: true)
        #expect(router.route == .welcome,
                "needsUsername is ignored when signed out; must land on .welcome")
    }

    @Test("advanceFromSplash(isSignedIn: true, needsUsername: true) → .username")
    func signedInNeedsUsernameGoesToUsername() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true, needsUsername: true)
        #expect(router.route == .username,
                "Signed-in user needing a username must land on .username (AC-6)")
    }

    @Test("advanceFromSplash(isSignedIn: true, needsUsername: false) → .shell")
    func signedInWithUsernameGoesToShell() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true, needsUsername: false)
        #expect(router.route == .shell,
                "Signed-in user with a username must land on .shell (AC-6)")
    }

    @Test("advanceFromSplash is idempotent: same args leave the route unchanged")
    func advanceFromSplashIsIdempotent() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true, needsUsername: true)
        let routeAfterFirst = router.route
        router.advanceFromSplash(isSignedIn: true, needsUsername: true)
        #expect(router.route == routeAfterFirst,
                "A second advanceFromSplash call must be a no-op once past .splash")
    }

    // MARK: - advanceAfterSignIn

    @Test("advanceAfterSignIn(needsUsername: true) from .welcome → .username")
    func afterSignInNeedsUsernameGoesToUsername() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: false)  // → .welcome
        router.advanceAfterSignIn(needsUsername: true)
        #expect(router.route == .username,
                "First-time Apple sign-in must land on .username (AC-4)")
    }

    @Test("advanceAfterSignIn(needsUsername: false) from .welcome → .shell")
    func afterSignInReturningUserGoesToShell() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: false)  // → .welcome
        router.advanceAfterSignIn(needsUsername: false)
        #expect(router.route == .shell,
                "Returning Apple sign-in must land on .shell (AC-5)")
    }

    @Test("advanceAfterSignIn(needsUsername: true) from .shell is a no-op")
    func afterSignInFromShellIsNoOp() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true, needsUsername: false)  // → .shell
        router.advanceAfterSignIn(needsUsername: true)
        #expect(router.route == .shell,
                "advanceAfterSignIn must not overwrite .shell (guard: only from .welcome)")
    }

    @Test("advanceAfterSignIn(needsUsername: false) from .username is a no-op")
    func afterSignInFromUsernameIsNoOp() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true, needsUsername: true)  // → .username
        router.advanceAfterSignIn(needsUsername: false)
        #expect(router.route == .username,
                "advanceAfterSignIn must not overwrite .username (guard: only from .welcome)")
    }

    // MARK: - advanceAfterUsernameSet (F1-04)

    @Test("advanceAfterUsernameSet() from .username → .shell")
    func advanceAfterUsernameSetFromUsernameGoesToShell() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true, needsUsername: true)  // → .username
        router.advanceAfterUsernameSet()
        #expect(router.route == .shell,
                "advanceAfterUsernameSet must transition .username → .shell (F1-04 AC-6)")
    }

    @Test("advanceAfterUsernameSet() from .shell is a no-op")
    func advanceAfterUsernameSetFromShellIsNoOp() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: true, needsUsername: false)  // → .shell
        router.advanceAfterUsernameSet()
        #expect(router.route == .shell,
                "advanceAfterUsernameSet must not overwrite a non-.username route")
    }

    @Test("advanceAfterUsernameSet() from .welcome is a no-op")
    func advanceAfterUsernameSetFromWelcomeIsNoOp() {
        let router = AppRouter()
        router.advanceFromSplash(isSignedIn: false)  // → .welcome
        router.advanceAfterUsernameSet()
        #expect(router.route == .welcome,
                "advanceAfterUsernameSet must not affect .welcome")
    }
}
