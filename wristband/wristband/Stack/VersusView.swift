//
//  VersusView.swift
//  wristband
//
//  "Two 9s. Which was the better night?" Two posters; tap one and it leans in while the other
//  steps back. Shown after collecting and from Ranked. Design: design/v8/Versus.dc.html.
//

import SwiftUI

struct VersusView: View {

    enum Answer: Equatable { case skipped, decided(winner: UUID?) }

    let pair: TiePair
    let items: [ProfileWristband]
    /// "See your wristband" after collecting, "Done" from Ranked.
    var doneTitle: LocalizedStringKey = "Done"
    let onAnswer: (Answer) -> Void

    @State private var pick: UUID?
    @State private var hasArrived = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var isStill: Bool { systemReduceMotion || reduceMotionOverride }
    private var line: String { TieBreaker.line(pair, winner: pick, in: items) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Two \(pair.score)s.\nWhich was the better night?")
                        .wbType(.display)
                        .foregroundStyle(Color.wbInk)
                        .accessibilityAddTraits(.isHeader)
                    Text("This decides where it lands in your ranking. Your scores stay the same.")
                        .wbType(.body)
                        .foregroundStyle(Color.wbSecondary)
                }
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: Spacing.sm))
                    : AnyLayout(HStackLayout(spacing: Spacing.sm))
                layout {
                    poster(pair.challenger, lean: -3)
                    poster(pair.holder, lean: 3)
                }
                .wbAnimation(Motion.arrival, value: pick)
                .wbAnimation(Motion.arrival, value: hasArrived)
                Text(line)
                    .wbType(.headline)
                    .foregroundStyle(Color.wbInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentTransition(.opacity)
                    .wbAnimation(Motion.standard, value: pick)
            }
            .padding(Spacing.lg)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .top) {
            HStack {
                Spacer()
                Button("Skip") { onAnswer(.skipped) }
                    .buttonStyle(.wbTextInk)
                    .accessibilityHint("Leaves both shows where they are")
            }
            .padding(.horizontal, Spacing.lg)
        }
        .safeAreaInset(edge: .bottom) {
            StickyActionBar {
                Button(pick == nil ? "Too close to call" : doneTitle) { onAnswer(.decided(winner: pick)) }
                    .buttonStyle(.wbInk)
            }
        }
        .background(Color.wbPaper, ignoresSafeAreaEdges: .all)
        .sensoryFeedback(Haptics.selection(), trigger: pick)
        .onAppear { hasArrived = true }
        .onChange(of: pick) { AccessibilityNotification.Announcement(line).post() }
    }

    private func poster(_ item: ProfileWristband, lean: Double) -> some View {
        let style = item.wristband.style
        let isPicked = pick == item.id
        let isOther = pick != nil && !isPicked
        // They slide in from either side, like two fighters.
        let offset: CGFloat = hasArrived || isStill ? 0 : lean < 0 ? -240 : 240
        return Button { pick = isPicked ? nil : item.id } label: {
            VStack(alignment: .leading, spacing: 0) {
                BandPattern(pattern: style.pattern, scale: 2.2)
                    .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? 60 : 130)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(item.event.name)
                        .wbType(.profileName)
                        .minimumScaleFactor(0.7)
                        .lineLimit(4)
                    Text(item.event.startsAt.formatted(.dateTime.month().year()))
                        .wbType(.metaStrong)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Spacing.md)
            }
            .foregroundStyle(Color.wbInk)
            .frame(maxWidth: .infinity, minHeight: dynamicTypeSize.isAccessibilitySize ? 0 : 290, maxHeight: 290)
            .background(style.color)
            .clipShape(.rect(cornerRadius: Radius.sheet, style: .continuous))
            .shadow(color: .black.opacity(isPicked ? 0.2 : 0), radius: 16, y: 12)
        }
        .buttonStyle(.wbPress)
        .rotationEffect(.degrees(isPicked && !isStill ? lean : 0))
        .scaleEffect(isStill ? 1 : isPicked ? 1.03 : isOther ? 0.94 : 1)
        .opacity(isOther ? 0.45 : 1)
        .offset(x: offset)
        .accessibilityLabel("\(item.event.name), \(item.event.startsAt.formatted(.dateTime.month(.wide).year()))")
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}

#if DEBUG
private func previewPair() -> (TiePair, [ProfileWristband]) {
    let items = ProfileFixtures.wristbands().map { var item = $0; item.tieBreak = .open; return item }
    return (TieBreaker.next(in: items)!, items)
}

#Preview("Versus") { VersusView(pair: previewPair().0, items: previewPair().1) { _ in } }
#Preview("Versus · AX5") {
    VersusView(pair: previewPair().0, items: previewPair().1) { _ in }.environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("Versus · Reduce Motion") {
    VersusView(pair: previewPair().0, items: previewPair().1) { _ in }.environment(\.wbReduceMotion, true)
}
#endif
