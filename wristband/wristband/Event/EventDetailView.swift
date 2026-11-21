//
//  EventDetailView.swift
//  wristband
//
//  B08 Event Detail screen (F3-01).
//  Design reference: design/v4/screens/V4Event.dc.html
//
//  Sections (top to bottom):
//    HeroHeader       — radial-gradient hero with Back / Save / Share circle buttons
//    ScoreBlock       — Display score + 11-bucket histogram
//    FriendsSection   — Friends who were there (initials rows)
//    DetailsSection   — Venue / Opener / Source
//    StickyActionBar  — "I was there" orange button (opens the Log sheet)
//

import SwiftUI

// MARK: - EventDetailView

/// B08 Event Detail screen. Pushes onto the NavigationStack owned by SearchStartContent.
struct EventDetailView: View {

    let event: Event

    @State private var vm: EventDetailViewModel
    // F4-01: drives the Log sheet presentation.
    @State private var showLogSheet: Bool = false
    // F4-03: drives the Reveal full-screen cover presentation.
    @State private var showReveal: Bool = false
    /// Set by Done; the tab switch and Search close run after the cover finishes dismissing.
    @State private var revealDone: Bool = false
    /// True from the Log sheet's appear to the end of its dismiss animation (the binding flips earlier).
    @State private var logSheetOnScreen: Bool = false
    /// Opened from a row's Log pill: show the Log sheet once, after load so the edit prefill is ready.
    private var openLogOnLoad = false
    @State private var didAutoOpenLog = false
    @Environment(\.dismiss) private var dismiss
    // F4-02: optional so previews that do not inject the store still compile.
    @Environment(PendingWristbandWritesStore.self) private var pendingStore: PendingWristbandWritesStore?
    // F4-03: optional so previews that do not inject AppShell still compile.
    @Environment(AppShell.self) private var appShell: AppShell?

    /// Production init. Creates a view model with live Supabase readers.
    init(event: Event, openLogOnLoad: Bool = false) {
        self.event = event
        self.openLogOnLoad = openLogOnLoad
        _vm = State(initialValue: EventDetailViewModel(event: event))
    }

    /// Preview / test init. Accepts a pre-configured view model with stubbed readers.
    init(event: Event, viewModel: EventDetailViewModel) {
        self.event = event
        _vm = State(initialValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HeroHeader(
                    event: event,
                    isSaved: vm.isSaved,
                    onBack: { dismiss() },
                    onSave: { vm.toggleSaved() },
                    onShare: { /* F8: share sheet */ }
                )

                ScoreBlock(state: vm.scoreState)
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.lg)

                FriendsSection(state: vm.friendsState)
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.xl)

                DetailsSection(event: event)
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.xl)
                    .padding(.bottom, Spacing.xxl)
            }
        }
        // Hero is full-bleed under the status bar; HeroHeader reserves its own 54pt status spacer (V4Event line 27).
        .ignoresSafeArea(edges: .top)
        .background(Color.wbPaper)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom) {
            StickyActionBar {
                Button("I was there") {
                    // F4-01: presents the Log sheet, once the own-wristband lookup is safe.
                    Task { if await vm.prepareLogSheet() { showLogSheet = true } }
                }
                .buttonStyle(.wbOrange)
                .disabled(!vm.isLookupSettled)
                .accessibilityHint("Opens the show logging flow.")
            }
        }
        .wbToast($vm.saveError)
        .wbToast($vm.collectToast)
        // F4-02: Log sheet — passes prefill for the edit path; collect wired to Supabase.
        // F4-03: a collect that resolved while the sheet was closing presents Reveal here,
        // so the cover never stacks on a dismissing sheet.
        .sheet(isPresented: $showLogSheet, onDismiss: {
            logSheetOnScreen = false
            if vm.lastOutcome != nil { showReveal = true }
        }) {
            LogSheetView(event: event, prefill: vm.prefill, onCollect: { draft in
                vm.collect(draft)
            })
            .onAppear { logSheetOnScreen = true }
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
            .presentationBackground(Color.wbPaper)
        }
        // F4-01: fires haptic only on false → true (sheet opening). Dismiss produces no haptic.
        .sensoryFeedback(Haptics.sheetOpen(), trigger: showLogSheet) { _, new in new }
        // F4-03: watch for a collect outcome and present Reveal.
        .onChange(of: vm.lastOutcome) { _, newOutcome in
            if newOutcome != nil, !logSheetOnScreen {
                showReveal = true
            }
        }
        // F4-03: Reveal full-screen cover. `onDone` handles navigation + state reset.
        .fullScreenCover(isPresented: $showReveal, onDismiss: {
            vm.clearRevealState()
            // Run after the cover is gone so two presentations never dismiss in one transaction.
            if revealDone {
                revealDone = false
                appShell?.selectedTab = .profile
                appShell?.isSearchPresented = false
            }
        }) {
            if let wristband = vm.collectedWristband, let outcome = vm.lastOutcome {
                RevealView(wristband: wristband, outcome: outcome) {
                    revealDone = true
                    showReveal = false
                }
            }
        }
        .task {
            // Wire the pending store before loading so collect() can enqueue if needed.
            vm.pendingWritesStore = pendingStore
            await vm.load()
            guard !Task.isCancelled else { return }
            if openLogOnLoad, !didAutoOpenLog {
                didAutoOpenLog = true
                if vm.shouldAutoOpenLog() { showLogSheet = true }
            }
        }
    }
}

