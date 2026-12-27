//
//  WelcomeView.swift
//  wristband
//
//  A04 Welcome — Apple-only variant.
//  Design reference: design/v4/screens/V4Welcome.dc.html (Apple-only variant)
//  Spec: .pipeline/f1-welcome/spec.md
//
//  Layout mirrors the HTML flex structure:
//    • 44pt nav-bar band (empty; back chevron deferred to Intro screens — spec Q1).
//    • GeometryReader + ScrollView so the flex spacer works at default text sizes
//      and the view is scrollable at AX5 Dynamic Type (spec edge case 2).
//    • Spacer(minLength: 0) pushes the content block to the bottom of the available
//      height, matching the HTML `flex: 1` spacer above the content.
//    • Off-grid spacing values (10pt subtitle gap, 26pt button gap, 34pt bottom
//      inset) are HTML values per the 2026-11-14 design decision; kept as local
//      constants with HTML citations, not elevated to Spacing tokens.
//
//  F1-03b: uses Apple's native SignInWithAppleButton (App Store Guideline 4.8).
//          Auth logic lives in AuthStore; the view only forwards events.
//

import AuthenticationServices
import SwiftUI

// MARK: - WelcomeView

/// A04 Welcome screen. Paper background with a tilted hero wristband, headline,
/// subtitle, the native `SignInWithAppleButton`, an optional inline error line,
/// and Terms/Privacy fine-print.
///
/// Auth state (`isLoading`, `lastError`) is read from `AuthStore` in the environment.
/// The sign-in button forwards events to `AuthStore`; routing is owned by `AppRouter`.
/// No view model; no routing decisions in the view body.
struct WelcomeView: View {

    // MARK: - Copy constants

    /// Headline copy. Two-line break is intentional (matches V4Welcome.dc.html).
    static let headline = "Start your\ncollection."
    /// Marketing subtitle below the headline.
    static let subtitle = "Create an account to keep your wristbands and find your friends."
    /// Terms and Privacy fine-print line (plain-text form, for accessibility and tests). The view
    /// shows `LegalLinks.agreementLine`, the same sentence with tappable links.
    static let termsLine = "By continuing you agree to the Terms and Privacy Policy."
    /// Temporary Debug walkthrough label. Shown only in Debug builds.
    static let guestLabel = "Continue as guest"

    // MARK: - Layout constants
    // Off-grid values: HTML V4Welcome.dc.html wins over the 4pt grid.
    // Pattern set by SplashView.wordmarkBottomInset: CGFloat = 54.

    /// Height of the empty nav-bar band. V4Welcome: 44px nav-bar div.
    private let navBarBandHeight: CGFloat = 44
    /// Bottom inset below the terms line. V4Welcome: padding-bottom: 34px.
    private let bottomInset: CGFloat = 34
    /// Gap between hero wristband bottom and the headline. V4Welcome: margin-bottom: 44px.
    private let heroPaddingBottom: CGFloat = 44
    /// Gap between headline and subtitle. V4Welcome: margin-top: 10px (off-grid).
    private let subtitleTopGap: CGFloat = 10
    /// Gap between subtitle and the Continue button. V4Welcome: margin-top: 26px (off-grid).
    private let buttonTopGap: CGFloat = 26

    // MARK: - Sample data

    /// Fictional wristband used as the hero on this screen.
    /// Jan 1, 2027: stub reads "JAN / 01". Venue line reads "Somewhere loud · 2027".
    /// score: nil so the score ring is suppressed (AC-4).
    private static let sampleWristband = Wristband(
        eventName: "YOUR FIRST SHOW",
        venueName: "Somewhere loud",
        date: Calendar(identifier: .gregorian)
            .date(from: DateComponents(year: 2027, month: 1, day: 1))!,
        score: nil,
        serial: 1
    )

    // MARK: - Environment

    @Environment(AuthStore.self) private var auth
    @Environment(AppRouter.self) private var router

    // MARK: - Navigation state

    @State private var path = NavigationPath()

