//
//  AuthFieldComponents.swift
//  wristband
//
//  Shared form primitives for email/password auth and account management screens.
//  Values match design/v8/Account.dc.html.
//

import SwiftUI

// MARK: - AuthEmailField

struct AuthEmailField: View {

    let label: String
    @Binding var text: String
    var placeholder: String = "you@example.com"
    var showsValidCheck: Bool = false
    var isFocused: Bool = false
    var submitLabel: SubmitLabel = .next
    var onSubmit: () -> Void = {}

    private var isValid: Bool {
        EmailAuthValidation.isValidEmail(text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label)
                .wbType(.pillLabel)
                .foregroundStyle(Color.wbInk)
                .accessibilityHidden(true)

            HStack(spacing: Spacing.xs) {
                TextField(placeholder, text: $text)
                    .wbType(.fieldInput)
                    .foregroundStyle(Color.wbInk)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.emailAddress)
                    .submitLabel(submitLabel)
                    .onSubmit(onSubmit)
                    .accessibilityLabel(label)

                if showsValidCheck && isValid {
                    Image(systemName: "checkmark")
                        .wbType(.pillLabel)
                        .foregroundStyle(Color.wbAvailable)
                        .accessibilityHidden(true)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .wbFieldBox(outline: isFocused ? .wbInk : .clear)
            .wbAnimation(Motion.arrival, value: showsValidCheck && isValid)
        }
    }
}

// MARK: - AuthPasswordField

struct AuthPasswordField: View {

    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var contentType: UITextContentType = .password
    var isFocused: Bool = false
    var submitLabel: SubmitLabel = .done
    var onSubmit: () -> Void = {}

    @State private var isRevealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label)
                .wbType(.pillLabel)
                .foregroundStyle(Color.wbInk)
                .accessibilityHidden(true)

            HStack(spacing: Spacing.xs) {
                Group {
                    if isRevealed {
                        TextField(placeholder, text: $text)
                    } else {
                        SecureField(placeholder, text: $text)
                    }
                }
                .wbType(.fieldInput)
                .foregroundStyle(Color.wbInk)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(contentType)
                .submitLabel(submitLabel)
                .onSubmit(onSubmit)
                .accessibilityLabel(label)

                Button(isRevealed ? "Hide" : "Show") {
                    isRevealed.toggle()
                }
                .wbType(.pillLabel)
                .foregroundStyle(Color.wbInk)
                .padding(.horizontal, 10) // V4SignUp: padding 0 10px
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityLabel(isRevealed ? "Hide password" : "Show password")
            }
            .padding(.trailing, -Spacing.xs)
            .wbFieldBox(outline: isFocused ? .wbInk : .clear)
        }
    }
}

// MARK: - PasswordRulesList

/// Live password strength checklist matching V4SignUp.dc.html lines 34–36.
/// Uses icon + text so meaning is never carried by colour alone.
struct PasswordRulesList: View {

    let validation: PasswordValidation

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ruleRow(label: "8 or more characters", met: validation.hasMinLength)
            ruleRow(label: "At least one number", met: validation.hasNumber)
        }
    }

    private func ruleRow(label: String, met: Bool) -> some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: met ? "checkmark.circle.fill" : "circle")
                .imageScale(.small)
                .foregroundStyle(met ? Color.wbAvailable : Color.wbSecondary)
                .contentTransition(.symbolEffect(.replace))
                .wbAnimation(Motion.standard, value: met)
                .accessibilityHidden(true)

            Text(label)
                .wbType(.meta)
                .foregroundStyle(met ? Color.wbAvailable : Color.wbSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(met ? "Met" : "Not met")
    }
}

// MARK: - AuthErrorLine

/// Inline error message paired with an icon (never colour alone).
struct AuthErrorLine: View {

    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle")
            .wbType(.caption)
            .foregroundStyle(Color.wbInputError)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isStaticText)
    }
}

// MARK: - Previews

#Preview("AuthFieldComponents") {
    @Previewable @State var email = "jordan@ualberta.ca"
    @Previewable @State var password = "encore7"
    VStack(spacing: Spacing.lg) {
        AuthEmailField(label: "Email", text: $email, showsValidCheck: true)
        AuthPasswordField(label: "Password", text: $password, placeholder: "At least 8 characters", isFocused: true)
        PasswordRulesList(validation: PasswordValidation.evaluate(password))
        AuthErrorLine(message: "Incorrect email or password.")
    }
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}
