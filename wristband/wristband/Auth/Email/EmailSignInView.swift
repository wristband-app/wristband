//
//  EmailSignInView.swift
//  wristband
//
//  A06 Sign in ("Welcome back.").
//  Design: design/v8/Account.dc.html. Shown by EmailAuthView.
//

import SwiftUI

struct EmailSignInView: View {

    // MARK: - Environment & bindings

    @Environment(AuthStore.self) private var auth
    @Environment(AppRouter.self) private var router
    @Binding var path: NavigationPath
    @Binding var mode: EmailAuthMode
    @Binding var email: String

    // MARK: - State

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
                EmailAuthHeader(mode: $mode)

                VStack(alignment: .leading, spacing: Spacing.lg) {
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
                .padding(.top, Spacing.xl)

                Button("Forgot password?") {
                    auth.lastError = nil
                    path.append(AuthDestination.forgotPassword(prefilledEmail: email))
                }
                .wbType(.pillLabel)
                .foregroundStyle(Color.wbOrangeText)
                .frame(minHeight: 44, alignment: .leading)
                .padding(.top, 6)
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
                .padding(.top, 14)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, 34)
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
        EmailSignInView(path: $path, mode: .constant(.returning), email: .constant("maya@example.com"))
    }
    .environment(AuthStore(client: nil))
    .environment(AppRouter())
}

#Preview("EmailSignInView — Error") {
    @Previewable @State var path = NavigationPath()
    let store = AuthStore(client: nil)
    store.lastError = "Incorrect email or password."
    return NavigationStack(path: $path) {
        EmailSignInView(path: $path, mode: .constant(.returning), email: .constant("maya@example.com"))
    }
    .environment(store)
    .environment(AppRouter())
}

#Preview("EmailSignInView — AX5") {
    @Previewable @State var path = NavigationPath()
    NavigationStack(path: $path) {
        EmailSignInView(path: $path, mode: .constant(.returning), email: .constant("maya@example.com"))
    }
    .environment(AuthStore(client: nil))
    .environment(AppRouter())
    .environment(\.dynamicTypeSize, .accessibility5)
}
