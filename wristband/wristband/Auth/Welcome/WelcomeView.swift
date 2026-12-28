//
//  WelcomeView.swift
//  wristband
//
//  The first screen: a tall stack dropping into place, the wordmark, and three ways in
//  (design/v8/Welcome.dc.html). Uses Apple's native button (App Store Guideline 4.8).
//  Auth logic lives in AuthStore; the view only forwards events.
//

import AuthenticationServices
import SwiftUI

// MARK: - WelcomeView

struct WelcomeView: View {

    // MARK: - Copy constants

    static let tagline = "Every show you've been to, stacked up."
    /// Terms and Privacy fine-print line (plain-text form, for accessibility and tests). The view
    /// shows `LegalLinks.agreementLine`, the same sentence with tappable links.
    static let termsLine = "By continuing you agree to the Terms and Privacy Policy."
    /// Temporary Debug walkthrough label. Shown only in Debug builds.
    static let guestLabel = "Continue as guest"

    /// One band per hue and pattern, so every colour is in the pile.
    private static let bands: [WristbandTower.Band] = (0..<10).map { index in
        let hues = BandStyle.Hue.allCases, patterns = BandStyle.Pattern.allCases
        return .init(id: UUID(), style: BandStyle(hue: hues[index % hues.count], pattern: patterns[(index * 5 + 2) % patterns.count]))
    }

    /// Off until the Google provider is turned on in Supabase (docs/launch/auth.md).
    static let isGoogleEnabled = false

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
                    VStack(spacing: Spacing.lg) {
                        Spacer(minLength: 0)
                        // Decorative here; a tap still makes it wobble.
                        WristbandTower(bands: Self.bands, radiusX: 122, label: "")
                            .accessibilityHidden(true)
                        Spacer(minLength: 0)
                        title
                        authButtons
                    }
                    .padding(.horizontal, Spacing.lg)
                    .padding(.bottom, Spacing.lg)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                    .wbAnimation(Motion.standard, value: auth.lastError)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
            .background(Color.wbPaper)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AuthDestination.self) { destination in
                switch destination {
                case .email:
                    EmailAuthView(path: $path)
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

    private var title: some View {
        VStack(spacing: Spacing.xs) {
            Text("wristband")
                .font(.wbWordmark(size: 58, relativeTo: .largeTitle))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            Text(Self.tagline)
                .wbType(.headline)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(Color.wbInk)
    }

    private var authButtons: some View {
        VStack(spacing: Spacing.xs) {
            appleButton
            if Self.isGoogleEnabled {
                Button("Continue with Google") {
                    Task { await auth.signInWithGoogle(router: router) }
                }
                .buttonStyle(.wbFill)
            }
            Button("Use email") {
                auth.lastError = nil
                path.append(AuthDestination.email)
            }
            .buttonStyle(.wbTextInk)
            guestButton
            authErrorLine
            termsText
        }
        .disabled(auth.isLoading)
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
        .frame(maxWidth: .infinity, minHeight: 54)
        .fixedSize(horizontal: false, vertical: true)
        .clipShape(Capsule())
        .contentShape(Capsule())
    }

    /// Temporary VM walkthrough. Debug-only so Release stays Apple-only.
    @ViewBuilder
    private var guestButton: some View {
        #if DEBUG
        Button(Self.guestLabel) {
            Task { await auth.continueAsGuest(router: router) }
        }
        .buttonStyle(.wbTextInk)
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