// MARK: - HeroHeader

private struct HeroHeader: View {

    let event: Event
    let isSaved: Bool
    let onBack: () -> Void
    let onSave: () -> Void
    let onShare: () -> Void

    var body: some View {
        ZStack {
            // 1. Radial gradient background — V4Event line 24.
            EllipticalGradient(
                stops: [
                    .init(color: Color.wbPosterGlow, location: 0),     // #40404C V4Event line 24
                    .init(color: Color.wbPosterMid, location: 0.55),  // #1D1D23 V4Event line 24
                    .init(color: Color.wbInk, location: 1),                                                      // #141418 = wbInk V4Event line 24
                ],
                center: UnitPoint(x: 0.72, y: 0.18),
                startRadiusFraction: 0,
                endRadiusFraction: 1
            )

            // 2. Top linear overlay — V4Event line 25.
            // height: 130px; gradient rgba(14,14,17,0.42) → transparent
            LinearGradient(
                colors: [Color.wbNight.opacity(0.42), .clear], // V4Event line 25: rgba(14,14,17,0.42)
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 130)                             // V4Event line 25
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            // 3. Bottom linear overlay — V4Event line 26.
            // height: 250px; gradient transparent → rgba(14,14,17,0.74)
            LinearGradient(
                colors: [.clear, Color.wbNight.opacity(0.74)], // V4Event line 26: rgba(14,14,17,0.74)
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 250)                             // V4Event line 26
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)

            // 4. Content: status spacer + circle buttons + flex spacer + title block.
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.frame(height: 54)   // V4Event line 27: status bar spacer 54px

                // Circle buttons row — V4Event line 28: height 44px, padding 0 12px.
                HStack {
                    HeroCircleButton(
                        systemName: "chevron.left",
                        accessibilityLabel: "Back",
                        accessibilityHint: "Returns to the previous screen.",
                        action: onBack
                    )

                    Spacer()

                    HStack(spacing: Spacing.xs) {  // V4Event line 28: gap 8px between save/share
                        HeroCircleButton(
                            systemName: isSaved ? "bookmark.fill" : "bookmark",
                            accessibilityLabel: isSaved ? "Saved" : "Save show",
                            accessibilityHint: "Double tap to toggle.",
                            useHierarchicalRendering: true,
                            action: onSave
                        )
                        .wbAnimation(Motion.standard, value: isSaved)

                        HeroCircleButton(
                            systemName: "square.and.arrow.up",
                            accessibilityLabel: "Share, not available yet", // F8:
                            accessibilityHint: "",
                            action: onShare
                        )
                    }
                }
                .padding(.horizontal, Spacing.sm) // V4Event line 28: padding: 0 12px

                Spacer(minLength: 0)

                // Title block — V4Event lines 33–37.
                VStack(alignment: .leading, spacing: 0) {
                    // Tour overline — V4Event line 34: 11px 800 weight, letter-spacing 1.2px.
                    // Static placeholder until F11 provides tour data.
                    Text("NIGHT FEVER TOUR · STOP 16 OF 24") // F11: replace with real tour data
                        .wbType(.overline)
                        .textCase(.uppercase)
                        .foregroundStyle(Color.white.opacity(0.9))
                        .accessibilityHidden(true) // F11: add accessibility when real data exists

                    // Event name — V4Event line 35: 44px 800 weight, letter-spacing -1.6px = .display token.
                    Text(event.name)
                        .wbType(.display)
                        .foregroundStyle(Color.white)
                        .minimumScaleFactor(0.75) // Prevents overflow at AX5 (spec edge case 8)
                        .padding(.top, 6) // V4Event line 35: margin-top: 6px; off-grid, inline per spec

                    // Date + venue — V4Event line 36: 15px 600 weight, opacity 0.92.
                    Text(heroDateVenue)
                        .wbType(.body)
                        .foregroundStyle(Color.white.opacity(0.92)) // V4Event line 36: opacity 0.92
                        .padding(.top, Spacing.xs)
                }
                .padding(.horizontal, Spacing.lg) // V4Event line 33: padding: 0 20px 20px
                .padding(.bottom, Spacing.lg)
            }
            .foregroundStyle(Color.white) // All hero content is white
        }
        .frame(minHeight: 372, alignment: .bottom) // V4Event line 24: height 372px; min to allow AX5 growth
    }

    private var heroDateVenue: String {
        let dateString = Self.heroDateFormatter.string(from: event.startsAt)
        let venue = event.venueName
        let city = event.venueCity.map { ", \($0)" } ?? ""
        return "\(dateString)\n\(venue)\(city)"  // V4Event line 36: "Venue, City" on one line
    }

    private static let heroDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d, yyyy · h:mm a"
        return f
    }()
}

