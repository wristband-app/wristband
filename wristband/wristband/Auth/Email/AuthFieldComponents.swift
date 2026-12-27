//
//  AuthFieldComponents.swift
//  wristband
//
//  Shared form primitives for email/password auth and account management screens.
//  Values match design/v4/screens/V4SignUp.dc.html, V4SignIn.dc.html, V4Forgot.dc.html:
//    • Overline label (11/800 +1.2 uppercase, wbSecondary)
//    • 52pt min-height field box, Radius.field (12pt), wbFill background,
//      1.5pt wbInk border when focused
//    • 17/600 fieldInput text
//    • Show/Hide password toggle with 44pt minimum touch target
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
            Text(label.uppercased())
                .wbType(.overline)
                .foregroundStyle(Color.wbSecondary)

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
                }
            }
            .padding(.horizontal, 14) // V4SignUp: padding 0 14px
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .fill(Color.wbFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .strokeBorder(isFocused ? Color.wbInk : Color.clear, lineWidth: 1.5)
            )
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
            Text(label.uppercased())
                .wbType(.overline)
                .foregroundStyle(Color.wbSecondary)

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
            .padding(.leading, 14) // V4SignUp: padding 0 6px 0 14px
            .padding(.trailing, 6)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .fill(Color.wbFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .strokeBorder(isFocused ? Color.wbInk : Color.clear, lineWidth: 1.5)
            )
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
