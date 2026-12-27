//
//  LogSheetView.swift
//  wristband
//
//  B09 Log sheet. Presented by EventDetailView when the user taps "I was there".
//  Design reference: design/v4/screens/V4Log.dc.html
//
//  Sections (top to bottom inside the sheet):
//    LogTopHeader    — custom grabber pill + Cancel / "Log this show" title row
//    HeroPreview     — WristbandView(.hero, .yours) showing live score preview
//    RatingBlock     — "YOUR RATING" overline + mood word + 64pt score number
//    RatingSlider    — 0–10 wbOrange Slider + axis labels + VoiceOver adjustable
//    NoteField       — "NOTE · OPTIONAL" overline + multiline TextField on wbFill
//    LogPhotosField  — PhotosPicker add tile, thumbnails, remove buttons (DF-2c)
//    VisibilityRow   — hairline + "Who can see this" Menu (Friends / Everyone / Only me)
//    StickyActionBar — orange "Collect wristband" bottom button
//
//  Nothing writes to Supabase in F4-01. Collect calls the onCollect closure and
//  dismisses. F4-02 wires persistence; F4-03 adds the Reveal animation.
//

import SwiftUI

// MARK: - LogSheetView

/// B09 Log sheet. Presents on top of EventDetailView at `.large` detent.
///
/// Owns its own `LogSheetViewModel` as `@State`; the draft is discarded on dismiss.
/// Pass a `LogDraftPrefill` to open the sheet pre-filled for an existing wristband
/// (edit path). Omit it (or pass `nil`) for a new log.
struct LogSheetView: View {

    let event: Event
    /// Called with the completed draft and photo changes when the user taps "Collect wristband".
    let onCollect: (LogDraft, LogPhotoChanges) -> Void

    /// Serial from the prefill, used only in the hero preview ("NO. 0024").
    private let previewSerial: Int?

    @State private var vm: LogSheetViewModel
    @Environment(\.dismiss) private var dismiss

    /// Unified init for both new logs and edit prefill.
    ///
    /// - Parameters:
    ///   - event: The event being logged.
    ///   - prefill: If non-nil, the sheet opens with the slider, note, and
    ///     visibility pre-set to the stored values (edit path). Pass `nil` for
    ///     a fresh log.
    ///   - onCollect: Closure called with the finished draft and photo changes on "Collect wristband".
    init(event: Event, prefill: LogDraftPrefill? = nil, onCollect: @escaping (LogDraft, LogPhotoChanges) -> Void) {
        self.event = event
        self.onCollect = onCollect
        self.previewSerial = prefill?.serial
        if let prefill {
            self._vm = State(wrappedValue: LogSheetViewModel(prefill: prefill))
        } else {
            self._vm = State(wrappedValue: LogSheetViewModel())
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            LogTopHeader { dismiss() }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HeroPreview(event: event, score: vm.score, serial: previewSerial)
                        .padding(.top, 10) // V4Log line 32: margin-top: 10px

                    RatingBlock(
                        score: vm.score,
                        word: vm.score.map(LogSheetViewModel.ratingWord(for:)) ?? "Not rated"
                    )
                    .padding(.top, Spacing.xl) // V4Log line 44: 26px → Spacing.xl (24)

                    if vm.score != nil {
                        Button("Clear rating") { vm.clearScore() }
                            .buttonStyle(.wbTextInk)
                            .padding(.top, Spacing.xs)
                    }

                    RatingSlider(
                        scoreBinding: Binding(
                            get: { Double(vm.score ?? 9) },
                            set: { vm.setScore(Int($0)) }
                        ),
                        score: vm.score,
                        onAdjust: { vm.adjustScore($0) }
                    )
                    .padding(.top, 18) // V4Log line 48: 18px top margin

                    NoteField(note: $vm.note)
                        .padding(.top, Spacing.xl) // V4Log line 51: 22px → Spacing.xl (24)

                    LogPhotosField(vm: vm)
                        .padding(.top, Spacing.sm) // V4Log line 54: 12px

                    VisibilityRow(visibility: $vm.visibility)
                        .padding(.top, 10) // V4Log line 59: 10px
                        .padding(.bottom, Spacing.lg) // bottom breathing room before Collect bar
                }
                .padding(.horizontal, Spacing.lg) // V4Log line 25: 20px side gutter
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                StickyActionBar {
                    Button("Collect wristband") {
                        onCollect(vm.makeDraft(for: event), vm.makePhotoChanges())
                        dismiss()
                    }
                    .buttonStyle(.wbOrange)
                    .disabled(!vm.canCollect)
                    .accessibilityHint("Collects this wristband.")
                }
            }
        }
        // Per-step haptic on each Int step of the slider (Haptics allowed moment: "Selection tick per step").
        .sensoryFeedback(Haptics.selection(), trigger: vm.score)
        .background(Color.wbPaper)
    }
}

