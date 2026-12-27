//
//  WBEmptyState.swift
//  wristband
//
//  A screen with nothing in it yet: art, one line in the title face, one thing to do.
//  Design: design/v8/EmptyStack.dc.html and EmptyFeed.dc.html.
//

import SwiftUI

struct WBEmptyState<Art: View>: View {

    let title: LocalizedStringKey
    let message: LocalizedStringKey
    let actionTitle: LocalizedStringKey
    let action: () -> Void
    @ViewBuilder let art: Art

    var body: some View {
        VStack(spacing: Spacing.md) {
            art.accessibilityHidden(true)
            Text(title)
                .wbType(.emptyTitle)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
            Button(actionTitle, action: action)
                .buttonStyle(.wbInk)
                .padding(.top, Spacing.xs)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Spacing.sm)
        .padding(.top, Spacing.xxl)
        .frame(maxWidth: .infinity)
    }
}

/// Three dashed rings where a stack will go.
struct EmptyTower: View {
    @State private var hasLanded = false

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                Ellipse()
                    .fill(Color.wbPaper)
                    .overlay {
                        Ellipse().stroke(index == 2 ? Color.wbInk : Color.wbGrabber,
                                         style: StrokeStyle(lineWidth: 3, dash: [9, 9]))
                    }
                    .frame(width: 192, height: 62)
                    .rotationEffect(.degrees([-3, 2.5, -2][index]))
                    .offset(x: [0, 5, -4][index], y: hasLanded ? CGFloat(1 - index) * 22 : 0)
            }
        }
        .frame(height: 120)
        .frame(maxWidth: .infinity)
        .wbAnimation(Motion.arrival, value: hasLanded)
        .onAppear { hasLanded = true }
        .accessibilityHidden(true)
    }
}

#Preview("Empty state") {
    WBEmptyState(title: "Your first band goes here.",
                 message: "Think of the last show you went to. Start with that one.",
                 actionTitle: "Log your last show", action: {}) { EmptyTower() }
}

#Preview("Empty state · AX5") {
    ScrollView {
        WBEmptyState(title: "Better with friends.", message: "Follow a few people and their nights out show up here.",
                     actionTitle: "Find friends", action: {}) { EmptyTower() }
    }
    .environment(\.dynamicTypeSize, .accessibility5)
}
