//
//  RevealView.swift
//  wristband
//
//  Full-screen cover after a wristband is collected: the page floods with the show's colour and
//  the new band drops onto your stack. A tied score is settled first (VersusView).
//  Design: design/v8/Reveal.dc.html, Versus.dc.html and Offline.dc.html.
//  Reduce Motion: the band fades in where it lands; the haptic still fires.
//

import SwiftUI
import Accessibility

// MARK: - Copy

enum RevealCopy {
    /// "Night Fever is band number 12. It's your second-best night so far."
    static func line(for wristband: Wristband, in stack: [ProfileWristband]) -> String {
        guard let mine = stack.first(where: { $0.event.id == wristband.eventID }),
              let rank = WristbandRanking.rank(of: mine.id, in: stack) else {
            return "\(wristband.eventName) is yours."
        }
        if rank.total == 1 { return "\(wristband.eventName) is where it starts." }
        // Only an edit already has a serial.
        let count = wristband.serial == nil
            ? "\(wristband.eventName) is band number \(rank.total)."
            : "\(wristband.eventName) is updated."
        guard mine.score != nil else { return "\(count)\nRate it whenever you like." }
        let place = switch rank.position {
        case 1: "It's your best night so far."
        case 2: "It's your second-best night so far."
        case 3: "It's your third-best night so far."
        default: "It goes in at number \(rank.position) of \(rank.total)."
        }
        return "\(count)\n\(place)"
    }
}

// MARK: - RevealView

/// - Parameters:
///   - wristband: The wristband to display (built by `EventDetailViewModel.collect`).
///   - outcome: `.posted` or `.queued` (saved on this phone, no signal).
///   - onDone: Called when the user taps Done. The caller dismisses the cover and routes to Stack.
struct RevealView: View {

    let wristband: Wristband
    let outcome: LogOutcome
    /// Plain-language note about photos that didn't attach. nil when there is nothing to say.
    var photoNotice: String? = nil
    /// The rest of the stack, so the new band has something to land on.
    var loadStack: () async -> [ProfileWristband] = {
        (try? await SupabaseProfileReader.live.myWristbands()) ?? []
    }
    var canAskForNotifications: () async -> Bool = SystemNotificationPermission.canAsk
    var tieWriter: any TieBreakWriting = SupabaseTieBreakWriter.live
    let onDone: () -> Void

    // MARK: - Private state

    @State private var line = ""
    /// Empty until the stack is known; then the old bands, then the new one on top.
    @State private var bands: [WristbandTower.Band] = []
    /// Toggles on each landing to trigger `Haptics.land()` exactly once per presentation.
    @State private var landHaptic = false
    /// Guards against replaying on unexpected reappears.
    @State private var hasPlayed = false
    /// Presents the Share cover. Separate from the Reveal cover, so closing Share leaves Reveal up.
    @State private var showShare = false
    @State private var offersNotifications = false
    @State private var stack: [ProfileWristband] = []
    @State private var tie: TiePair?
    /// Hides the words until the stack answered, so a tie never interrupts "Collected."
    @State private var isLanding = false

    private static let newBandID = UUID()
    private var isQueued: Bool { outcome == .queued }

    // MARK: - Body

    var body: some View {
        ZStack {
            page.accessibilityHidden(tie != nil)
            if let tie {
                VersusView(pair: tie, items: stack, doneTitle: "See your wristband") { answer in
                    Task { await settle(tie, answer) }
                }
                .transition(.opacity)
            }
        }
        .wbAnimation(Motion.standard, value: tie)
        .task { await play() }
    }