// MARK: - LogTopHeader

/// Custom sheet header: grabber pill + Cancel / title row.
///
/// Hides the system drag indicator (`.presentationDragIndicator(.hidden)` set by the presenter)
/// and draws its own 36 × 5pt grabber pill per V4Log line 26.
private struct LogTopHeader: View {

    let onCancel: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            // Grabber pill row: 22pt height, pill centred (V4Log line 26).
            HStack {
                Spacer()
                Capsule()
                    .fill(Color.wbGrabber) // V4Log line 26: #D9D9E0
                    .frame(width: 36, height: 5)
                Spacer()
            }
            .frame(height: 22) // V4Log line 26: grabber row height 22pt
            .accessibilityHidden(true)

            // Cancel / Title row: 44pt height (V4Log line 29).
            // m3: At AX5 sizes the centred title is suppressed to prevent wrapping; Cancel alone identifies the sheet.
            HStack(spacing: 0) {
                Button("Cancel", action: onCancel)
                    .buttonStyle(.plain)
                    .wbType(.headline)
                    .foregroundStyle(Color.wbInk)
                    .frame(minHeight: 44) // 44pt minimum hit target

                Spacer()

                if !dynamicTypeSize.isAccessibilitySize {
                    Text("Log this show")
                        .wbType(.headline)
                        .foregroundStyle(Color.wbInk)

                    Spacer()

                    // 52pt right balance spacer: keeps "Log this show" visually centred (V4Log line 29).
                    Color.clear.frame(width: 52, height: 44)
                }
            }
            .padding(.horizontal, Spacing.lg) // V4Log line 25: 20px side gutter
        }
        .background(Color.wbPaper)
    }
}

// MARK: - HeroPreview

/// Hero wristband preview in the log sheet. Rebuilds on every slider step.
private struct HeroPreview: View {

    let event: Event
    let score: Int?
    /// Serial from the existing wristband row (edit path). `nil` on a new log.
    /// Shown as "NO. 0024" on the hero — Assumption A3 in the F4-02 spec.
    var serial: Int? = nil

    private var previewWristband: Wristband {
        Wristband(
            eventName: event.name,
            venueName: event.venueName,
            date: event.startsAt,
            score: score,
            serial: serial,
            eventID: event.id
        )
    }

    var body: some View {
        // The only way to render a wristband — never hand-build from shapes.
        WristbandView(wristband: previewWristband, size: .hero, variant: .yours)
    }
}

// MARK: - RatingBlock

/// "YOUR RATING" overline + mood word (left) + 64pt score number (right).
///
/// At AX5 sizes the two columns stack vertically to prevent wrapping of the large number.
private struct RatingBlock: View {

    let score: Int?
    let word: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 0))
    }

    var body: some View {
        layout {
            // Left column: overline label + mood word (V4Log lines 44–45).
            VStack(alignment: .leading, spacing: Spacing.xxs) { // 4pt gap: Spacing.xxs
                Text("YOUR RATING")
                    .wbType(.overline)
                    .textCase(.uppercase)
                    .foregroundStyle(Color.wbSecondary)
                Text(word)
                    .wbType(.title)
                    .foregroundStyle(Color.wbInk)
            }

            Spacer(minLength: 0)

            // Right column: 64pt score digit + "/10" (V4Log line 46).
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
                Text(score.map(String.init) ?? "–")
                    .wbType(.logScore)   // F4-01: 64pt ExtraBold -3.0 tracking (V4Log line 46)
                    .foregroundStyle(Color.wbOrange) // V4Log line 46: color #E4410A = wbOrange
                Text("/10")
                    .wbType(.title)      // 20pt, matching the scale of the score digit's context
                    .foregroundStyle(Color.wbSecondary)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(score.map { "Your rating. \(word). \($0) out of 10." } ?? "Your rating. Not rated.")
    }
}

