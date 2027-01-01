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

    private let companionStore: any CompanionStoring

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
    init(event: Event, prefill: LogDraftPrefill? = nil,
         companionStore: any CompanionStoring = SupabaseCompanionStore.live, onCollect: @escaping (LogDraft, LogPhotoChanges) -> Void) {
        self.event = event
        self.companionStore = companionStore
        self.onCollect = onCollect
        self.previewSerial = prefill?.serial
        if let prefill {
            self._vm = State(wrappedValue: LogSheetViewModel(prefill: prefill))
        } else {
            self._vm = State(wrappedValue: LogSheetViewModel())
        }
    }

    /// Follows the slider live, so you watch the band you're about to collect.
    private var previewWristband: Wristband {
        Wristband(
            eventName: event.name,
            venueName: event.venueName,
            date: event.startsAt,
            score: vm.score,
            serial: previewSerial,
            eventID: event.id
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            LogTopHeader(canClear: vm.score != nil, onCancel: { dismiss() }, onClear: { vm.clearScore() })

            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    WristbandView(wristband: previewWristband, size: .hero, variant: .yours)
                        .padding(.horizontal, Spacing.lg)

                    BigScore(score: vm.score)

                    // Edge to edge, like a band pulled across the screen.
                    RatingBand(
                        color: previewWristband.style.color,
                        score: vm.score,
                        onRate: { vm.setScore($0) },
                        onAdjust: { vm.adjustScore($0) }
                    )

                    CompanionPicker(event: event, people: vm.people, picked: vm.companions ?? [],
                                    isPrivate: vm.visibility == .onlyMe, onToggle: vm.toggleCompanion)

                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        TextField("Best moment?", text: $vm.note, axis: .vertical)
                            .lineLimit(3...6)
                            .wbType(.body)
                            .foregroundStyle(Color.wbInk)
                            .padding(Spacing.md)
                            .background(Color.wbFill, in: .rect(cornerRadius: Radius.shareTile, style: .continuous))
                            .accessibilityLabel("Note, optional")
                        LogPhotosField(vm: vm)
                    }
                    .padding(.horizontal, Spacing.lg)
                }
                .padding(.vertical, Spacing.xs)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                StickyActionBar {
                    VStack(spacing: Spacing.xxs) {
                        Button("Collect wristband") {
                            onCollect(vm.makeDraft(for: event), vm.makePhotoChanges())
                            dismiss()
                        }
                        .buttonStyle(.wbOrange)
                        .disabled(!vm.canCollect)
                        .accessibilityHint("Collects this wristband.")
                        VisibilityMenu(visibility: $vm.visibility)
                    }
                }
            }
        }
        // Per-step haptic on each Int step of the slider (Haptics allowed moment: "Selection tick per step").
        .sensoryFeedback(Haptics.selection(), trigger: vm.score)
        .background(Color.wbPaper)
        .wbAnimation(Motion.standard, value: vm.people)
        .task { await vm.loadCompanions(eventID: event.id, from: companionStore) }
    }
}

// MARK: - LogTopHeader

/// Grabber, then Cancel, "How was it?" and "No rating". Replaces the system drag indicator.
private struct LogTopHeader: View {

    let canClear: Bool
    let onCancel: () -> Void
    let onClear: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.wbGrabber)
                .frame(width: 36, height: 5)
                .frame(height: 22)
                .accessibilityHidden(true)
            ZStack {
                // At accessibility sizes the title would collide with the buttons.
                if !dynamicTypeSize.isAccessibilitySize {
                    Text("How was it?")
                        .wbType(.headline)
                        .foregroundStyle(Color.wbInk)
                        .accessibilityAddTraits(.isHeader)
                }
                HStack {
                    Button("Cancel", action: onCancel)
                        .foregroundStyle(Color.wbInk)
                        .frame(minHeight: Spacing.touchTarget)
                    Spacer()
                    Button("No rating", action: onClear)
                        .foregroundStyle(Color.wbSecondary)
                        .frame(minHeight: Spacing.touchTarget)
                        .opacity(canClear ? 1 : 0)
                        .disabled(!canClear)
                        .accessibilityHidden(!canClear)
                        .wbAnimation(Motion.standard, value: canClear)
                }
                .buttonStyle(.plain)
                .wbType(.pillLabel)
            }
            .padding(.horizontal, Spacing.lg)
        }
        .background(Color.wbPaper)
    }
}

// MARK: - BigScore

/// The number, leaning further right the better the night was, and the word for it.
private struct BigScore: View {