    private var page: some View {
        // Scrolls only when content outgrows the screen (AX sizes); otherwise fills it.
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: Spacing.md) {
                    BandPattern(pattern: wristband.style.pattern, scale: 2.4)
                        .frame(height: 74 + proxy.safeAreaInsets.top)
                        .padding(.top, -proxy.safeAreaInsets.top)
                    VStack(spacing: Spacing.xs) {
                        Text(isQueued ? "Got it." : "Collected.")
                            .wbType(.revealTitle)
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                            .accessibilityAddTraits(.isHeader)
                        Text(isQueued
                             ? "No signal in here. Your wristband is saved on this phone and will post when you're back online."
                             : line)
                            .wbType(.headline)
                            .contentTransition(.opacity)
                            .frame(minHeight: 48, alignment: .top)
                        if let photoNotice {
                            Text(photoNotice).wbType(.meta)
                        }
                    }
                    .padding(.horizontal, Spacing.lg)
                    .opacity(isLanding ? 1 : 0)
                    Spacer(minLength: 0)
                    ZStack {
                        if !bands.isEmpty {
                            WristbandTower(
                                bands: bands,
                                limit: 9,
                                radiusX: 116,
                                pageColor: wristband.style.color,
                                highlighted: Self.newBandID,
                                label: "\(wristband.eventName) landing on top of your stack"
                            )
                        }
                    }
                    // Centred between the words and the buttons, whatever the stack's height.
                    .frame(minHeight: 270)
                    .wbAnimation(Motion.arrival, value: bands)
                    Spacer(minLength: 0)
                    VStack(spacing: Spacing.sm) {
                        Button { showShare = true } label: {
                            Label("Share it", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.wbInk)
                        .accessibilityHint("Opens layouts to share this wristband")
                        Button("Done", action: onDone)
                            .buttonStyle(.wbWhite)
                            .accessibilityHint("Goes to your stack.")
                        if offersNotifications {
                            Button("Hear when a friend was there too", systemImage: "bell") { Task { await askForNotifications() } }
                                .buttonStyle(.wbTextInk)
                                .accessibilityHint("Asks iOS for permission to send notifications")
                                .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, Spacing.lg)
                }
                .padding(.bottom, Spacing.sm)
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Color.wbInk)
        .background(wristband.style.color, ignoresSafeAreaEdges: .all)
        .wbAnimation(Motion.standard, value: line)
        .wbAnimation(Motion.standard, value: isLanding)
        .wbAnimation(Motion.standard, value: offersNotifications)
        .sensoryFeedback(Haptics.land(), trigger: landHaptic)
        .fullScreenCover(isPresented: $showShare) { 
            // One band means the stack never loaded (offline), so "1 show" could be wrong.
            ShareView(wristband: wristband, bands: bands.count > 1 ? bands : [])
        }
        .sensoryFeedback(Haptics.sheetOpen(), trigger: showShare) { _, new in new }
    }

    private func play() async {
        guard !hasPlayed else { return }
        hasPlayed = true
        stack = await stackOrTimeout()
        tie = TieBreaker.next(in: stack, for: wristband.eventID)
        if tie == nil { await land() }
    }

    private func settle(_ pair: TiePair, _ answer: VersusView.Answer) async {
        guard tie != nil else { return } // a second tap while leaving
        tie = nil
        if case .decided(let winner) = answer {
            let placed = TieBreaker.settled(pair, winner: winner, in: stack)
            stack = stack.map { $0.id == placed.id ? placed : $0 }
            // A failed save changes nothing for good: Ranked asks again.
            Task { try? await tieWriter.place(wristbandID: placed.id, at: placed.tieKey) }
        }
        await land()
    }

    private func land() async {
        isLanding = true
        line = RevealCopy.line(for: wristband, in: stack)
        // Post a VoiceOver announcement so the user learns the outcome immediately.
        let notice = photoNotice.map { " \($0)" } ?? ""
        AccessibilityNotification.Announcement(
            isQueued ? "Got it. \(wristband.eventName) is saved on this phone.\(notice)" : "Collected. \(line)\(notice)"
        ).post()

        bands = stack.filter { $0.event.id != wristband.eventID }.towerBands
        // Let the old bands settle first.
        if !bands.isEmpty { try? await Task.sleep(for: .seconds(0.7)) }
        bands.append(.init(id: Self.newBandID, style: wristband.style))
        try? await Task.sleep(for: .seconds(Motion.arrivalResponse * 0.7))
        landHaptic.toggle()
        if !isQueued { offersNotifications = await canAskForNotifications() }
    }

    private func askForNotifications() async {
        offersNotifications = false
        if (try? await SystemNotificationPermission().requestAuthorization()) == true {
            await PushRegistrar.shared.registerIfAuthorized()
        }
    }

    /// A slow connection must not hold up the moment: after 1.5s the band lands on its own.
    private func stackOrTimeout() async -> [ProfileWristband] {
        if isQueued { return [] }
        let load = loadStack
        return await withTaskGroup(of: [ProfileWristband].self) { group in
            group.addTask { await load() }
            group.addTask { try? await Task.sleep(for: .seconds(1.5)); return [] }
            let first = await group.next() ?? []
            group.cancelAll()
            return first
        }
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