// MARK: - RatingSlider

/// 0–10 discrete Slider tinted wbOrange with axis labels.
///
/// Presented as a single VoiceOver adjustable element so users can increment
/// and decrement with swipe-up / swipe-down gestures.
private struct RatingSlider: View {

    @Binding var scoreBinding: Double
    let score: Int?
    let onAdjust: (AccessibilityAdjustmentDirection) -> Void

    var body: some View {
        VStack(spacing: Spacing.xxs) {
            Slider(value: $scoreBinding, in: 0...10, step: 1)
                .tint(Color.wbOrange)
                .frame(height: 44) // V4Log line 48: 44pt height
                .accessibilityHidden(true) // Combined wrapper below carries the full a11y model

            // 0 / 5 / 10 axis labels (V4Log line 48).
            HStack {
                Text("0")
                Spacer()
                Text("5")
                Spacer()
                Text("10")
            }
            .wbType(.rowVenue)
            .foregroundStyle(Color.wbSecondary)
            .accessibilityHidden(true)
        }
        // VoiceOver: single adjustable element for the whole slider.
        // Per AC-6: `.accessibilityAdjustableAction` on the wrapper + `.accessibilityElement(children: .ignore)`.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rating")
        .accessibilityValue(score.map { "\($0) out of 10" } ?? "Not rated")
        .accessibilityAdjustableAction { direction in
            onAdjust(direction)
        }
    }
}

// MARK: - NoteField

/// "NOTE · OPTIONAL" overline + multiline TextField on a wbFill background.
private struct NoteField: View {

    @Binding var note: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) { // 8pt gap (V4Log line 51)
            Text("NOTE · OPTIONAL")
                .wbType(.overline)
                .textCase(.uppercase)
                .foregroundStyle(Color.wbSecondary)

            TextField(
                "What made it? The opener, the setlist, the crowd.",
                text: $note,
                axis: .vertical
            )
            .lineLimit(3...6)
            .wbType(.body)
            .foregroundStyle(Color.wbInk)
            .padding(Spacing.sm) // V4Log line 52: 12pt inset padding
            .background(
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .fill(Color.wbFill)
            )
        }
    }
}

// MARK: - VisibilityRow

/// Hairline-topped row with a "Who can see this" label and a Friends/Everyone/Only me Menu.
private struct VisibilityRow: View {

    @Binding var visibility: LogVisibility

    var body: some View {
        VStack(spacing: 0) {
            Color.wbHairline.frame(height: 1) // V4Log line 59: top divider

            HStack {
                Text("Who can see this")
                    .wbType(.headline)
                    .foregroundStyle(Color.wbInk)

                Spacer()

                // Friends / Everyone picker (V4Log lines 60–62, Assumption A10), plus Only me.
                Menu {
                    Button("Friends")  { visibility = .friends }
                    Button("Everyone") { visibility = .everyone }
                    Button("Only me")  { visibility = .onlyMe }
                } label: {
                    HStack(spacing: Spacing.xxs) { // 4pt gap (V4Log line 62)
                        Text(visibility.label)
                            .wbType(.headline)
                            .foregroundStyle(Color.wbSecondary)
                        Image(systemName: "chevron.down")
                            .font(WBType.headline.font) // 16pt match for the label (V4Log line 62)
                            .foregroundStyle(Color.wbSecondary)
                    }
                    .frame(minHeight: Spacing.touchTarget)
                    .contentShape(Rectangle())
                }
                .menuOrder(.fixed) // Preserve Friends-first order from the spec
            }
            .frame(minHeight: 48) // V4Log line 59: 48pt min-height row
        }
    }
}

