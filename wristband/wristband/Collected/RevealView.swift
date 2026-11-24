//
//  RevealView.swift
//  wristband
//
//  B10 Reveal — full-screen cover presented after a wristband is collected (F4-03).
//  Design reference: design/v4/screens/V4Reveal.dc.html
//  Motion reference: design/v4/screens/V4Motion.dc.html ("Collect the wristband" row)
//
//  Surface: wbNight (#0E0E11). Single orange action: Share CTA (opens ShareView, F8-01).
//  Arrival: Motion.arrival spring (response 0.40, damping 0.8) with a landing haptic
//  fired in the withAnimation completion (the frame the band stops moving).
//  Reduce Motion: 0.2s cross-fade (opacity only); no translate; haptic still fires.
//

import SwiftUI
import Accessibility

// MARK: - RevealView

/// B10 Reveal full-screen cover.
///
/// Presents on `wbNight`. Shows the just-collected wristband with an arrival spring
/// animation, an orange Share CTA (opens ShareView), and a Done link that returns the user
/// to the Profile tab.
///
/// - Parameters:
///   - wristband: The wristband to display (built by `EventDetailViewModel.collect`).
///   - outcome: `.posted` or `.queued`. When `.queued`, shows the offline status line.
///   - onDone: Called when the user taps Done. The caller (EventDetailView) dismisses
///     the cover and routes to Profile.
struct RevealView: View {

    let wristband: Wristband
    let outcome: LogOutcome
    /// Plain-language note about photos that didn't attach. nil when there is nothing to say.
    var photoNotice: String? = nil
    let onDone: () -> Void

    // MARK: - Private state

    /// Drives the arrival animation. `false` = pre-land pose; `true` = resting pose.
    @State private var isLanded: Bool = false
    /// Toggles on each landing to trigger `Haptics.land()` exactly once per presentation.
    @State private var landHaptic: Bool = false
    /// Guards against double-firing the animation on unexpected reappears.
    @State private var hasAnimated: Bool = false
    /// Presents the Share cover. Separate from the Reveal cover, so closing Share leaves Reveal up.
    @State private var showShare: Bool = false

    // MARK: - Environment

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var wbReduceMotionOverride
    private var reduceMotion: Bool { systemReduceMotion || wbReduceMotionOverride }

    // MARK: - Body

    var body: some View {
        ZStack {
            Color.wbNight
                .ignoresSafeArea()

            orangeGlow

            // Scrolls only when content outgrows the screen (AX sizes); otherwise fills it.
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        serialOverline

                        collectedHeadline

                        // V4Reveal line 28: 104pt above the band; shrinks first at large text sizes.
                        Spacer(minLength: 0).frame(maxHeight: 104)

                        wristbandLayer
                            // Keep the band at its natural height so it doesn't absorb the free space.
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 0)

                        if outcome == .queued {
                            offlineStatusLine
                                .padding(.bottom, Spacing.sm)
                        }

                        if let photoNotice {
                            noticeLine(photoNotice)
                                .padding(.bottom, Spacing.sm)
                        }

                        shareCTA
                            .padding(.top, Spacing.sm)

                        doneLink
                            .padding(.top, Spacing.xs)
                    }
                    .padding(.horizontal, Spacing.lg)
                    .padding(.bottom, Spacing.lg)
                    .frame(minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .onAppear {
            guard !hasAnimated else { return }
            hasAnimated = true

            let animation = Motion.resolved(Motion.arrival, reduceMotion: reduceMotion)
            withAnimation(animation) {
                isLanded = true
            } completion: {
                landHaptic.toggle()
            }

            // Post a VoiceOver announcement so the user learns the outcome immediately.
            let notice = photoNotice.map { " \($0)" } ?? ""
            AccessibilityNotification.Announcement("Collected. \(wristband.eventName).\(notice)").post()
        }
        .sensoryFeedback(Haptics.land(), trigger: landHaptic)
        .fullScreenCover(isPresented: $showShare) { ShareView(wristband: wristband) }
        .sensoryFeedback(Haptics.sheetOpen(), trigger: showShare) { _, new in new }
        // Dark preference lights the status bar; content stays on the light tokens (Night is fixed).
        .environment(\.colorScheme, .light)
        .preferredColorScheme(.dark)
    }

    // MARK: - Orange glow

