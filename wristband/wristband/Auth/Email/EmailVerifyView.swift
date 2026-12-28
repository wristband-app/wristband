//
//  EmailVerifyView.swift
//  wristband
//
//  A07 Check your email. The email has a 6-digit code, a link, or both, depending on the Supabase
//  template (docs/launch/auth.md), so the copy never promises only a code.
//  Design reference: design/v4/screens/V4Verify.dc.html
//

import SwiftUI

struct EmailVerifyView: View {

    // MARK: - Copy constants

    static let headline = "Check\nyour email."
    private static let resendCooldownSeconds = 30

    // MARK: - Input & environment

    let email: String

    @Environment(AuthStore.self) private var auth
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    // MARK: - State

    @State private var code = ""
    @State private var cooldownRemaining = resendCooldownSeconds
    @State private var resendNotice: String?
    @FocusState private var isCodeFocused: Bool

    // MARK: - Computed

    private var canVerify: Bool {
        EmailAuthValidation.isValidOTP(code) && !auth.isLoading
    }

    private var digits: [String] {
        let chars = Array(code)
        return (0..<EmailAuthValidation.otpLength).map { index in
            index < chars.count ? String(chars[index]) : ""
        }
    }

    private var activeIndex: Int {
        min(code.count, EmailAuthValidation.otpLength - 1)
    }

    // MARK: - Body

    var body: some View {
        GeometryReader { geometry in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Self.headline)
                        .wbType(.largeTitle)
                        .foregroundStyle(Color.wbInk)
                        .accessibilityLabel("Check your email")
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, Spacing.sm)

                    subtitleText
                        .padding(.top, 10) // V4Verify: margin-top: 10px

                    otpInputSection
                        .padding(.top, 28) // V4Verify: margin-top: 28px

                    if let error = auth.lastError {
                        AuthErrorLine(message: error)
                            .padding(.top, Spacing.sm)
                            .transition(.opacity)
                    } else if let resendNotice {
                        Label(resendNotice, systemImage: "checkmark.circle.fill")
                            .wbType(.caption)
                            .foregroundStyle(Color.wbAvailable)
                            .padding(.top, Spacing.sm)
                            .transition(.opacity)
                    }

                    resendSection
                        .padding(.top, 18) // V4Verify: margin-top: 18px

                    Button("Use a different email") {
                        auth.lastError = nil
                        dismiss()
                    }
                    .wbType(.pillLabel)
                    .foregroundStyle(Color.wbOrangeText)
                    .frame(minHeight: 44, alignment: .leading)
                    .padding(.top, 6) // V4Verify: margin-top: 6px
                    .disabled(auth.isLoading)

                    Spacer(minLength: Spacing.xl)

                    Button {
                        Task { await verify() }
                    } label: {
                        if auth.isLoading {
                            HStack(spacing: Spacing.xs) {
                                ProgressView().tint(.wbSecondary)
                                Text("Verifying…")
                            }
                        } else {
                            Text("Verify")
                        }
                    }
                    .buttonStyle(.wbInk)
                    .disabled(!canVerify)
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, 34) // V4Verify: padding-bottom: 34px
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
            isCodeFocused = true
        }
        .task(id: cooldownRemaining > 0) {
            while cooldownRemaining > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                cooldownRemaining = max(0, cooldownRemaining - 1)
            }
        }
    }

    // MARK: - Subviews

    private var subtitleText: some View {
        var text = AttributedString("Tap the link on this phone, or enter the 6-digit code, in the email we sent to ")
        text.foregroundColor = .wbInkMuted
        var address = AttributedString(email)
        address.foregroundColor = .wbInk
        address.inlinePresentationIntent = .stronglyEmphasized
        text.append(address)
        return Text(text)
            .wbType(.introBody)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var otpInputSection: some View {
        ZStack {
            // Hidden real TextField drives iOS keyboard, paste, VoiceOver, and .oneTimeCode AutoFill.
            TextField("", text: Binding(
                get: { code },
                set: { newValue in
                    let sanitized = EmailAuthValidation.sanitizeOTP(newValue)
                    code = sanitized
                    auth.lastError = nil
                    resendNotice = nil
                    if sanitized.count == EmailAuthValidation.otpLength && !auth.isLoading {
                        Task { await verify() }
                    }
                }
            ))
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            .focused($isCodeFocused)
            .frame(width: 1, height: 1)
            .opacity(0.01)
            .accessibilityLabel("6-digit verification code")
            .accessibilityHint("Enter the 6-digit code sent to \(email).")

            HStack(spacing: Spacing.xs) {
                ForEach(0..<EmailAuthValidation.otpLength, id: \.self) { index in
                    otpBox(digit: digits[index], isActive: isCodeFocused && index == activeIndex)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                isCodeFocused = true
            }
            .accessibilityHidden(true)
        }
    }

    private func otpBox(digit: String, isActive: Bool) -> some View {
        ZStack {
            if !digit.isEmpty {
                Text(digit)
                    .wbType(.emptyTitle)
                    .foregroundStyle(Color.wbInk)
            } else if isActive {
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color.wbOrange)
                    .frame(width: 2, height: 28)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 64) // V4Verify: height: 64px
        .background(
            RoundedRectangle(cornerRadius: Radius.shareTile, style: .continuous)
                .fill(Color.wbFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.shareTile, style: .continuous)
                .strokeBorder(isActive ? Color.wbInk : Color.clear, lineWidth: 1.5)
        )
    }

    private var resendSection: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text("Didn't get it? Check your spam folder.")
                .wbType(.profileHandle)
                .foregroundStyle(Color.wbSecondary)

            if cooldownRemaining > 0 {
                Text("Resend in 0:\(String(format: "%02d", cooldownRemaining))")
                    .wbType(.pillLabel)
                    .foregroundStyle(Color.wbInk)
                    .padding(.top, Spacing.xxs)
            } else {
                Button("Resend email") {
                    Task { await resend() }
                }
                .wbType(.pillLabel)
                .foregroundStyle(Color.wbInk)
                .frame(minHeight: 44, alignment: .leading)
                .disabled(auth.isLoading)
            }
        }
    }

    // MARK: - Actions

    private func verify() async {
        isCodeFocused = false
        _ = await auth.verifyEmailOTP(email: email, code: code, router: router)
    }

    private func resend() async {
        resendNotice = nil
        if await auth.resendVerificationEmail(email: email) {
            cooldownRemaining = Self.resendCooldownSeconds
            resendNotice = "We sent a new email to \(email)."
        }
    }
}

// MARK: - Previews

#Preview("EmailVerifyView — Default") {
    NavigationStack {
        EmailVerifyView(email: "jordan@ualberta.ca")
    }
    .environment(AuthStore(client: nil))
    .environment(AppRouter())
}

#Preview("EmailVerifyView — AX5") {
    NavigationStack {
        EmailVerifyView(email: "jordan@ualberta.ca")
    }
    .environment(AuthStore(client: nil))
    .environment(AppRouter())
    .environment(\.dynamicTypeSize, .accessibility5)
}
