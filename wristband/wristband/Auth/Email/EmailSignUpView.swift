//
//  EmailSignUpView.swift
//  wristband
//
//  A05 Sign up with email.
//  Design reference: design/v4/screens/V4SignUp.dc.html
//

import SwiftUI

struct EmailSignUpView: View {

    // MARK: - Copy constants

    static let headline = "Sign up\nwith email."

    // MARK: - Environment & bindings

    @Environment(AuthStore.self) private var auth
    @Environment(AppRouter.self) private var router
    @Binding var path: NavigationPath

    // MARK: - State

    @State private var email = ""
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
                    Text(Self.headline)
                        .wbType(.largeTitle)
                        .foregroundStyle(Color.wbInk)
                        .accessibilityLabel("Sign up with email")
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, Spacing.sm)

                    VStack(alignment: .leading, spacing: 18) { // V4SignUp: gap: 18px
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

                        VStack(alignment: .leading, spacing: 10) { // V4SignUp: margin-top: 10px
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
                    .padding(.top, 26) // V4SignUp: margin-top: 26px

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
                .padding(.bottom, 34) // V4SignUp: padding-bottom: 34px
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
        EmailSignUpView(path: $path)
    }
    .environment(AuthStore(client: nil))
    .environment(AppRouter())
}

#Preview("EmailSignUpView — AX5") {
    @Previewable @State var path = NavigationPath()
    NavigationStack(path: $path) {
        EmailSignUpView(path: $path)
    }
    .environment(AuthStore(client: nil))
    .environment(AppRouter())
    .environment(\.dynamicTypeSize, .accessibility5)
}
