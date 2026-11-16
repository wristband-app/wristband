//
//  WelcomeViewCopyTests.swift
//  wristbandTests
//
//  Swift Testing suite for F1-02 Welcome screen copy acceptance criteria.
//  Spec: .pipeline/f1-welcome/spec.md AC-13
//
//  Pins the four copy constants on WelcomeView. Any wording change must update
//  both the view and these tests — deliberate friction per spec AC-8 (copy drift).
//

import Testing
@testable import wristband

@MainActor
@Suite("WelcomeView copy constants")
struct WelcomeViewCopyTests {

    @Test("Headline reads \"Start your\\ncollection.\"")
    func headlineIsStartYourCollection() {
        #expect(
            WelcomeView.headline == "Start your\ncollection.",
            "WelcomeView.headline: got \"\(WelcomeView.headline)\""
        )
    }

    @Test("Subtitle is the account-creation sentence")
    func subtitleIsAccountCreationSentence() {
        #expect(
            WelcomeView.subtitle == "Create an account to keep your wristbands and find your friends.",
            "WelcomeView.subtitle: got \"\(WelcomeView.subtitle)\""
        )
    }

    @Test("Primary button label is \"Continue with Apple\"")
    func continueWithAppleLabelIsContinueWithApple() {
        #expect(
            WelcomeView.continueWithAppleLabel == "Continue with Apple",
            "WelcomeView.continueWithAppleLabel: got \"\(WelcomeView.continueWithAppleLabel)\""
        )
    }

    @Test("Terms line reads \"By continuing you agree to the Terms and Privacy Policy.\"")
    func termsLineIsExactSentence() {
        #expect(
            WelcomeView.termsLine == "By continuing you agree to the Terms and Privacy Policy.",
            "WelcomeView.termsLine: got \"\(WelcomeView.termsLine)\""
        )
    }
}
