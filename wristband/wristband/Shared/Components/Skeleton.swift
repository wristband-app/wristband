//
//  Skeleton.swift
//  wristband
//
//  Loading placeholders: grey shapes where the content will be, gently pulsing. Use these instead
//  of a spinner whenever content is on its way; spinners are only for an action in progress.
//

import SwiftUI

extension View {
    /// Pulses a placeholder. Stays still under Reduce Motion.
    func wbSkeletonPulse(_ isActive: Bool = true) -> some View {
        modifier(SkeletonPulse(isActive: isActive))
    }

    /// A whole loading state: pulses, and VoiceOver reads only `label`.
    func wbSkeleton(_ label: String) -> some View {
        wbSkeletonPulse()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
    }
}

private struct SkeletonPulse: ViewModifier {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    func body(content: Content) -> some View {
        let pulses = isActive && !systemReduceMotion && !reduceMotionOverride
        content.phaseAnimator(pulses ? [1, 0.45] : [1]) { view, opacity in
            view.opacity(opacity)
        } animation: { _ in Motion.skeleton }
    }
}

/// One line of text that hasn't loaded.
struct SkeletonBar: View {
    var width: CGFloat? = nil
    var height: CGFloat = 14

    var body: some View {
        Capsule().fill(Color.wbFill).frame(width: width, height: height)
    }
}

/// List rows that haven't loaded: a circle (unless `avatar` is nil) and two lines.
struct SkeletonRows: View {
    var count = 4
    var avatar: CGFloat? = 44
    let label: String

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { _ in
                HStack(spacing: Spacing.sm) {
                    if let avatar { Circle().fill(Color.wbFill).frame(width: avatar, height: avatar) }
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        SkeletonBar(width: 150)
                        SkeletonBar(width: 96, height: 12)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, Spacing.sm)
            }
        }
        .wbSkeleton(label)
    }
}

#Preview("Skeleton rows") {
    VStack(spacing: Spacing.xl) {
        SkeletonRows(label: "Loading people")
        SkeletonRows(count: 2, avatar: nil, label: "Loading replies")
    }
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}

#Preview("Skeleton rows · Reduce Motion") {
    SkeletonRows(label: "Loading people")
        .padding(Spacing.lg)
        .environment(\.wbReduceMotion, true)
}
