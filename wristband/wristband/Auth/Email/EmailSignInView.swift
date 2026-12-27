//
//  EmailSignInView.swift
//  wristband
//
//  A06 Sign in ("Welcome back.").
//  Design reference: design/v4/screens/V4SignIn.dc.html
//

import AuthenticationServices
import SwiftUI

struct EmailSignInView: View {

    // MARK: - Copy constants

    static let headline = "Welcome\nback."

    // MARK: - Environment & bindings

    @Environment(AuthStore.self) private var auth
    @Environment(AppRouter.self) private var router
    @Binding var path: NavigationPath

    // MARK: - State

    @State private var email = ""
    @State private var password = ""
    @State private var unconfirmedEmail: String?
    @FocusState private var focusedField: Field?

    private enum Field { case email, password }

    // MARK: - Computed

    private var canSubmit: Bool {
        EmailAuthValidation.isValidEmail(email)
            && !password.isEmpty
            && !auth.isLoading
    }

    // MARK: - Body

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Self.headline)
                    .wbType(.largeTitle)
                    .foregroundStyle(Color.wbInk)
                    .accessibilityLabel("Welcome back")
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Spacing.sm)

                VStack(alignment: .leading, spacing: 18) { // V4SignIn: gap: 18px
                    AuthEmailField(
                        label: "Email",
                        text: $email,
                        isFocused: focusedField == .email,
                        submitLabel: .next
                    ) {
                        focusedField = .password
                    }
                    .focused($focusedField, equals: .email)
                    .disabled(auth.isLoading)

                    AuthPasswordField(
                        label: "Password",
                        text: $password,
                        contentType: .password,
                        isFocused: focusedField == .password,
                        submitLabel: .go
                    ) {
                        if canSubmit {
                            Task { await submit() }
                        }
                    }
                    .focused($focusedField, equals: .password)
                    .disabled(auth.isLoading)
                }
                .padding(.top, 26) // V4SignIn: margin-top: 26px

                Button("Forgot password?") {
                    auth.lastError = nil
                    path.append(AuthDestination.forgotPassword(prefilledEmail: email))
                }
                .wbType(.pillLabel)
                .foregroundStyle(Color.wbOrangeText)
                .frame(minHeight: 44, alignment: .leading)
                .padding(.top, 6) // V4SignIn: margin-top: 6px
                .disabled(auth.isLoading)

                if let error = auth.lastError {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        AuthErrorLine(message: error)
                        if let unconfirmedEmail {
                            Button("Enter verification code") {
                                auth.lastError = nil
                                path.append(AuthDestination.verify(email: unconfirmedEmail))
                            }
                            .wbType(.pillLabel)
                            .foregroundStyle(Color.wbOrangeText)
                            .frame(minHeight: 44, alignment: .leading)
                        }
                    }
                    .padding(.top, Spacing.xs)
                    .transition(.opacity)
                }

                Button {
                    Task { await submit() }
                } label: {
                    if auth.isLoading {
                        HStack(spacing: Spacing.xs) {
                            ProgressView().tint(.wbSecondary)
                            Text("Signing in…")
                        }
                    } else {
                        Text("Sign in")
                    }
                }
                .buttonStyle(.wbInk)
                .disabled(!canSubmit)
                .padding(.top, 14) // V4SignIn: margin-top: 14px

                orDivider

                VStack(spacing: 10) { // V4SignIn: gap: 10px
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
                    .disabled(auth.isLoading)

                    Button("Continue with Google") {
                        Task { await auth.signInWithGoogle(router: router) }
                    }
                    .buttonStyle(.wbFill)
                    .disabled(auth.isLoading)
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, 34) // V4SignIn: padding-bottom: 34px
            .wbAnimation(Motion.standard, value: auth.lastError)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.wbPaper)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            auth.lastError = nil
            unconfirmedEmail = nil
            focusedField = .email
        }
        .onChange(of: email) { _, _ in
            auth.lastError = nil
            unconfirmedEmail = nil
        }
        .onChange(of: password) { _, _ in
            auth.lastError = nil
        }
    }

    // MARK: - Subviews

    private var orDivider: some View {
        HStack(spacing: Spacing.sm) {
            Color.wbHairline.frame(height: 1)
            Text("or")
                .wbType(.meta)
                .foregroundStyle(Color.wbSecondary)
            Color.wbHairline.frame(height: 1)
        }
        .padding(.top, 22) // V4SignIn: margin: 22px 0 14px
        .padding(.bottom, 14)
        .accessibilityHidden(true)
    }

    // MARK: - Actions

    private func submit() async {
        focusedField = nil
        let outcome = await auth.signInWithEmail(email, password: password, router: router)
        if case .emailNotConfirmed(let normalized) = outcome {
            unconfirmedEmail = normalized
        }
    }
}

// MARK: - Previews

#Preview("EmailSignInView — Default") {
    @Previewable @State var path = NavigationPath()
    NavigationStack(path: $path) {
        EmailSignInView(path: $path)
    }
    .environment(AuthStore(client: nil))
    .environment(AppRouter())
}

#Preview("EmailSignInView — Error") {
    @Previewable @State var path = NavigationPath()
    let store = AuthStore(client: nil)
    store.lastError = "Incorrect email or password."
    return NavigationStack(path: $path) {
        EmailSignInView(path: $path)
    }
    .environment(store)
    .environment(AppRouter())
}

#Preview("EmailSignInView — AX5") {
    @Previewable @State var path = NavigationPath()
    NavigationStack(path: $path) {
        EmailSignInView(path: $path)
    }
    .environment(AuthStore(client: nil))
    .environment(AppRouter())
    .environment(\.dynamicTypeSize, .accessibility5)
}
