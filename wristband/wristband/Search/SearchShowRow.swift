//
//  SearchShowRow.swift
//  wristband
//
//  A show in the search sheet: its ring, what and where, then Log or the score you gave it.
//  Design: design/v8/Search.dc.html.
//

import SwiftUI

struct SearchShowRow: View {

    let event: Event
    /// "Nov 7, 2026 · Rogers Place"
    let detail: String
    let isLogged: Bool
    let score: Int?
    var onOpen: () -> Void = {}
    var onLog: () -> Void = {}

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var isAX: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        let layout = isAX
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        layout {
            Button(action: onOpen) {
                HStack(spacing: Spacing.sm) {
                    WristbandThumbnail(style: BandStyle(eventID: event.id), size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.name).wbType(.headline).foregroundStyle(Color.wbInk)
                        Text(detail).wbType(.meta).foregroundStyle(Color.wbSecondary)
                    }
                    .lineLimit(isAX ? nil : 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.wbPress)
            trailing
        }
        .padding(.vertical, Spacing.xs)
        .wbAnimation(Motion.arrival, value: isLogged)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(event.name). \(detail). \(spokenState)")
        .accessibilityHint("Opens the show")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onOpen)
        .accessibilityActions { if !isLogged { Button("Log", action: onLog) } }
    }

    @ViewBuilder
    private var trailing: some View {
        if let score {
            Text("\(score)")
                .wbType(.rowScore)
                .foregroundStyle(Color.wbInk)
                .frame(minWidth: Spacing.touchTarget)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
        } else if isLogged {
            Image(systemName: "checkmark")
                .wbType(.headline)
                .foregroundStyle(Color.wbInk)
                .frame(minWidth: Spacing.touchTarget)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
        } else {
            Button("Log", action: onLog)
                .buttonStyle(WBPillButtonStyle(.fill))
                .fixedSize()
        }
    }

    private var spokenState: String {
        if let score { "You gave it \(score)." } else if isLogged { "In your stack." } else { "Not logged." }
    }
}

#if DEBUG
#Preview("Search rows") {
    VStack(spacing: 0) {
        ForEach(Array(ExploreFixtures.events.prefix(3).enumerated()), id: \.offset) { index, event in
            SearchShowRow(event: .placeholder(), detail: event.venueName, isLogged: index > 0, score: index == 1 ? 9 : nil)
        }
    }
    .padding(Spacing.lg)
}
#endif