// MARK: - HeroCircleButton

/// 40 × 40pt circle button on a translucent Night background.
///
/// Hit target is extended to 44pt via `.padding(2)` + `.contentShape(Rectangle())`.
/// Source: V4Event line 29.
private struct HeroCircleButton: View {

    let systemName: String
    let accessibilityLabel: String
    let accessibilityHint: String
    var useHierarchicalRendering: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if useHierarchicalRendering {
                    Image(systemName: systemName)
                        .symbolRenderingMode(.hierarchical)
                } else {
                    Image(systemName: systemName)
                }
            }
            .font(.system(size: 20, weight: .semibold)) // V4Event line 29: 20pt SF Symbol in fixed 40pt circle
            .foregroundStyle(Color.white)
            .frame(width: 40, height: 40)               // V4Event line 29
            .background(
                Circle().fill(Color.wbNight.opacity(0.32)) // V4Event line 29: rgba(14,14,17,0.32)
            )
        }
        .buttonStyle(.plain)
        .padding(2) // Extend hit target from 40pt to 44pt (HIG minimum)
        .contentShape(Rectangle())
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
    }
}

// MARK: - ScoreBlock

private struct ScoreBlock: View {

    let state: SectionState<EventScore>

    var body: some View {
        switch state {
        case .loading:
            HStack(alignment: .bottom, spacing: 18) { // V4Event line 41: gap 18px
                VStack(alignment: .leading, spacing: 6) {
                    Text("—")
                        .wbType(.displayBig)
                        .foregroundStyle(Color.wbInk)
                    Text("— ratings")
                        .wbType(.meta)
                        .foregroundStyle(Color.wbSecondary)
                }
                Spacer()
            }
            .redacted(reason: .placeholder)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading score")

        case .loaded(let score):
            loadedScoreView(score)

        case .unavailable:
            Text("Score not available yet.")
                .wbType(.meta)
                .foregroundStyle(Color.wbSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("Score not available yet.")
        }
    }

    @ViewBuilder
    private func loadedScoreView(_ score: EventScore) -> some View {
        HStack(alignment: .bottom, spacing: 18) { // V4Event line 41: gap 18px
            // Score number + caption
            VStack(alignment: .leading, spacing: 6) {
                Text(score.averageDisplay)
                    .wbType(.displayBig)                // V4Event line 42: 56px 800 weight -2.4 tracking
                    .foregroundStyle(Color.wbInk)
                    .accessibilityHidden(true)          // Combined label on the HStack covers this

                Text(score.countCaption)
                    .wbType(.meta)                      // V4Event line 42: 13px color #6E6E7A
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityHidden(true)
            }

            if score.isShown {
                // Histogram — V4Event lines 43–46.
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .bottom, spacing: 3) { // V4Event line 43: gap 3px
                        ForEach(0...10, id: \.self) { index in
                            histogramBar(
                                bucketValue: score.buckets[safe: index] ?? 0,
                                isTallest: index == score.tallestBucketIndex,
                                maxBucket: score.maxBucket
                            )
                        }
                    }
                    .frame(height: 52)   // V4Event line 43: height 52px (max bar height)

                    // Axis labels — V4Event line 45: 0 / 5 / 10.
                    HStack {
                        Text("0")
                        Spacer()
                        Text("5")
                        Spacer()
                        Text("10")
                    }
                    .wbType(.rowVenue)
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityHidden(true) // Combined label covers the histogram
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true) // Combined row label covers the whole block
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(scoreAccessibilityLabel(score))
    }

    private func histogramBar(bucketValue: Int, isTallest: Bool, maxBucket: Int) -> some View {
        let minHeight: CGFloat = 3     // V4Event line 44: empty bucket minimum 3px
        let maxHeight: CGFloat = 52    // V4Event line 44: max bar height 52px
        let height: CGFloat = maxBucket == 0
            ? minHeight
            : max(minHeight, CGFloat(bucketValue) / CGFloat(maxBucket) * maxHeight)

        return RoundedRectangle(cornerRadius: 2, style: .continuous) // V4Event line 44: border-radius 2px
            // Tallest bar uses wbInk; idle bars use #D9D9E0 — no token yet; add wbBarIdle when defined (V4Event line 44)
            .fill(isTallest ? Color.wbInk : Color(red: 0xD9/255.0, green: 0xD9/255.0, blue: 0xE0/255.0))
            .frame(maxWidth: .infinity)
            .frame(height: height)
    }

    private func scoreAccessibilityLabel(_ score: EventScore) -> String {
        guard score.isShown else {
            return "No score yet. \(score.count) of \(EventScore.minimumRatings) ratings needed."
        }
        return "Score \(score.averageDisplay) out of 10 across \(score.count) ratings. Most common score: \(score.tallestBucketIndex)."
    }
}

// MARK: - FriendsSection

private struct FriendsSection: View {