// MARK: - Preview helpers (file-private)

private let previewDate = Calendar(identifier: .gregorian)
    .date(from: DateComponents(year: 2026, month: 11, day: 7))!

private let previewEvent = Event(
    id: UUID(uuidString: "CCCCCCCC-0000-0000-0000-000000000001")!,
    name: "Night Fever",
    venueName: "Rogers Place",
    venueCity: "Edmonton",
    startsAt: previewDate,
    year: 2026,
    source: "ticketmaster",
    sourceId: "preview-log-1"
)

// MARK: - Previews

#Preview("LogSheetView · default (score 9)") {
    LogSheetView(event: previewEvent, onCollect: { _, _ in })
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Color.wbPaper)
}

#Preview("LogSheetView · score 0 — walked out") {
    LogSheetView(
        event: previewEvent,
        prefill: LogDraftPrefill(score: 0, note: "", visibility: .friends, serial: nil),
        onCollect: { _, _ in }
    )
    .presentationDetents([.large])
    .presentationDragIndicator(.hidden)
    .presentationBackground(Color.wbPaper)
}

#Preview("LogSheetView · score 10 — all-time best") {
    LogSheetView(
        event: previewEvent,
        prefill: LogDraftPrefill(score: 10, note: "", visibility: .friends, serial: nil),
        onCollect: { _, _ in }
    )
    .presentationDetents([.large])
    .presentationDragIndicator(.hidden)
    .presentationBackground(Color.wbPaper)
}

#Preview("LogSheetView · long note") {
    LogSheetView(
        event: previewEvent,
        prefill: LogDraftPrefill(
            score: 9,
            note: "The energy in that room was unlike anything I've heard. Front row for the encore, confetti everywhere — the whole crowd sang every word back.",
            visibility: .friends,
            serial: 42
        ),
        onCollect: { _, _ in }
    )
    .presentationDetents([.large])
    .presentationDragIndicator(.hidden)
    .presentationBackground(Color.wbPaper)
}

#Preview("LogSheetView · prefill edit with serial") {
    LogSheetView(
        event: previewEvent,
        prefill: LogDraftPrefill(score: 8, note: "Loved the encore.", visibility: .everyone, serial: 24),
        onCollect: { _, _ in }
    )
    .presentationDetents([.large])
    .presentationDragIndicator(.hidden)
    .presentationBackground(Color.wbPaper)
}

#Preview("LogSheetView · AX5") {
    LogSheetView(event: previewEvent, onCollect: { _, _ in })
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("LogSheetView · Reduce Transparency") {
    LogSheetView(event: previewEvent, onCollect: { _, _ in })
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Color.wbPaper)
        .environment(\.wbReduceTransparency, true)
}

#Preview("LogSheetView · edit with 2 photos") {
    LogSheetView(
        event: previewEvent,
        prefill: LogDraftPrefill(score: 8, note: "", visibility: .friends, serial: 24, photos: previewLogPhotos(2)),
        onCollect: { _, _ in }
    )
    .presentationBackground(Color.wbPaper)
}

#Preview("LogSheetView · photos unavailable") {
    LogSheetView(
        event: previewEvent,
        prefill: LogDraftPrefill(score: 8, note: "", visibility: .friends, serial: 24, photos: nil),
        onCollect: { _, _ in }
    )
    .presentationBackground(Color.wbPaper)
}

#Preview("LogSheetView · 4 photos") {
    LogSheetView(
        event: previewEvent,
        prefill: LogDraftPrefill(score: 8, note: "", visibility: .friends, serial: 24, photos: previewLogPhotos(4)),
        onCollect: { _, _ in }
    )
    .presentationBackground(Color.wbPaper)
}

private func previewLogPhotos(_ count: Int) -> [WristbandPhoto] {
    (0..<count).map {
        WristbandPhoto(
            id: UUID(), wristbandID: UUID(),
            path: "11111111-1111-1111-1111-111111111111/22222222-2222-2222-2222-222222222222_\($0).jpg", position: $0
        )
    }
}
