//
//  EmailSignUpView.swift
//  wristband
//
//  A05 Sign up with email.
//  Design: design/v8/Account.dc.html. Shown by EmailAuthView.
//

import SwiftUI

struct EmailSignUpView: View {

    // MARK: - Environment & bindings

    @Environment(AuthStore.self) private var auth
    @Environment(AppRouter.self) private var router
    @Binding var path: NavigationPath
    @Binding var mode: EmailAuthMode
    @Binding var email: String

    // MARK: - State

    @State private var password = ""
    @FocusState private var focusedField: Field?

    private enum Field { case email, password }

    // MARK: - Computed

    private var passwordValidation: PasswordValidation {
        PasswordValidation.evaluate(password)
    }

    private var canSubmit: Bool {
        EmailAuthValidation.isValidEmail(email)
            && passwordValidation.isValid
            && !auth.isLoading
    }

    // MARK: - Body

    var body: some View {
        GeometryReader { geometry in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    EmailAuthHeader(mode: $mode)

                    VStack(alignment: .leading, spacing: Spacing.lg) {
                        AuthEmailField(
                            label: "Email",
                            text: $email,
                            showsValidCheck: true,
                            isFocused: focusedField == .email,
                            submitLabel: .next
                        ) {
                            focusedField = .password
                        }
                        .focused($focusedField, equals: .email)
                        .disabled(auth.isLoading)

                        VStack(alignment: .leading, spacing: 10) {
                            AuthPasswordField(
                                label: "Password",
                                text: $password,
                                placeholder: "At least 8 characters",
                                contentType: .newPassword,
                                isFocused: focusedField == .password,
                                submitLabel: .done
                            ) {
                                if canSubmit {
                                    Task { await submit() }
                                }
                            }
                            .focused($focusedField, equals: .password)
                            .disabled(auth.isLoading)

                            PasswordRulesList(validation: passwordValidation)
                        }
                    }
                    .padding(.top, Spacing.xl)

                    if let error = auth.lastError {
                        AuthErrorLine(message: error)
                            .padding(.top, Spacing.md)
                            .transition(.opacity)
                    }

                    Spacer(minLength: Spacing.xl)

                    Button {
                        Task { await submit() }
                    } label: {
                        if auth.isLoading {
                            HStack(spacing: Spacing.xs) {
                                ProgressView().tint(.wbSecondary)
                                Text("Creating account…")
                            }
                        } else {
                            Text("Create account")
                        }
                    }
                    .buttonStyle(.wbInk)
                    .disabled(!canSubmit)
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, 34)
                .frame(minHeight: geometry.size.height)
                .wbAnimation(Motion.standard, value: auth.lastError)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color.wbPaper)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            auth.lastError = nil
            focusedField = .email
        }
        .onChange(of: email) { _, _ in auth.lastError = nil }
        .onChange(of: password) { _, _ in auth.lastError = nil }
    }

    // MARK: - Actions

    private func submit() async {
        focusedField = nil
        guard let outcome = await auth.signUpWithEmail(email, password: password, router: router) else {
            return
        }
        switch outcome {
        case .signedIn:
            break
        case .needsVerification(let normalizedEmail):
            path.append(AuthDestination.verify(email: normalizedEmail))
        }
    }
}

// MARK: - Previews

#Preview("EmailSignUpView — Default") {
    @Previewable @State var path = NavigationPath()
    NavigationStack(path: $path) {
        EmailSignUpView(path: $path, mode: .constant(.new), email: .constant("maya@example.com"))
    }
    .environment(AuthStore(client: nil))
    .environment(AppRouter())
}

#Preview("EmailSignUpView — AX5") {
    @Previewable @State var path = NavigationPath()
    NavigationStack(path: $path) {
        EmailSignUpView(path: $path, mode: .constant(.new), email: .constant("maya@example.com"))
    }
    .environment(AuthStore(client: nil))
    .environment(AppRouter())
    .environment(\.dynamicTypeSize, .accessibility5)
}
