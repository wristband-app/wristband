//
//  OnboardingSkipButton.swift
//  wristband
//
//  F9-01: shared "Skip" control for every onboarding step.
//  V4Intro1: 16px/600, #6E6E7A, 44pt tall. V4Photo: 8pt horizontal padding.
//

import SwiftUI

struct OnboardingSkipButton: View {

    let hint: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Skip")
                .wbType(.linkRow)
                .foregroundStyle(Color.wbSecondary)
                .padding(.horizontal, Spacing.xs)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Skip")
        .accessibilityHint(hint)
    }
}

#Preview("OnboardingSkipButton") {
    OnboardingSkipButton(hint: "Skips the introduction") {}
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("OnboardingSkipButton — AX5") {
    OnboardingSkipButton(hint: "Skips the introduction") {}
        .padding(Spacing.lg)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
