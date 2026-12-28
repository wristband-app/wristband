//
//  OnboardingTopBar.swift
//  wristband
//
//  Back, one ring per step, Skip (design/v8/You.dc.html). The ring for the step you just reached
//  pops in; the ones ahead stay grey.
//

import SwiftUI

struct OnboardingTopBar: View {

    /// 1-based.
    let current: Int
    var total = OnboardingProgress.totalSteps
    var isLocked = false
    var onBack: (() -> Void)?
    /// VoiceOver hint for Skip, e.g. "Skips choosing a city".
    var skipHint = ""
    var onSkip: (() -> Void)?

    @State private var filled: Int

    init(current: Int, total: Int = OnboardingProgress.totalSteps, isLocked: Bool = false,
         onBack: (() -> Void)? = nil, skipHint: String = "", onSkip: (() -> Void)? = nil) {
        self.current = current
        self.total = total
        self.isLocked = isLocked
        self.onBack = onBack
        self.skipHint = skipHint
        self.onSkip = onSkip
        _filled = State(initialValue: current - 1)
    }

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Group {
                if let onBack { WBCircleButton("Back", systemImage: "chevron.left", action: onBack) }
            }
            .frame(minWidth: Spacing.touchTarget, alignment: .leading)
            HStack(spacing: 5) { // v8 You
                ForEach(0..<total, id: \.self) { ring($0) }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(current) of \(total)")
            Group {
                if let onSkip {
                    Button("Skip", action: onSkip)
                        .buttonStyle(.wbTextInk)
                        .accessibilityHint(skipHint)
                }
            }
            .frame(minWidth: Spacing.touchTarget, alignment: .trailing)
        }
        .disabled(isLocked)
        .padding(.horizontal, Spacing.lg)
        .frame(minHeight: Spacing.topBar)
        .onAppear { filled = current }
    }

    private func ring(_ index: Int) -> some View {
        let isFilled = index < filled
        let hue = BandStyle.Hue.allCases[index % BandStyle.Hue.allCases.count]
        return Ellipse()
            .stroke(isFilled ? BandStyle(hue: hue, pattern: .lines).color : Color.wbHairline, lineWidth: 5)
            .frame(width: 23, height: 11)
            .rotationEffect(.degrees(index.isMultiple(of: 2) ? -7 : 7))
            .frame(width: 30, height: 18)
            .wbMotionScale(isFilled || index != current - 1 ? 1 : 0.5)
            .wbAnimation(Motion.arrival, value: filled)
    }
}

/// The title and one line under it that open every step.
struct OnboardingTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .wbType(.introBody)
                    .foregroundStyle(Color.wbSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Top bar") {
    VStack(spacing: Spacing.xl) {
        OnboardingTopBar(current: 1)
        OnboardingTopBar(current: 4, onBack: {}, onSkip: {})
        OnboardingTitle(title: "Who do you love live?", subtitle: "We'll find their shows.").padding(Spacing.lg)
    }
}

#Preview("Top bar, AX5") {
    OnboardingTopBar(current: 4, onBack: {}, onSkip: {}).environment(\.dynamicTypeSize, .accessibility5)
}