    let score: Int?

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    var body: some View {
        let tilt = score.map { Double($0 - 5) * 1.2 } ?? 0
        VStack(spacing: 0) {
            Text(score.map(String.init) ?? "–")
                .wbType(.logScore)
                // Already 148pt; growing it further would push the control off the screen.
                .dynamicTypeSize(...DynamicTypeSize.large)
                .contentTransition(.numericText(value: Double(score ?? 0)))
                .rotationEffect(.degrees(systemReduceMotion || reduceMotionOverride ? 0 : tilt))
            Text(score.map(LogSheetViewModel.ratingWord(for:)) ?? "Rate it later")
                .wbType(.title)
                .contentTransition(.opacity)
        }
        .foregroundStyle(Color.wbInk)
        .frame(maxWidth: .infinity)
        .wbAnimation(Motion.flick, value: score)
        // The rating control right below reads out the same thing.
        .accessibilityHidden(true)
    }
}

// MARK: - CompanionPicker

private struct CompanionPicker: View {

    let event: Event
    let people: [PersonResult]
    let picked: Set<UUID>
    let isPrivate: Bool
    let onToggle: (UUID) -> Void

    private var note: String {
        if people.isEmpty { return "Share the show with whoever was there." }
        if isPrivate { return "Only you can see this, so nobody gets an invite." }
        return "They get an invite, and show on your wristband once they accept or collect theirs."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Who were you with?")
                    .wbType(.groupTitle)
                    .foregroundStyle(Color.wbInk)
                    .accessibilityAddTraits(.isHeader)
                Text(note)
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Spacing.lg)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: Spacing.xs) {
                    ForEach(people, content: chip)
                    inviteChip
                }
            }
            .contentMargins(.horizontal, Spacing.lg, for: .scrollContent)
            .fixedSize(horizontal: false, vertical: true)
        }
        .sensoryFeedback(Haptics.selection(), trigger: picked)
    }

    /// For friends who aren't on Wristband.
    private var inviteChip: some View {
        ShareLink(item: ShareText.invite(event)) {
            Label("Invite a friend", systemImage: "square.and.arrow.up")
                .wbType(.pillLabel)
                .foregroundStyle(Color.wbInk)
                .lineLimit(1)
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: Spacing.chipHeight)
                .background(Color.wbFill, in: .capsule)
        }
        .buttonStyle(.wbPress)
        .accessibilityHint("Sends a message to someone who isn't on Wristband")
    }

    private func chip(_ person: PersonResult) -> some View {
        let isOn = picked.contains(person.id)
        return Button { onToggle(person.id) } label: {
            HStack(spacing: Spacing.xs) {
                AvatarView(url: person.avatarURL, initial: String(person.name.prefix(1)).uppercased(),
                           seed: person.id, diameter: 36, type: .avatarSmall)
                    .wbMotionRotation(isOn ? -10 : 0)
                    .wbMotionScale(isOn ? 1.08 : 1)
                Text(person.name.split(separator: " ").first.map(String.init) ?? person.name)
                    .wbType(.pillLabel)
                    .foregroundStyle(isOn ? Color.wbPaper : Color.wbInk)
                    .lineLimit(1)
            }
            .padding(.leading, 6)
            .padding(.trailing, Spacing.md)
            .frame(minHeight: Spacing.chipHeight)
            .background(isOn ? Color.wbInk : Color.wbFill, in: .capsule)
            .wbAnimation(Motion.flick, value: isOn)
        }
        .buttonStyle(.wbPress)
        .accessibilityLabel(person.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - VisibilityMenu

private struct VisibilityMenu: View {

    @Binding var visibility: LogVisibility

    private var summary: String {
        switch visibility {
        case .friends: "Friends can see this"
        case .everyone: "Everyone can see this"
        case .onlyMe: "Only you can see this"
        }
    }

    var body: some View {
        Menu {
            Picker("Who can see this", selection: $visibility) {
                ForEach([LogVisibility.friends, .everyone, .onlyMe], id: \.self) { Text($0.label).tag($0) }
            }
        } label: {
            HStack(spacing: Spacing.xxs) {
                Image(systemName: visibility == .onlyMe ? "lock" : "person.2")
                Text(summary)
                Image(systemName: "chevron.down").imageScale(.small)
            }
            .wbType(.meta)
            .foregroundStyle(Color.wbSecondary)
            .frame(minHeight: Spacing.touchTarget)
            .contentShape(.rect)
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Who can see this")
        .accessibilityValue(visibility.label)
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
