//
//  MotionCatalogView.swift
//  wristband
//
//  Developer-facing motion and haptics catalog. Exercises all three named springs,
//  all four haptic moments, and the press demo so they can be eyeballed after a
//  simulator build or on-device check.
//  This view is temporary scaffolding; ContentView will be replaced in F0-06
//  with the real app shell. See TokenCatalogView for the design-token equivalent.
//

import SwiftUI

// MARK: - MotionCatalogView

/// Demo catalog for motion and haptics tokens.
///
/// **Motion section**: tap the box to toggle its position; use the segmented control
/// to pick which spring drives the animation. `.wbAnimation(_:value:)` replaces all
/// springs with a 0.2s cross-fade automatically when Reduce Motion is on.
///
/// **Haptics section**: four buttons each tied to an `Int` counter; the
/// `.sensoryFeedback(_:trigger:)` modifier fires the matching haptic on each tap.
/// Haptics fire even when Reduce Motion is on — by design.
///
/// **Press section**: hold the button to see the press feedback. Normal mode: scale
/// to `Motion.pressScale`. Reduce Motion: opacity to `Motion.pressOpacityReduced`.
struct MotionCatalogView: View {

    // MARK: - Spring selection

    private enum SpringOption: String, CaseIterable, Identifiable {
        case standard = "Standard"
        case flick    = "Flick"
        case arrival  = "Arrival"

        var id: String { rawValue }

        var animation: Animation {
            switch self {
            case .standard: return Motion.standard
            case .flick:    return Motion.flick
            case .arrival:  return Motion.arrival
            }
        }
    }

    @State private var selectedSpring: SpringOption = .standard
    @State private var boxOnRight: Bool = false

    // MARK: - Haptics counters (increment to trigger .sensoryFeedback)

    @State private var landTrigger:   Int = 0
    @State private var ratingTrigger: Int = 0
    @State private var sheetTrigger:  Int = 0
    @State private var deleteTrigger: Int = 0

    // MARK: - Press demo

    @State private var isPressed: Bool = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var wbReduceMotionOverride
    private var reduceMotion: Bool { systemReduceMotion || wbReduceMotionOverride }

    // MARK: - Body

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xxl) {
                motionSection
                hapticsSection
                pressSection
            }
            .padding(Spacing.lg)
        }
        .background(Color.wbPaper)
    }

    // MARK: - Motion section

    private var motionSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            catalogSectionHeader("Motion")

            Picker("Spring", selection: $selectedSpring) {
                ForEach(SpringOption.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Spring")
            .accessibilityHint("Selects which spring drives the box animation")

            Text(reduceMotion
                 ? "Reduce Motion on — all springs replaced by \(Int(Motion.reducedDuration * 1000))ms cross-fade."
                 : "Tap the box to animate with the selected spring.")
                .wbType(.caption)
                .foregroundStyle(Color.wbSecondary)
                .animation(.none, value: reduceMotion)

            // Track with animated box
            ZStack(alignment: boxOnRight ? .trailing : .leading) {
                Capsule()
                    .fill(Color.wbFill)

                RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                    .fill(Color.wbInk)
                    .frame(width: 80, height: 48)
                    .padding(.horizontal, Spacing.xs)
                    .wbAnimation(selectedSpring.animation, value: boxOnRight)
            }
            .frame(height: 64)
            .onTapGesture { boxOnRight.toggle() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Animated box")
            .accessibilityHint("Tap to toggle position using the selected spring")
            .accessibilityAddTraits(.isButton)
        }
    }

    // MARK: - Haptics section

    private var hapticsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            catalogSectionHeader("Haptics")

            Text("Haptics fire even when Reduce Motion is on.")
                .wbType(.caption)
                .foregroundStyle(Color.wbSecondary)

            VStack(spacing: Spacing.xs) {
                hapticButton("Land",        trigger: $landTrigger,   haptic: Haptics.land())
                hapticButton("Rating step", trigger: $ratingTrigger, haptic: Haptics.selection())
                hapticButton("Sheet open",  trigger: $sheetTrigger,  haptic: Haptics.sheetOpen())
                hapticButton("Delete",      trigger: $deleteTrigger, haptic: Haptics.delete())
            }
        }
    }

    private func hapticButton(
        _ label: String,
        trigger: Binding<Int>,
        haptic: SensoryFeedback
    ) -> some View {
        Button {
            trigger.wrappedValue += 1
        } label: {
            Text(label)
                .wbType(.headline)
                .foregroundStyle(Color.wbPaper)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                        .fill(Color.wbOrange)
                )
        }
        .sensoryFeedback(haptic, trigger: trigger.wrappedValue)
        .accessibilityLabel(label)
        .accessibilityHint("Fires the \(label.lowercased()) haptic")
    }

    // MARK: - Press section

    private var pressSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            catalogSectionHeader("Press")

            Text(reduceMotion
                 ? "Reduce Motion on: opacity → \(Int(Motion.pressOpacityReduced * 100))% on press."
                 : "Normal: scale → \(Motion.pressScale) for \(Int(Motion.pressDuration * 1000))ms.")
                .wbType(.caption)
                .foregroundStyle(Color.wbSecondary)
                .animation(.none, value: reduceMotion)

            Text("Press & hold")
                .wbType(.headline)
                .foregroundStyle(Color.wbPaper)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                        .fill(Color.wbInk)
                )
                .scaleEffect(reduceMotion ? 1.0 : (isPressed ? Motion.pressScale : 1.0))
                .opacity(reduceMotion ? (isPressed ? Motion.pressOpacityReduced : 1.0) : 1.0)
                .wbAnimation(.easeOut(duration: Motion.pressDuration), value: isPressed)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in isPressed = true }
                        .onEnded   { _ in isPressed = false }
                )
                .accessibilityLabel("Press demo button")
                .accessibilityHint("Shows scale feedback on press; opacity feedback when Reduce Motion is on")
                .accessibilityAddTraits(.isButton)
        }
    }

    // MARK: - Shared component

    private func catalogSectionHeader(_ title: String) -> some View {
        Text(title)
            .wbType(.title)
            .foregroundStyle(Color.wbInk)
    }
}

// MARK: - Previews

#Preview("Motion catalog") {
    MotionCatalogView()
}

#Preview("Motion catalog · Reduce Motion") {
    // \.accessibilityReduceMotion is read-only in iOS 26; use the custom \.wbReduceMotion key.
    MotionCatalogView()
        .environment(\.wbReduceMotion, true)
}