    // MARK: - Body

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { geometry in
                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        // Empty 44pt nav-bar band. Back chevron deferred to Intro screens (spec Q1).
                        Color.clear
                            .frame(height: navBarBandHeight)
                            .accessibilityHidden(true)

                        // Content area: flex spacer + hero + text + buttons + sign-in link + error + terms.
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            heroSection
                            headlineText
                            subtitleText
                            authButtonsStack
                            signInLink
                            guestButton
                            authErrorLine
                            termsText
                        }
                        .padding(.horizontal, Spacing.lg)
                        .padding(.bottom, bottomInset)
                        // minHeight ensures the Spacer expands to fill the viewport at default
                        // text sizes. At AX5 when content exceeds this height, the VStack grows
                        // past minHeight and ScrollView enables scrolling (spec edge case 2).
                        .frame(minHeight: geometry.size.height - navBarBandHeight)
                        // Cross-fade the error line in/out. .wbAnimation honours Reduce Motion.
                        .wbAnimation(Motion.standard, value: auth.lastError)
                    }
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
            .background(Color.wbPaper)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AuthDestination.self) { destination in
                switch destination {
                case .signUp:
                    EmailSignUpView(path: $path)
                case .signIn:
                    EmailSignInView(path: $path)
                case .verify(let email):
                    EmailVerifyView(email: email)
                case .forgotPassword(let prefilledEmail):
                    ForgotPasswordView(prefilledEmail: prefilledEmail)
                }
            }
        }
        .tint(Color.wbInk)
    }

    // MARK: - Subviews

    private var heroSection: some View {
        WristbandView(
            wristband: Self.sampleWristband,
            size: .hero,
            variant: .yours,
            pageColor: .wbPaper
        )
        // 6pt inset on each side: V4Welcome margin: 0 6px 44px
        .padding(.horizontal, 6)
        // Rotate first, then apply shadow so the shadow follows the rotated shape
        // (matches CSS `transform: rotate(-4deg)` before `filter: drop-shadow`).
        .rotationEffect(.degrees(-4))
        // CSS drop-shadow(0 18px 26px rgba(20,20,24,0.16)) → radius ≈ blur/2 = 13 (spec AC-2).
        .shadow(color: Color.wbInk.opacity(0.16), radius: 13, x: 0, y: 18)
        .padding(.bottom, heroPaddingBottom)
        // Clamp to intrinsic height so the Spacer above takes slack (not WristbandView's greedy children).
        // At AX5 the ideal height grows with content, so the band still expands correctly.
        .fixedSize(horizontal: false, vertical: true)
        // Decorative on the Welcome screen; VoiceOver reads headline → subtitle → button → terms.
        .accessibilityHidden(true)
    }

    private var headlineText: some View {
        Text(Self.headline)
            .wbType(.largeTitle)
            .foregroundStyle(Color.wbInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel("Start your collection") // strips the \n for clean reading
    }

    private var subtitleText: some View {
        Text(Self.subtitle)
            .wbType(.introBody)
            .foregroundStyle(Color.wbInkMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, subtitleTopGap)
    }

    private var authButtonsStack: some View {
        VStack(spacing: 10) { // V4Welcome: gap: 10px
            appleButton

            Button("Continue with Google") {
                Task { await auth.signInWithGoogle(router: router) }
            }
            .buttonStyle(.wbFill)
            .disabled(auth.isLoading)

            Button("Continue with email") {
                auth.lastError = nil
                path.append(AuthDestination.signUp)
            }
            .buttonStyle(.wbFill)
            .disabled(auth.isLoading)
        }
        .padding(.top, buttonTopGap)
    }

    private var appleButton: some View {
        SignInWithAppleButton(.continue) { request in
            auth.configureAppleRequest(request)
        } onCompletion: { result in
            Task {
                await auth.completeAppleSignIn(result: result, router: router)
            }
        }
        .signInWithAppleButtonStyle(.black)
        // maxWidth fills the horizontal layout; minHeight matches the previous ink button
        // height (54pt) so Welcome geometry is pixel-equivalent at default Dynamic Type.
        // fixedSize(vertical: true) prevents the button from greedily filling VStack space;
        // it uses its ideal height instead (the ideal is clamped upward by minHeight: 54,
        // so the button grows with Dynamic Type but never collapses below 54pt).
        .frame(maxWidth: .infinity, minHeight: 54)
        .fixedSize(horizontal: false, vertical: true)
        // Capsule matches the custom ink button shape and the hero wristband vocabulary.
        .clipShape(Capsule())
        .contentShape(Capsule())
        .disabled(auth.isLoading)
    }

    private var signInLink: some View {
        Button {
            auth.lastError = nil
            path.append(AuthDestination.signIn)
        } label: {
            Text(signInPrompt)
                .wbType(.body)
                .frame(maxWidth: .infinity, minHeight: 48) // V4Welcome: height: 48px
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(auth.isLoading)
        .padding(.top, Spacing.xxs) // V4Welcome: margin-top: 4px
    }

    private var signInPrompt: AttributedString {
        var prefix = AttributedString("Already have an account? ")
        prefix.foregroundColor = .wbInkMuted
        var action = AttributedString("Sign in")
        action.foregroundColor = .wbInk
        action.font = WBType.wideButtonLabel.font
        prefix.append(action)
        return prefix
    }

    /// Temporary VM walkthrough. Debug-only so Release stays Apple-only.
    @ViewBuilder
    private var guestButton: some View {
        #if DEBUG
        Button(Self.guestLabel) {
            Task { await auth.continueAsGuest(router: router) }
        }
        .buttonStyle(WBFillButtonStyle())
        .disabled(auth.isLoading)
        .padding(.top, Spacing.sm)
        .accessibilityHint("Opens Wristband without signing in. For testing only.")
        #endif
    }

    /// Inline error line shown below the Continue button when `auth.lastError` is non-nil.
    ///
    /// Uses `.wbDanger` color paired with text (not color alone — project rule).
    /// `.isStaticText` trait communicates the non-interactive nature to VoiceOver.
    @ViewBuilder
    private var authErrorLine: some View {
        if let error = auth.lastError {
            Text(error)
                .wbType(.finePrint)
                .foregroundStyle(Color.wbDanger)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Spacing.xs)
                .accessibilityAddTraits(.isStaticText)
                .transition(.opacity)
        }
    }

    private var termsText: some View {
        Text(LegalLinks.agreementLine)
            .tint(Color.wbInk)
            .accessibilityHint("Links open the Terms and the Privacy Policy.")
            .wbType(.finePrint)
            .foregroundStyle(Color.wbSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, Spacing.sm)
    }
}

// MARK: - Previews

#Preview("WelcomeView — Default") {
    WelcomeView()
        .environment(AppRouter())
        .environment(AuthStore())
}

#Preview("WelcomeView — Error") {
    let store = AuthStore()
    store.lastError = "We couldn't sign you in. Please try again."
    return WelcomeView()
        .environment(AppRouter())
        .environment(store)
}

#Preview("WelcomeView — AX5") {
    WelcomeView()
        .environment(AppRouter())
        .environment(AuthStore())
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("WelcomeView — Reduce Motion") {
    WelcomeView()
        .environment(AppRouter())
        .environment(AuthStore())
        .environment(\.wbReduceMotion, true)
}
