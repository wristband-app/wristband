//
//  UsernameView.swift
//  wristband
//
//  A09 Username — minimal placeholder. F1-04 replaces this entire file with the
//  real username-picker form.
//
//  F1-03: Apple sign-in wiring. This view exists only to give first-time Apple
//  sign-in users a landing screen before F1-04 ships. It has no inputs and no
//  persistence.
//
//  Design: paper background, centred content block, design-system type tokens only.
//

import SwiftUI

// MARK: - UsernameView

/// A09 Username placeholder screen.
///
/// Shown when a signed-in user has not yet chosen a username (F1-03 routing).
/// Replace entirely in F1-04 with the real username-picker.
///
/// No form, no persistence, no view model.
struct UsernameView: View {

    // MARK: - Copy constants

    /// Screen title. Placeholder copy per spec open question Q4.
    static let titleCopy = "Pick a username."
    /// Body copy below the title. Placeholder copy per spec open question Q4.
    static let subtitleCopy = "Coming in F1-04."

    // MARK: - Body

    var body: some View {
        VStack(spacing: Spacing.sm) {
            Text(Self.titleCopy)
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Surfaces "Pick a username, placeholder" to VoiceOver so the placeholder
                // nature of the screen is communicated. Spec AC requirement.
                .accessibilityLabel("Pick a username, placeholder")

            Text(Self.subtitleCopy)
                .wbType(.introBody)
                .foregroundStyle(Color.wbInkMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Spacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .background(Color.wbPaper)
    }
}

// MARK: - Previews

#Preview("UsernameView — Default") {
    UsernameView()
}

#Preview("UsernameView — AX5") {
    UsernameView()
        .environment(\.dynamicTypeSize, .accessibility5)
}
