//
//  OnboardingProgressDots.swift
//  wristband
//
//  Reusable progress-step indicator for onboarding screens (F1-04).
//  Structure mirrors V4Username.dc.html line 24:
//    44pt height, 12pt horizontal padding, 44pt placeholders on each side,
//    6 equal-width 4pt-tall capsules with 4pt gaps and 8pt internal padding;
//    the `current`-th capsule is Ink, the rest are Hairline.
//
//  Later onboarding steps (photo, city, interests…) reuse this component
//  by passing the appropriate `current` and `total` values.
//

import SwiftUI

// MARK: - OnboardingProgressDots

/// A horizontal strip of equal-width capsule dots showing progress through
/// a multi-step onboarding flow.
///
/// The active step (index 0..<`current`) is filled Ink; inactive steps are
/// Hairline. The entire strip is hidden from VoiceOver as a visual decoration;
/// the wrapper announces "Step N of M" as a single combined element.
struct OnboardingProgressDots: View {

    /// The 1-based index of the current step (1 = first dot is Ink).
    let current: Int
    /// Total number of steps (dots).
    let total: Int

    var body: some View {
        HStack(spacing: 0) {
            // Left placeholder matching the HTML's 44px spacer div.
            Color.clear
                .frame(width: 44)

            // Dot strip: flex:1, gap:4px, padding:0 8px (V4Username line 24).
            HStack(spacing: Spacing.xxs) {
                ForEach(0..<total, id: \.self) { index in
                    Capsule()
                        .fill(index < current ? Color.wbInk : Color.wbHairline)
                        .frame(height: 4)
                        // Equal widths: each dot gets (available width – gaps) / total.
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Spacing.xs)
            .frame(maxWidth: .infinity)

            // Right placeholder matching the HTML's 44px spacer div.
            Color.clear
                .frame(width: 44)
        }
        .padding(.horizontal, Spacing.sm) // 12pt — V4Username outer container padding
        .frame(height: 44)
        // Announce the progress as one element; individual dots are decorative.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current) of \(total)")
    }
}

// MARK: - Previews

#Preview("OnboardingProgressDots — step 1 of 6") {
    OnboardingProgressDots(current: 1, total: 6)
        .background(Color.wbPaper)
}

#Preview("OnboardingProgressDots — step 3 of 6") {
    OnboardingProgressDots(current: 3, total: 6)
        .background(Color.wbPaper)
}

#Preview("OnboardingProgressDots — AX5") {
    OnboardingProgressDots(current: 1, total: 6)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