    let state: SectionState<[FriendWristbandEntry]>

    var body: some View {
        switch state {
        case .loading:
            EmptyView()

        case .loaded(let friends):
            if friends.isEmpty {
                Text("No friends logged this show yet.")
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    // Section header — V4Event line 49: 20px 800 -0.4 tracking = .title token.
                    HStack(alignment: .firstTextBaseline) {
                        Text("Friends who were there")
                            .wbType(.title)
                            .foregroundStyle(Color.wbInk)
                            .accessibilityAddTraits(.isHeader)

                        Spacer()

                        Button {
                            // F7: show all friends
                        } label: {
                            Text("All \(friends.count)")
                                .wbType(.pillLabel)
                                .foregroundStyle(Color.wbOrangeText)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Show all \(friends.count) friends")
                        .accessibilityHint("Not available yet.") // F7:
                    }

                    VStack(spacing: 0) {
                        ForEach(Array(friends.enumerated()), id: \.element.id) { index, entry in
                            FriendWristbandRow(entry: entry)

                            if index < friends.count - 1 {
                                Color.wbHairline.frame(height: 1)
                            }
                        }
                    }
                    .padding(.top, Spacing.xxs)
                }
            }

        case .unavailable:
            // Distinct from the empty state so an outage doesn't read as "no friends were there".
            Text("Friends couldn't load right now.")
                .wbType(.meta)
                .foregroundStyle(Color.wbSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - FriendWristbandRow

private struct FriendWristbandRow: View {

    let entry: FriendWristbandEntry

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
    }

    var body: some View {
        layout {
            // Initials avatar — V4Event line 54: 36 × 36pt on wbFill disc.
            Circle()
                .fill(Color.wbFill)
                .frame(width: 36, height: 36) // V4Event line 54: 36px circle
                .overlay(
                    Text(initials)
                        .wbType(.serial)
                        .foregroundStyle(Color.wbSecondary)
                        // Decorative, in a fixed 36pt disc; the row label carries the name.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                )
                .accessibilityHidden(true)
                .flexibleFrame(isAX: dynamicTypeSize.isAccessibilitySize)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayName)
                    .wbType(.headline)
                    .foregroundStyle(Color.wbInk)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)

                Text(noteText)
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            // Score chip — V4Event line 54: 34pt circle, 1.5pt wbInk stroke.
            Text("\(entry.score)")
                .wbType(.rowScore)
                .foregroundStyle(Color.wbInk)
                // Fixed 34pt chip; the row's accessibility label carries the score.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 34, height: 34) // V4Event line 54: 34px circle
                .background(
                    Circle()
                        .stroke(Color.wbInk, lineWidth: 1.5) // V4Event line 54: 1.5px stroke
                )
                .accessibilityHidden(true) // Combined row label covers score
        }
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.displayName). Rated \(entry.score) out of 10. \(noteText).")
    }

    private var noteText: String {
        let trimmed = entry.note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "No note" : trimmed
    }

    private var initials: String {
        let words = entry.displayName.split(separator: " ").prefix(2)
        return words.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}

// MARK: - DetailsSection

private struct DetailsSection: View {

    let event: Event

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Details")
                .wbType(.title)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                DetailRow(
                    systemName: "mappin.and.ellipse",
                    label: "Venue",
                    value: venueValue
                )
                Color.wbHairline.frame(height: 1)

                DetailRow(
                    systemName: "person.2",
                    label: "Opener",
                    value: "TBA" // F11: replace with real opener data
                )
                Color.wbHairline.frame(height: 1)

                DetailRow(
                    systemName: "ticket",
                    label: "Source",
                    value: sourceDisplayName
                )
            }
            .padding(.top, Spacing.xs)
        }
    }

