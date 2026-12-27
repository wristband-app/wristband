//
//  AccountSettingsView.swift
//  wristband
//
//  B19 Email and password / Sign-in methods (F10-04).
//  Design reference: design/v4/screens/V4Account.dc.html
//  Pushed from SettingsSheet inside its NavigationStack.
//

import SwiftUI

struct AccountSettingsView: View {

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(AuthStore.self) private var auth

    @State private var showChangeEmail = false
    @State private var showChangePassword = false
    @State private var statusMessage: String?

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Email and\npassword")
                    .wbType(.largeTitle)
                    .foregroundStyle(Color.wbInk)
                    .accessibilityLabel("Email and password")
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.xs)

                if let statusMessage {
                    Label(statusMessage, systemImage: "checkmark.circle.fill")
                        .wbType(.caption)
                        .foregroundStyle(Color.wbAvailable)
                        .padding(.horizontal, Spacing.lg)
                        .padding(.top, Spacing.md)
                        .transition(.opacity)
                }

                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        statusMessage = nil
                        showChangeEmail = true
                    } label: {
                        accountRow(
                            title: "Email",
                            value: auth.currentEmail ?? "Not set",
                            showsChevron: true
                        )
                    }
                    .buttonStyle(.plain)

                    divider

                    Button {
                        statusMessage = nil
                        showChangePassword = true
                    } label: {
                        accountRow(
                            title: "Password",
                            value: auth.hasEmailIdentity ? "Change" : "Set password",
                            showsChevron: true
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 18) // V4Account: margin-top: 18px

                Text("SIGN-IN METHODS")
                    .wbType(.overline)
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, 22) // V4Account: margin-top: 22px
                    .padding(.bottom, Spacing.xs)

                VStack(alignment: .leading, spacing: 0) {
                    accountRow(
                        title: "Sign in with Apple",
                        value: auth.hasAppleIdentity ? "On" : "Off",
                        showsChevron: false
                    )
                    divider
                    accountRow(
                        title: "Google",
                        value: auth.hasGoogleIdentity ? "On" : "Off",
                        showsChevron: false
                    )
                    divider
                    accountRow(
                        title: "Email and password",
                        value: auth.hasEmailIdentity ? "On" : "Off",
                        showsChevron: false
                    )
                }
            }
            .padding(.bottom, 40)
            .wbAnimation(Motion.standard, value: statusMessage)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.wbPaper)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showChangeEmail) {
            ChangeEmailSheet(currentEmail: auth.currentEmail ?? "") { updatedEmail in
                statusMessage = "Confirmation link sent to \(updatedEmail)."
            }
        }
        .sheet(isPresented: $showChangePassword) {
            ChangePasswordSheet(hasExistingPassword: auth.hasEmailIdentity) {
                statusMessage = "Password updated."
            }
        }
    }

    // MARK: - Subviews

    private func accountRow(title: String, value: String, showsChevron: Bool) -> some View {
        // Title over value at accessibility sizes, where side by side would split words.
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let pair = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 10))

        return HStack(spacing: 10) { // V4Account: gap: 10px
            pair {
                Text(title)
                    .wbType(.linkRow)
                    .foregroundStyle(Color.wbInk)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(value)
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
                    .multilineTextAlignment(isLarge ? .leading : .trailing)
                    .lineLimit(isLarge ? nil : 1)
                    .truncationMode(.middle) // keeps both ends of a long relay address
            }

            if showsChevron {
                Image(systemName: "chevron.right")
                    .imageScale(.small)
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading) // V4Account: min-height: 52px
        .padding(.horizontal, Spacing.lg)
        .contentShape(Rectangle())
    }

    private var divider: some View {
        Color.wbHairline
            .frame(height: 1)
            .padding(.horizontal, Spacing.lg)
    }
}

// MARK: - ChangeEmailSheet

private struct ChangeEmailSheet: View {

    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss

    let currentEmail: String
    let onRequested: (String) -> Void

    @State private var email: String
    @FocusState private var isFocused: Bool

    init(currentEmail: String, onRequested: @escaping (String) -> Void) {
        self.currentEmail = currentEmail
        self.onRequested = onRequested
        _email = State(initialValue: currentEmail)
    }

