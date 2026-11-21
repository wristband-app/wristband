//
//  IntroSlidesView.swift
//  wristband
//
//  F9-01: intro slides A01-A03 (V4Intro1/2/3.dc.html). Top bar (mark + Skip), a
//  swipeable pager, then page dots and the CTA pinned below so they never scroll away.
//  Off-grid values (8, 10, 26, 22, 34) are HTML values per the 2026-11-14 rule.
//

import SwiftUI

struct IntroSlidesView: View {

    let onDone: () -> Void

    init(initialPage: IntroSlide = .wristband, onDone: @escaping () -> Void) {
        _page = State(initialValue: initialPage)
        self.onDone = onDone
    }

    @State private var page: IntroSlide
    @AccessibilityFocusState private var focusedHeadline: IntroSlide?
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var overrideReduceMotion

    /// V4Intro1: dots margin 26px 0 22px.
    private let dotsTopGap: CGFloat = 26
    private let dotsBottomGap: CGFloat = 22
    /// V4Intro1: padding-bottom 34px.
    private let bottomInset: CGFloat = 34
    /// V4Intro1: mark is 30x30.
    private let markSize: CGFloat = 30

    var body: some View {
        VStack(spacing: 0) {
            topBar
            TabView(selection: $page) {
                ForEach(IntroSlide.allCases) { slide in
                    IntroSlidePage(slide: slide, headlineFocus: $focusedHeadline)
                        .tag(slide)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            bottomBlock
        }
        .background(Color.wbPaper)
    }

    private var topBar: some View {
        HStack {
            ThreeRingMark(middleStroke: .wbOrange)
                .scaleEffect(markSize / 132)
                .frame(width: markSize, height: markSize)
            Spacer()
            OnboardingSkipButton(hint: "Skips the introduction", action: onDone)
        }
        .padding(.horizontal, Spacing.lg)
        .frame(minHeight: 44)
    }

    private var bottomBlock: some View {
        VStack(spacing: 0) {
            IntroPageDots(current: page.rawValue, total: IntroSlide.allCases.count)
                .padding(.top, dotsTopGap)
                .padding(.bottom, dotsBottomGap)
            Button(page.ctaTitle, action: continueTapped)
                .buttonStyle(.wbInk)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.bottom, bottomInset)
    }

    private func continueTapped() {
        guard let next = IntroSlide(rawValue: page.rawValue + 1) else {
            onDone()
            return
        }
        withAnimation(systemReduceMotion || overrideReduceMotion ? nil : Motion.standard) {
            page = next
        }
        focusedHeadline = next
    }
}

// MARK: - IntroSlidePage

/// One slide: flexible art above headline and body, scrollable at large text sizes.
struct IntroSlidePage: View {

    let slide: IntroSlide
    var headlineFocus: AccessibilityFocusState<IntroSlide?>.Binding

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// V4Intro1: art margin-top 8px; body margin-top 10px.
    private let artTopMargin: CGFloat = 8
    private let bodyTopGap: CGFloat = 10

    var body: some View {
        GeometryReader { geometry in
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    IntroSlideArt(slide: slide)
                        .padding(.top, artTopMargin)
                    Text(dynamicTypeSize.isAccessibilitySize ? slide.headlineSpoken : slide.headline)
                        .wbType(.largeTitle)
                        .foregroundStyle(Color.wbInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel(slide.headlineSpoken)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused(headlineFocus, equals: slide)
                    Text(slide.body)
                        .wbType(.introBody)
                        .foregroundStyle(Color.wbInkMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, bodyTopGap)
                }
                .padding(.horizontal, Spacing.lg)
                .frame(minHeight: geometry.size.height)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

// MARK: - Previews

#Preview("IntroSlidesView — 1") {
    IntroSlidesView(onDone: {})
}

#Preview("IntroSlidesView — 2") {
    IntroSlidesView(initialPage: .rank, onDone: {})
}

#Preview("IntroSlidesView — 3") {
    IntroSlidesView(initialPage: .friends, onDone: {})
}

#Preview("IntroSlidesView — 1 AX5") {
    IntroSlidesView(onDone: {})
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("IntroSlidesView — 2 AX5") {
    IntroSlidesView(initialPage: .rank, onDone: {})
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("IntroSlidesView — 3 AX5") {
    IntroSlidesView(initialPage: .friends, onDone: {})
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("IntroSlidesView — Reduce Motion") {
    IntroSlidesView(onDone: {})
        .environment(\.wbReduceMotion, true)
}