    /// Radial orange glow behind the wristband hero.
    private var orangeGlow: some View {
        Circle()
            .fill(Color.wbOrange)
            .blur(radius: 32)
            .opacity(0.5)
            .frame(width: 220, height: 220)
            // Allow it to be decorative and not interfere with layout.
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: - Serial overline

    /// "WRISTBAND" or "WRISTBAND NO. 0024" when a serial is available (edit path / A5).
    private var serialOverline: some View {
        let text = wristband.serial.map { String(format: "WRISTBAND NO. %04d", $0) } ?? "WRISTBAND"
        return Text(text)
            .wbType(.overline)
            .foregroundStyle(Color.wbSecondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, Spacing.xxl + Spacing.xl) // 56pt below the safe area — V4Reveal
            // Decorative label — "Collected." headline is the VoiceOver heading.
            .accessibilityHidden(true)
    }

    // MARK: - "Collected." headline

    private var collectedHeadline: some View {
        Text("Collected.")
            .wbType(.display)
            .foregroundStyle(Color.wbPaper)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, Spacing.xs)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Wristband hero layer

    private var wristbandLayer: some View {
        WristbandView(wristband: wristband, size: .hero, variant: .yours, pageColor: .wbNight)
            .rotationEffect(.degrees(-5))
            .shadow(color: .black.opacity(0.5), radius: 17, y: 22)
            // Offset and opacity driven by isLanded.
            // Under Reduce Motion, offset stays at 0 (no travel); only opacity animates.
            .offset(y: (reduceMotion || isLanded) ? 0 : 140)
            .opacity(isLanded ? 1 : 0)
    }

    // MARK: - Offline status line

    private var offlineStatusLine: some View {
        noticeLine("Saved on this phone. Will post when you're back online.")
    }

    private func noticeLine(_ text: String) -> some View {
        Text(text)
            .wbType(.caption)
            .foregroundStyle(Color.wbPaper)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: - Share CTA

    /// Orange "Share to your story" button.
    private var shareCTA: some View {
        Button {
            showShare = true
        } label: {
            Label("Share to your story", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(.wbOrange)
        .accessibilityHint("Opens layouts to share this wristband")
    }

    // MARK: - Done link

    private var doneLink: some View {
        Button("Done") {
            onDone()
        }
        .buttonStyle(.wbTextPaper)
        .frame(minHeight: 44)
        .accessibilityHint("Returns to your profile.")
    }
}

// MARK: - Previews

private let previewNov7 = Calendar(identifier: .gregorian)
    .date(from: DateComponents(year: 2026, month: 11, day: 7))!

private let previewWristband = Wristband(
    eventName: "Night Fever",
    venueName: "Rogers Place",
    date: previewNov7,
    score: 9,
    serial: nil
)

private let previewWristbandWithSerial = Wristband(
    eventName: "Night Fever",
    venueName: "Rogers Place",
    date: previewNov7,
    score: 9,
    serial: 24
)

private let previewWristbandLongName = Wristband(
    eventName: "An Incredibly Long Event Name That Might Wrap in Some Layouts",
    venueName: "The Incredible Very Long Venue Name Hall",
    date: previewNov7,
    score: 10,
    serial: nil
)

#Preview("RevealView · posted (score 9)") {
    RevealView(wristband: previewWristband, outcome: .posted) {}
}

#Preview("RevealView · posted (with serial NO. 0024)") {
    RevealView(wristband: previewWristbandWithSerial, outcome: .posted) {}
}

#Preview("RevealView · queued (offline)") {
    RevealView(wristband: previewWristband, outcome: .queued) {}
}

#Preview("RevealView · queued with photo notice") {
    RevealView(
        wristband: previewWristband,
        outcome: .queued,
        photoNotice: "Your photos didn't attach. Add them again once you're back online."
    ) {}
}

#Preview("RevealView · long event name, score 10") {
    RevealView(wristband: previewWristbandLongName, outcome: .posted) {}
}

#Preview("RevealView · AX5") {
    RevealView(wristband: previewWristband, outcome: .posted) {}
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("RevealView · Reduce Motion") {
    RevealView(wristband: previewWristband, outcome: .posted) {}
        .environment(\.wbReduceMotion, true)
}

#Preview("RevealView · Reduce Transparency") {
    RevealView(wristband: previewWristband, outcome: .posted) {}
        .environment(\.wbReduceTransparency, true)
}