    private var venueValue: String {
        guard let city = event.venueCity, !city.isEmpty else {
            return event.venueName
        }
        return "\(event.venueName) · \(city)"
    }

    private var sourceDisplayName: String {
        switch event.source.lowercased() {
        case "ticketmaster": return "Ticketmaster"
        case "jambase":      return "JamBase"
        case "seed":         return "Seed"
        default:             return event.source.capitalized
        }
    }
}

// MARK: - DetailRow

private struct DetailRow: View {

    let systemName: String
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            Image(systemName: systemName)
                .foregroundStyle(Color.wbSecondary)
                .frame(width: 20, height: 20) // V4Event line 61: 20pt SF Symbol
                .accessibilityHidden(true)

            Text(label)
                .wbType(.caption)
                .foregroundStyle(Color.wbSecondary)
                .frame(width: 70, alignment: .leading) // V4Event line 61: 70px label gutter

            Text(value)
                .wbType(.headline)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Spacing.sm)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value).")
    }
}

// MARK: - Array safe subscript (file-private)

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - FriendWristbandRow layout helper

private extension View {
    /// Keeps avatar circle fixed at 36pt outside AX sizes; lets it grow at AX sizes.
    @ViewBuilder
    func flexibleFrame(isAX: Bool) -> some View {
        if isAX {
            self.frame(minWidth: 36, minHeight: 36)
        } else {
            self.fixedSize()
        }
    }
}

// MARK: - Preview helpers (file-private)

private let previewNow = Date()

private let previewEvent = Event(
    id: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!,
    name: "Night Fever",
    venueName: "Rogers Place",
    venueCity: "Edmonton",
    startsAt: previewNow,
    year: 2026,
    source: "ticketmaster",
    sourceId: "preview-1"
)