    private var normalizedEmail: String {
        EmailAuthValidation.normalizeEmail(email)
    }

    private var canSave: Bool {
        EmailAuthValidation.isValidEmail(normalizedEmail)
            && normalizedEmail != EmailAuthValidation.normalizeEmail(currentEmail)
            && !auth.isLoading
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Change email")
                        .wbType(.profileName)
                        .foregroundStyle(Color.wbInk)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, Spacing.sm)

                    Text("We'll send a confirmation link to your new email address before making the switch.")
                        .wbType(.introBody)
                        .foregroundStyle(Color.wbInkMuted)
                        .padding(.top, Spacing.xs)

                    AuthEmailField(
                        label: "New email",
                        text: $email,
                        showsValidCheck: true,
                        isFocused: isFocused,
                        submitLabel: .done
                    ) {
                        if canSave { Task { await save() } }
                    }
                    .focused($isFocused)
                    .disabled(auth.isLoading)
                    .padding(.top, Spacing.lg)

                    if let error = auth.lastError {
                        AuthErrorLine(message: error)
                            .padding(.top, Spacing.sm)
                    }

                    Button {
                        Task { await save() }
                    } label: {
                        if auth.isLoading {
                            HStack(spacing: Spacing.xs) {
                                ProgressView().tint(.wbSecondary)
                                Text("Sending…")
                            }
                        } else {
                            Text("Update email")
                        }
                    }
                    .buttonStyle(.wbInk)
                    .disabled(!canSave)
                    .padding(.top, Spacing.lg)
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, Spacing.lg)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.wbPaper)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(auth.isLoading)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            auth.lastError = nil
            isFocused = true
        }
        .onChange(of: email) { _, _ in auth.lastError = nil }
    }

    private func save() async {
        isFocused = false
        if await auth.updateEmail(normalizedEmail) {
            onRequested(normalizedEmail)
            dismiss()
        }
    }
}

// MARK: - ChangePasswordSheet

private struct ChangePasswordSheet: View {

    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss

    let hasExistingPassword: Bool
    let onUpdated: () -> Void

    @State private var password = ""
    @FocusState private var isFocused: Bool

    private var validation: PasswordValidation {
        PasswordValidation.evaluate(password)
    }

    private var canSave: Bool {
        validation.isValid && !auth.isLoading
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(hasExistingPassword ? "Change password" : "Set a password")
                        .wbType(.profileName)
                        .foregroundStyle(Color.wbInk)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, Spacing.sm)

                    VStack(alignment: .leading, spacing: 10) {
                        AuthPasswordField(
                            label: "New password",
                            text: $password,
                            placeholder: "At least 8 characters",
                            contentType: .newPassword,
                            isFocused: isFocused,
                            submitLabel: .done
                        ) {
                            if canSave { Task { await save() } }
                        }
                        .focused($isFocused)
                        .disabled(auth.isLoading)

                        PasswordRulesList(validation: validation)
                    }
                    .padding(.top, Spacing.lg)

                    if let error = auth.lastError {
                        AuthErrorLine(message: error)
                            .padding(.top, Spacing.sm)
                    }

                    Button {
                        Task { await save() }
                    } label: {
                        if auth.isLoading {
                            HStack(spacing: Spacing.xs) {
                                ProgressView().tint(.wbSecondary)
                                Text("Saving…")
                            }
                        } else {
                            Text("Save password")
                        }
                    }
                    .buttonStyle(.wbInk)
                    .disabled(!canSave)
                    .padding(.top, Spacing.lg)
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, Spacing.lg)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.wbPaper)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(auth.isLoading)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            auth.lastError = nil
            isFocused = true
        }
        .onChange(of: password) { _, _ in auth.lastError = nil }
    }

    private func save() async {
        isFocused = false
        if await auth.updatePassword(password) {
            onUpdated()
            dismiss()
        }
    }
}

// MARK: - Previews

#Preview("AccountSettingsView — Default") {
    NavigationStack {
        AccountSettingsView()
    }
    .environment(AuthStore(client: nil))
}

#Preview("AccountSettingsView — AX5") {
    NavigationStack {
        AccountSettingsView()
    }
    .environment(AuthStore(client: nil))
    .environment(\.dynamicTypeSize, .accessibility5)
}
