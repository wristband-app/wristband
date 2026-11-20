//
//  SwipeToDeleteRow.swift
//  wristband
//
//  Wraps one wristband so it can be swiped left to reveal Delete (V4Motion "Remove a
//  wristband": "Swipe left tracks 1:1; Delete is revealed under it. Full swipe commits.").
//  Used by Profile rows (F4-04); generic so later lists can reuse it.
//
//  The pan is a UIKit recognizer (`UIGestureRecognizerRepresentable`) because a SwiftUI
//  `DragGesture` on a child of a `ScrollView` steals the vertical scroll on iOS 18+. It
//  only begins when the drag is horizontal-dominant.
//

import SwiftUI

// MARK: - Release decision

enum SwipeOutcome: Equatable { case close, open, delete }

nonisolated enum SwipeToDeleteMetrics {
    /// V4Motion projected-momentum rate (same 0.998 used for the Log sheet).
    static let decelerationRate: CGFloat = 0.998
    /// Fraction of the row width past which a release deletes.
    static let fullSwipeFraction: CGFloat = 0.6

    static func projectedOffset(offset: CGFloat, velocity: CGFloat) -> CGFloat {
        offset + (velocity / 1000) * decelerationRate / (1 - decelerationRate)
    }

    static func outcome(offset: CGFloat, velocity: CGFloat, rowWidth: CGFloat, revealWidth: CGFloat) -> SwipeOutcome {
        let projected = projectedOffset(offset: offset, velocity: velocity)
        if projected <= -rowWidth * fullSwipeFraction { return .delete }
        if projected <= -revealWidth / 2 { return .open }
        return .close
    }
}

// MARK: - Row

struct SwipeToDeleteRow<Content: View>: View {

    let id: UUID
    /// One open row per list.
    @Binding var openID: UUID?
    var isEnabled = true
    /// Called after the slide-off (immediately under Reduce Motion and VoiceOver).
    let onDelete: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var offset: CGFloat
    @State private var dragStart: CGFloat = 0
    @State private var rowWidth: CGFloat = 0
    @ScaledMetric(relativeTo: .subheadline) private var revealWidth: CGFloat = 88

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }
    private var settle: Animation { Motion.resolved(Motion.flick, reduceMotion: reduceMotion) }

    /// `initialOffset` lets previews show the open state.
    init(
        id: UUID,
        openID: Binding<UUID?>,
        isEnabled: Bool = true,
        initialOffset: CGFloat = 0,
        onDelete: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.id = id
        _openID = openID
        self.isEnabled = isEnabled
        _offset = State(initialValue: initialOffset)
        self.onDelete = onDelete
        self.content = content
    }

    var body: some View {
        content()
            .accessibilityActions {
                if isEnabled { Button("Delete", action: onDelete) }
            }
            .overlay {
                if offset != 0 {
                    // The open band closes on tap instead of firing its own action.
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { close() }
                        .accessibilityHidden(true)
                }
            }
            .offset(x: offset)
            .background(alignment: .trailing) {
                if offset < 0 { deleteButton }
            }
            .gesture(
                HorizontalPan(
                    isEnabled: isEnabled,
                    rowIsOpen: offset < 0,
                    onBegan: began,
                    onChanged: changed,
                    onEnded: ended,
                    onCancelled: close
                )
            )
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
            .onChange(of: openID) { _, newOpenID in
                if newOpenID != id, offset != 0 { close() }
            }
            .onChange(of: isEnabled) { _, enabled in
                if !enabled {
                    offset = 0
                    if openID == id { openID = nil }
                }
            }
    }

    // MARK: Delete area

    private var deleteButton: some View {
        Button(action: commitDelete) {
            Text("Delete")
                .wbType(.pillLabel)
                .foregroundStyle(Color.wbPaper)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.plain)
        // The extra Radius.row tucks under the band's rounded corner.
        .frame(width: max(0, -offset) + Radius.row)
        .background(
            RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Color.wbDanger)
        )
        // The "Delete" custom action covers VoiceOver.
        .accessibilityHidden(true)
    }

    // MARK: Gesture handling

    private func began() {
        dragStart = offset
        openID = id
    }

    private func changed(_ translation: CGFloat) {
        offset = min(0, max(-rowWidth, dragStart + translation))
    }

    private func ended(_ translation: CGFloat, velocity: CGFloat) {
        changed(translation)
        switch SwipeToDeleteMetrics.outcome(offset: offset, velocity: velocity, rowWidth: rowWidth, revealWidth: revealWidth) {
        case .close: close()
        case .open: withAnimation(settle) { offset = -revealWidth }
        case .delete: commitDelete()
        }
    }

    private func close() {
        withAnimation(settle) { offset = 0 }
        if openID == id { openID = nil }
    }

    private func commitDelete() {
        if openID == id { openID = nil }
        guard !reduceMotion else { return onDelete() }
        // The extra Spacing.lg clears the side margin so the band ends fully off-screen.
        withAnimation(Motion.flick, completionCriteria: .logicallyComplete) {
            offset = -(rowWidth + Spacing.lg)
        } completion: {
            onDelete()
        }
    }
}

// MARK: - Pan recognizer

private struct HorizontalPan: UIGestureRecognizerRepresentable {

    let isEnabled: Bool
    let rowIsOpen: Bool
    let onBegan: () -> Void
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat, CGFloat) -> Void
    let onCancelled: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isEnabled = true
        var rowIsOpen = false

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard isEnabled, let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: nil)
            return abs(velocity.x) > abs(velocity.y) && (velocity.x < 0 || rowIsOpen)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.isEnabled = isEnabled
        context.coordinator.rowIsOpen = rowIsOpen
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        // Window coordinates: the recognizer's own view stays put, but stay independent of it.
        let translation = recognizer.translation(in: nil).x
        switch recognizer.state {
        case .began:
            onBegan()
            onChanged(translation)
        case .changed:
            onChanged(translation)
        case .ended:
            onEnded(translation, recognizer.velocity(in: nil).x)
        case .cancelled, .failed:
            onCancelled()
        default:
            break
        }
    }
}

// MARK: - Previews

#if DEBUG
private struct SwipePreview: View {
    var initialOffset: CGFloat = 0
    @State private var openID: UUID?
    private let item = ProfileFixtures.wristbands()[1]

    var body: some View {
        VStack {
            SwipeToDeleteRow(id: item.id, openID: $openID, initialOffset: initialOffset, onDelete: {}) {
                WristbandView(wristband: item.wristband, size: .row, variant: .yours)
            }
            Spacer()
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.xl)
        .background(Color.wbPaper)
    }
}

#Preview("SwipeToDeleteRow · closed") { SwipePreview() }
#Preview("SwipeToDeleteRow · open") { SwipePreview(initialOffset: -88) }
#Preview("SwipeToDeleteRow · AX5") {
    SwipePreview(initialOffset: -88).environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("SwipeToDeleteRow · Reduce Motion") {
    SwipePreview().environment(\.wbReduceMotion, true)
}
#endif