private struct StubScoreReader: EventScoreReader {
    let result: EventScore
    func score(for eventID: UUID) async throws -> EventScore { result }
}

private struct StubScoreReaderUnavailable: EventScoreReader {
    struct E: Error {}
    func score(for eventID: UUID) async throws -> EventScore { throw E() }
}

private struct StubFriendsReader: FriendsEventWristbandsReader {
    let result: [FriendWristbandEntry]
    func friends(at eventID: UUID) async throws -> [FriendWristbandEntry] { result }
}

private struct StubSavedClient: SavedEventsClient {
    var saved: Bool = false
    func isSaved(eventID: UUID) async throws -> Bool { saved }
    func setSaved(eventID: UUID, saved: Bool) async throws {}
}

private let previewScore = EventScore(
    avg: 8.7,
    count: 212,
    buckets: [0, 0, 0, 0, 0, 1, 4, 20, 60, 98, 29]
)

private let previewFriends: [FriendWristbandEntry] = [
    FriendWristbandEntry(
        ownerID: UUID(uuidString: "BBBBBBBB-0000-0000-0000-000000000001")!,
        displayName: "Maya Chen",
        username: "mayac",
        avatarURL: nil,
        score: 10,
        note: "Three encores and the whole floor still wanted more."
    ),
    FriendWristbandEntry(
        ownerID: UUID(uuidString: "BBBBBBBB-0000-0000-0000-000000000002")!,
        displayName: "Dev Patel",
        username: "devp",
        avatarURL: nil,
        score: 8,
        note: "Sound was a bit muddy up in the 200s."
    ),
    FriendWristbandEntry(
        ownerID: UUID(uuidString: "BBBBBBBB-0000-0000-0000-000000000003")!,
        displayName: "Sam Okafor",
        username: "samo",
        avatarURL: nil,
        score: 9,
        note: nil
    ),
]

private func makePreviewVM(
    score: EventScore = previewScore,
    friends: [FriendWristbandEntry] = previewFriends,
    saved: Bool = false
) -> EventDetailViewModel {
    EventDetailViewModel(
        event: previewEvent,
        scoreReader: StubScoreReader(result: score),
        friendsReader: StubFriendsReader(result: friends),
        savedEventsClient: StubSavedClient(saved: saved)
    )
}

// MARK: - Previews

#Preview("EventDetailView · default (B08)") {
    NavigationStack {
        EventDetailView(event: previewEvent, viewModel: makePreviewVM())
    }
}

#Preview("EventDetailView · score unavailable") {
    NavigationStack {
        EventDetailView(
            event: previewEvent,
            viewModel: EventDetailViewModel(
                event: previewEvent,
                scoreReader: StubScoreReaderUnavailable(),
                friendsReader: StubFriendsReader(result: previewFriends),
                savedEventsClient: StubSavedClient()
            )
        )
    }
}

#Preview("EventDetailView · zero ratings") {
    NavigationStack {
        EventDetailView(
            event: previewEvent,
            viewModel: makePreviewVM(
                score: EventScore(avg: 0, count: 0, buckets: Array(repeating: 0, count: 11))
            )
        )
    }
}

#Preview("EventDetailView · under 3 ratings (hidden)") {
    NavigationStack {
        EventDetailView(
            event: previewEvent,
            viewModel: makePreviewVM(
                score: EventScore(avg: 0, count: 2, buckets: Array(repeating: 0, count: 11))
            )
        )
    }
}

#Preview("EventDetailView · no friends") {
    NavigationStack {
        EventDetailView(event: previewEvent, viewModel: makePreviewVM(friends: []))
    }
}

#Preview("EventDetailView · saved") {
    NavigationStack {
        EventDetailView(event: previewEvent, viewModel: makePreviewVM(saved: true))
    }
}

#Preview("EventDetailView · AX5") {
    NavigationStack {
        EventDetailView(event: previewEvent, viewModel: makePreviewVM())
    }
    .environment(\.dynamicTypeSize, .accessibility5)
}
