//
//  ForgotPasswordView.swift
//  wristband
//
//  A08 Reset your password.
//  Design reference: design/v4/screens/V4Forgot.dc.html
//

import SwiftUI

struct ForgotPasswordView: View {

    // MARK: - Environment

    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss

    // MARK: - State

    @State private var email: String
    @State private var sentToEmail: String?
    @FocusState private var isEmailFocused: Bool

    init(prefilledEmail: String = "") {
        _email = State(initialValue: prefilledEmail)
    }

    // MARK: - Computed

    private var canSend: Bool {
        EmailAuthValidation.isValidEmail(email) && !auth.isLoading
    }

    // MARK: - Body

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                if let sentEmail = sentToEmail {
                    sentState(email: sentEmail)
                } else {
                    askingState
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, 34)
            .wbAnimation(Motion.standard, value: sentToEmail)
            .wbAnimation(Motion.standard, value: auth.lastError)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.wbPaper)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            auth.lastError = nil
            isEmailFocused = true
        }
        .onChange(of: email) { _, _ in auth.lastError = nil }
    }

    // MARK: - States

    private var askingState: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Reset your\npassword.")
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .accessibilityLabel("Reset your password")
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.sm)

            Text("Enter the email on your account and we'll send a link to set a new password.")
                .wbType(.introBody)
                .foregroundStyle(Color.wbInkMuted)
                .padding(.top, 10) // V4Forgot: margin-top: 10px

            AuthEmailField(
                label: "Email",
                text: $email,
                isFocused: isEmailFocused,
                submitLabel: .send
            ) {
                if canSend {
                    Task { await sendReset() }
                }
            }
            .focused($isEmailFocused)
            .disabled(auth.isLoading)
            .padding(.top, 26) // V4Forgot: margin-top: 26px

            if let error = auth.lastError {
                AuthErrorLine(message: error)
                    .padding(.top, Spacing.sm)
                    .transition(.opacity)
            }

            Button {
                Task { await sendReset() }
            } label: {
                if auth.isLoading {
                    HStack(spacing: Spacing.xs) {
                        ProgressView().tint(.wbSecondary)
                        Text("Sending…")
                    }
                } else {
                    Text("Send reset link")
                }
            }
            .buttonStyle(.wbInk)
            .disabled(!canSend)
            .padding(.top, 22) // V4Forgot: margin-top: 22px
        }
    }

    private func sentState(email: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Circle()
                    .fill(Color.wbAvatar3)
                    .frame(width: 56, height: 56) // V4Forgot: 56×56 #DDF5EC
                Image(systemName: "checkmark")
                    .wbType(.title)
                    .foregroundStyle(Color.wbAvailable)
            }
            .accessibilityHidden(true)
            .padding(.top, Spacing.sm)
            .padding(.bottom, 20) // V4Forgot: margin-bottom: 20px

            Text("Link sent.")
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)

            sentBodyCopy(email: email)
                .padding(.top, 10)

            Button("Back to sign in") {
                dismiss()
            }
            .buttonStyle(.wbInk)
            .padding(.top, 26)

            Button("Send again") {
                auth.lastError = nil
                sentToEmail = nil
                isEmailFocused = true
            }
            .buttonStyle(.wbTextInk)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.top, Spacing.xs)
        }
    }

    private func sentBodyCopy(email: String) -> some View {
        var text = AttributedString("If ")
        text.foregroundColor = .wbInkMuted
        var address = AttributedString(email)
        address.foregroundColor = .wbInk
        address.inlinePresentationIntent = .stronglyEmphasized
        text.append(address)
        var tail = AttributedString(" has an account, a reset link is on its way. It works for 30 minutes.")
        tail.foregroundColor = .wbInkMuted
        text.append(tail)
        return Text(text)
            .wbType(.introBody)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Actions

    private func sendReset() async {
        isEmailFocused = false
        let normalized = EmailAuthValidation.normalizeEmail(email)
        if await auth.sendPasswordReset(email: normalized) {
            sentToEmail = normalized
        }
    }
}

// MARK: - Previews

#Preview("ForgotPasswordView — Asking") {
    NavigationStack {
        ForgotPasswordView(prefilledEmail: "jordan@ualberta.ca")
    }
    .environment(AuthStore(client: nil))
}

#Preview("ForgotPasswordView — AX5") {
    NavigationStack {
        ForgotPasswordView(prefilledEmail: "jordan@ualberta.ca")
    }
    .environment(AuthStore(client: nil))
    .environment(\.dynamicTypeSize, .accessibility5)
}
