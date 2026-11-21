//
//  IntroPageDots.swift
//  wristband
//
//  F9-01: "Page N of 3" dots. V4Intro1: active 20x6 ink capsule, inactive 6x6 #D9D9E0,
//  6pt gap, centred. Decorative geometry, so the dot sizes are fixed.
//

import SwiftUI

struct IntroPageDots: View {

    /// 0-based index of the current page.
    let current: Int
    let total: Int

    private let activeWidth: CGFloat = 20
    private let dotSize: CGFloat = 6
    private let gap: CGFloat = 6

    var body: some View {
        HStack(spacing: gap) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index == current ? Color.wbInk : Color.wbGrabber)
                    .frame(width: index == current ? activeWidth : dotSize, height: dotSize)
            }
        }
        .frame(maxWidth: .infinity)
        .wbAnimation(Motion.standard, value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(current + 1) of \(total)")
    }
}

#Preview("IntroPageDots") {
    VStack(spacing: Spacing.lg) {
        ForEach(0..<3, id: \.self) { IntroPageDots(current: $0, total: 3) }
    }
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}

#Preview("IntroPageDots — AX5") {
    IntroPageDots(current: 1, total: 3)
        .padding(Spacing.lg)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
