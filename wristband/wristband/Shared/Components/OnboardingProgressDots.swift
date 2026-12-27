//
//  OnboardingProgressDots.swift
//  wristband
//
//  Reusable progress-step indicator for onboarding screens (F1-04).
//  Structure mirrors V4Username.dc.html line 24:
//    44pt height, 12pt horizontal padding, 44pt placeholders on each side,
//    equal-width 4pt-tall capsules with 4pt gaps and 8pt internal padding;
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
/// Hairline. The capsule strip announces "Step N of M" as a single combined element.
struct OnboardingProgressDots<Leading: View, Trailing: View>: View {

    /// The 1-based index of the current step (1 = first dot is Ink).
    let current: Int
    /// Total number of steps (dots).
    let total: Int
    private let leading: Leading
    private let trailing: Trailing

    /// Strip with 44pt clear placeholders on each side (Username).
    init(current: Int, total: Int) where Leading == OnboardingDotsPlaceholder, Trailing == OnboardingDotsPlaceholder {
        self.init(current: current, total: total, leading: { OnboardingDotsPlaceholder() }, trailing: { OnboardingDotsPlaceholder() })
    }

    /// Strip with a Back control and a Skip control (V4Photo).
    init(current: Int, total: Int, @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.current = current
        self.total = total
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 0) {
            leading

            // Dot strip: flex:1, gap:4px, padding:0 8px (V4Username line 24).
            HStack(spacing: Spacing.xxs) {
                ForEach(0..<total, id: \.self) { index in
                    Capsule()
                        .fill(index < current ? Color.wbInk : Color.wbHairline)
                        .frame(height: 4)
                        // Equal widths: each dot gets (available width – gaps) / total.
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, Spacing.xs)
            .frame(maxWidth: .infinity)
            // Announce the progress as one element; the controls on either side stay reachable.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(current) of \(total)")

            trailing
        }
        .padding(.horizontal, Spacing.sm) // 12pt — V4Username outer container padding
        .frame(minHeight: 44)
    }
}

/// The HTML's 44px spacer div on either side of the dots.
struct OnboardingDotsPlaceholder: View {
    var body: some View { Color.clear.frame(width: 44, height: 44) } // no height would stretch the strip
}

// MARK: - Previews

#Preview("OnboardingProgressDots — step 1") {
    OnboardingProgressDots(current: 1, total: OnboardingProgress.totalSteps)
        .background(Color.wbPaper)
}

#Preview("OnboardingProgressDots — step 3") {
    OnboardingProgressDots(current: 3, total: OnboardingProgress.totalSteps)
        .background(Color.wbPaper)
}

#Preview("OnboardingProgressDots — AX5") {
    OnboardingProgressDots(current: 1, total: OnboardingProgress.totalSteps)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("OnboardingProgressDots — Back and Skip") {
    OnboardingProgressDots(current: 2, total: OnboardingProgress.totalSteps, leading: {
        Image(systemName: "chevron.left").frame(width: 44, height: 44)
    }, trailing: {
        OnboardingSkipButton(hint: "Skips this step") {}
    })
    .background(Color.wbPaper)
}

#Preview("OnboardingProgressDots — Back and Skip, AX5") {
    OnboardingProgressDots(current: 2, total: OnboardingProgress.totalSteps, leading: {
        Image(systemName: "chevron.left").frame(width: 44, height: 44)
    }, trailing: {
        OnboardingSkipButton(hint: "Skips this step") {}
    })
    .background(Color.wbPaper)
    .environment(\.dynamicTypeSize, .accessibility5)
}
