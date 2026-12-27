//
//  SetNewPasswordSheet.swift
//  wristband
//
//  Presented from AppRootView when the user returns to Wristband via a
//  password-recovery email link (com.wristband.wristband://auth/reset-password).
//

import SwiftUI

struct SetNewPasswordSheet: View {

    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss

    @State private var password = ""
    @State private var didSave = false
    @FocusState private var isPasswordFocused: Bool

    private var validation: PasswordValidation {
        PasswordValidation.evaluate(password)
    }

    private var canSubmit: Bool {
        validation.isValid && !auth.isLoading
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    if didSave {
                        savedContent
                    } else {
                        formContent
                    }
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, 34)
                .wbAnimation(Motion.standard, value: didSave)
                .wbAnimation(Motion.standard, value: auth.lastError)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.wbPaper)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        auth.isPendingPasswordReset = false
                        dismiss()
                    }
                    .disabled(auth.isLoading)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(auth.isLoading)
        .onAppear {
            auth.lastError = nil
            isPasswordFocused = true
        }
        .onChange(of: password) { _, _ in auth.lastError = nil }
    }

    private var formContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Set a new\npassword.")
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .accessibilityLabel("Set a new password")
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.sm)

            Text("Choose a new password for your Wristband account.")
                .wbType(.introBody)
                .foregroundStyle(Color.wbInkMuted)
                .padding(.top, 10)

            VStack(alignment: .leading, spacing: 10) {
                AuthPasswordField(
                    label: "New password",
                    text: $password,
                    placeholder: "At least 8 characters",
                    contentType: .newPassword,
                    isFocused: isPasswordFocused,
                    submitLabel: .done
                ) {
                    if canSubmit {
                        Task { await savePassword() }
                    }
                }
                .focused($isPasswordFocused)
                .disabled(auth.isLoading)

                PasswordRulesList(validation: validation)
            }
            .padding(.top, 26)

            if let error = auth.lastError {
                AuthErrorLine(message: error)
                    .padding(.top, Spacing.sm)
                    .transition(.opacity)
            }

            Button {
                Task { await savePassword() }
            } label: {
                if auth.isLoading {
                    HStack(spacing: Spacing.xs) {
                        ProgressView().tint(.wbSecondary)
                        Text("Saving…")
                    }
                } else {
                    Text("Update password")
                }
            }
            .buttonStyle(.wbInk)
            .disabled(!canSubmit)
            .padding(.top, 22)
        }
    }

    private var savedContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Circle()
                    .fill(Color.wbAvatar3)
                    .frame(width: 56, height: 56)
                Image(systemName: "checkmark")
                    .wbType(.title)
                    .foregroundStyle(Color.wbAvailable)
            }
            .accessibilityHidden(true)
            .padding(.top, Spacing.sm)
            .padding(.bottom, 20)

            Text("Password updated.")
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)

            Text("Your new password is active.")
                .wbType(.introBody)
                .foregroundStyle(Color.wbInkMuted)
                .padding(.top, 10)

            Button("Done") {
                auth.isPendingPasswordReset = false
                dismiss()
            }
            .buttonStyle(.wbInk)
            .padding(.top, 26)
        }
    }

    private func savePassword() async {
        isPasswordFocused = false
        if await auth.updatePassword(password) {
            didSave = true
        }
    }
}

// MARK: - Previews

#Preview("SetNewPasswordSheet — Default") {
    Color.wbPaper
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            SetNewPasswordSheet()
                .environment(AuthStore(client: nil))
        }
}
