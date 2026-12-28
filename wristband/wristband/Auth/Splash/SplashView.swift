//
//  SplashView.swift
//  wristband
//
//  A00 Splash — full-bleed wbOrange screen with the three-ring mark and wordmark.
//  Spec: .pipeline/f1-splash-screen/spec.md
//  Design reference: design/v4/screens/V4Splash.dc.html lines 14, 21, 22, 23.
//
//  Layout mirrors the HTML flex structure exactly:
//    • Outer container: full-bleed wbOrange (position: relative, flex-direction: column).
//    • The flex-1 region fills the full height; the ThreeRingMark is centered within it.
//    • The wordmark is "position: absolute; bottom: 54px" — an overlay on top.
//
//  Accessibility: single element labelled "wristband" (the brand mark, lowercased).
//  VoiceOver reads it once; the mark and wordmark are decorative.
//
//  Routing: on appear, waits holdSeconds then calls router.advanceFromSplash(isSignedIn:).
//  Task.sleep is wrapped in try? so preview rebuilds (which cancel the task) are silent.
//

import SwiftUI

// MARK: - SplashView

/// A00 Splash screen. Full-bleed wbOrange with the three-ring mark and wordmark.
///
/// Auto-advances after `holdSeconds`. Requires `AppRouter` and `AuthStore`
/// in the SwiftUI environment (injected by `AppRootView` via `wristbandApp`).
struct SplashView: View {

    // MARK: - Environment

    @Environment(AppRouter.self) private var router
    @Environment(AuthStore.self) private var auth

    // MARK: - Constants

    /// Hold duration before auto-advancing to the next route.
    /// Exposed as a constant so it is pinned by tests and easy to tune.
    static let holdSeconds: TimeInterval = 1.0
    /// Longest wait for the profile on a slow network. After it the app opens without the username.
    static let profileTimeoutSeconds: TimeInterval = 8

    /// Bottom inset for the wordmark: 54pt from the container bottom.
    /// Source: V4Splash.dc.html line 23 (`bottom: 54px`).
    /// Off the 4pt grid; HTML value wins per the 2026-11-14 design decision.
    private let wordmarkBottomInset: CGFloat = 54

    // MARK: - Body

    var body: some View {
        ZStack {
            // Full-bleed orange background — matches V4Splash line 14/21 (`background: #E4410A`).
            Color.wbOrange
                .ignoresSafeArea()

            // Three-ring mark centred in the flex-1 region (the full-height container).
            // The wordmark is absolutely overlaid, not in the flex flow, so the flex-1
            // region takes the full screen height and the mark centres within it.
            ThreeRingMark()

            // Wordmark: "position: absolute; bottom: 54px" (V4Splash line 23).
            // The VStack stretches to fill the ZStack; Spacer() pushes the text down;
            // .padding(.bottom) positions its bottom edge at wordmarkBottomInset from screen bottom.
            VStack {
                Spacer()
                Text("wristband")
                    .font(Font.wbWordmark(size: 26, relativeTo: .largeTitle))
                    .foregroundStyle(Color.wbInk)
                    .padding(.bottom, wordmarkBottomInset)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // Single accessibility element: the whole splash reads "wristband" once.
        // The mark and wordmark layers are decorative; ThreeRingMark sets its own
        // accessibilityHidden(true). NF6, AC-10.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("wristband")
        // 1-second hold + profile fetch run in parallel. The do/catch returns on
        // cancellation (e.g. preview rebuild) so a dismissed view never triggers an
        // advance. If the profile fetch outlasts the hold, the splash stays visible
        // until both complete (simpler than a provisional route). F3, AC-5.
        .task {
            async let sleep: Void = Task.sleep(for: .seconds(Self.holdSeconds))
            async let profile: Void = loadProfile()
            do {
                try await sleep
                await profile
            } catch { return }
            router.advanceFromSplash(isSignedIn: auth.isSignedIn,
                                     needsUsername: auth.needsUsername,
                                     needsOnboarding: auth.needsOnboarding,
                                     needsAgeCheck: auth.needsAgeCheck)
        }
    }

    /// Not a task group: that would wait for a token refresh that ignores cancellation.
    private func loadProfile() async {
        Task { await auth.ensureProfileLoaded() }
        let deadline = ContinuousClock.now + .seconds(Self.profileTimeoutSeconds)
        while !auth.isProfileLoaded, ContinuousClock.now < deadline {
            do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
        }
    }
}

// MARK: - Previews

#Preview("SplashView — Default") {
    SplashView()
        .environment(AppRouter())
        .environment(AuthStore())
}

#Preview("SplashView — AX5") {
    SplashView()
        .environment(AppRouter())
        .environment(AuthStore())
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("SplashView — Reduce Motion") {
    SplashView()
        .environment(AppRouter())
        .environment(AuthStore())
        .environment(\.wbReduceMotion, true)
}
