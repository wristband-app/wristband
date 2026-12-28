//
//  WristbandDetailView.swift
//  wristband
//
//  B14 Wristband detail (F5-02). Design: design/v4/screens/V4Ticket.dc.html.
//  Pushed from Profile with a zoom from the tapped band. Edit re-opens the Log sheet
//  pre-filled and updates this screen and Profile in place (no Reveal: re-rating isn't a
//  new collect). Delete hands back to Profile, which runs the F4-04 remove-with-Undo.
//

import SwiftUI

struct WristbandDetailView: View {

    @State private var vm: WristbandDetailViewModel
    @State private var showLog = false
    @State private var showEvent = false
    @State private var showShare = false
    let onDelete: () -> Void

    @Environment(PendingWristbandWritesStore.self) private var pendingStore: PendingWristbandWritesStore?

    /// Production init: live Supabase readers.
    init(
        item: ProfileWristband,
        collection: [ProfileWristband],
        onUpdate: @escaping (ProfileWristband) -> Void,
        onDelete: @escaping () -> Void
    ) {
        _vm = State(initialValue: WristbandDetailViewModel(item: item, collection: collection, onUpdate: onUpdate))
        self.onDelete = onDelete
    }

    /// Preview / test init.
    init(viewModel: WristbandDetailViewModel, onDelete: @escaping () -> Void = {}) {
        _vm = State(initialValue: viewModel)
        self.onDelete = onDelete
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                WristbandHero(wristband: vm.item.wristband)
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    DetailStatBand(
                        rank: vm.rank, scoreState: vm.scoreState, friendsState: vm.friendsState,
                        onOpenEvent: { showEvent = true }
                    )
                    DetailNoteSection(note: vm.item.note)
                    DetailWithSection(companions: vm.companions, friendsState: vm.friendsState)
                    DetailPhotosSection(state: vm.photosState)
                    DetailEventLinkRow(onTap: { showEvent = true })
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.xl)
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(Color.wbPaper)
        .navigationBarTitleDisplayMode(.inline)
        .scrollEdgeEffectHidden(true, for: .top)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Edit", systemImage: "pencil") { showLog = true }
                        .disabled(vm.isSaving)
                    Button("Delete wristband", systemImage: "trash", role: .destructive, action: onDelete)
                }
                .accessibilityHint("Edit or delete this wristband")
            }
        }
        .toolbarVisibility(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom) {
            StickyActionBar {
                DetailActionButtons(isSaving: vm.isSaving, onEdit: { showLog = true }, onShare: { showShare = true })
            }
        }
        .wbToast($vm.toast)
        .wbAnimation(Motion.standard, value: vm.item)
        .wbAnimation(Motion.standard, value: vm.companions)
        .sheet(isPresented: $showLog) {
            LogSheetView(event: vm.item.event, prefill: vm.prefill, onCollect: { vm.save($0, photos: $1) })
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .presentationBackground(Color.wbPaper)
        }
        .sensoryFeedback(Haptics.sheetOpen(), trigger: showLog) { _, new in new }
        .fullScreenCover(isPresented: $showShare) { 
            ShareView(wristband: vm.item.wristband, bands: vm.collection.towerBands)
        }
        .sensoryFeedback(Haptics.sheetOpen(), trigger: showShare) { _, new in new }
        .navigationDestination(isPresented: $showEvent) { EventDetailView(event: vm.item.event) }
        .onChange(of: showEvent) { old, new in
            if old, !new { Task { await vm.reloadOwnWristband() } }
        }
        .task {
            vm.pendingWritesStore = pendingStore
            await vm.load()
        }
    }
}

// MARK: - Hero

/// The band itself, on a page of its own colour. It swings into place, and again when tapped.
private struct WristbandHero: View {
    let wristband: Wristband

    @State private var swings = 0
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    var body: some View {
        let still = systemReduceMotion || reduceMotionOverride
        VStack(spacing: Spacing.xs) {
            WristbandRing(
                style: wristband.style, radiusX: 98, radiusY: 42, width: 34,
                pageColor: wristband.style.color, bandColor: .white
            )
            .keyframeAnimator(initialValue: 0.0, trigger: swings) { ring, angle in
                ring.rotationEffect(.degrees(angle - 7))
            } keyframes: { _ in
                SpringKeyframe(still ? 0 : -14, duration: 0.16)
                SpringKeyframe(still ? 0 : 8, duration: 0.2)
                SpringKeyframe(0, duration: 0.4)
            }
            .frame(height: 130)
            .contentShape(.rect)
            .onTapGesture { swings += 1 }
            .onAppear { swings += 1 }
            Text(wristband.eventName)
                .wbType(.display)
                .minimumScaleFactor(0.6)
                .accessibilityHidden(true)
            Text("\(wristband.date.formatted(.dateTime.month().day().year())) · \(wristband.venueName)")
                .wbType(.importTitle)
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Color.wbInk)
        .padding(.horizontal, Spacing.lg)
        .padding(.top, 104) // status bar and the native toolbar
        .padding(.bottom, Spacing.lg)
        .frame(maxWidth: .infinity)
        .background {
            // Tall enough that pulling down never shows the page behind.
            wristband.style.color.padding(.top, -600)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WristbandAccessibilityLabel.label(for: wristband, variant: .yours))
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Previews

#if DEBUG
private struct PreviewScoreReader: EventScoreReader {
    enum Mode { case loaded(EventScore), loading, failing }
    let mode: Mode
    func score(for eventID: UUID) async throws -> EventScore {
        switch mode {
        case .loaded(let score): return score
        case .loading: try await Task.sleep(for: .seconds(3600)); throw CancellationError()
        case .failing: throw EventScoreReaderError.notConfigured
        }
    }
}

private struct PreviewFriendsReader: FriendsEventWristbandsReader {
    enum Mode { case loaded([FriendWristbandEntry]), loading, failing }
    let mode: Mode
    func friends(at eventID: UUID) async throws -> [FriendWristbandEntry] {
        switch mode {
        case .loaded(let friends): return friends
        case .loading: try await Task.sleep(for: .seconds(3600)); throw CancellationError()
        case .failing: throw FriendsEventWristbandsReaderError.notConfigured
        }
    }
}

private struct PreviewPhotoRows: WristbandPhotoRows {
    func photos(wristbandID: UUID) async throws -> [WristbandPhoto] { [] }
}

private struct PreviewUserWristbandReader: UserWristbandReader {
    func myWristband(for eventID: UUID) async throws -> ExistingWristband? { nil }
}

private struct PreviewWriter: WristbandWriter {
    func save(_ draft: LogDraft) async throws {}
}

private struct DetailPreview: View {
    enum Scenario { case loaded, loading, failing, emptyNote, underThree, noFriends, longNote }
    var scenario: Scenario = .loaded
    /// Pushed over a root so the native back button shows.
    var isPushed = false

    var body: some View {
        if isPushed {
            NavigationStack {
                Color.wbPaper.navigationDestination(isPresented: .constant(true)) {
                    WristbandDetailView(viewModel: makeModel())
                }
            }
        } else {
            NavigationStack { WristbandDetailView(viewModel: makeModel()) }
        }
    }

    private func makeModel() -> WristbandDetailViewModel {
        let collection = ProfileFixtures.wristbands()
        var item = collection[0]
        switch scenario {
        case .emptyNote: item.note = nil
        case .longNote: item.note = String(repeating: ProfileFixtures.fixtureNote + " ", count: 4)
        default: break
        }
        let people = ["Maya Chen", "Dev Patel", "Sam Okafor"].enumerated().map {
            FriendWristbandEntry(
                ownerID: UUID(uuidString: "0000000A-0000-0000-0000-00000000000\($0.offset)")!,
                displayName: $0.element, username: "u\($0.offset)", avatarURL: nil, score: 8, note: nil
            )
        }
        let score: PreviewScoreReader.Mode = switch scenario {
        case .loading: .loading
        case .failing: .failing
        case .underThree: .loaded(EventScore(avg: 7, count: 2, buckets: Array(repeating: 0, count: 11)))
        default: .loaded(EventScore(avg: 8.7, count: 24, buckets: Array(repeating: 1, count: 11)))
        }
        let friends: PreviewFriendsReader.Mode = switch scenario {
        case .loading: .loading
        case .failing: .failing
        case .noFriends, .underThree: .loaded([])
        default: .loaded(people)
        }
        return WristbandDetailViewModel(
            item: item, collection: collection,
            scoreReader: PreviewScoreReader(mode: score),
            friendsReader: PreviewFriendsReader(mode: friends),
            userWristbandReader: PreviewUserWristbandReader(),
            photoRows: PreviewPhotoRows(),
            writer: PreviewWriter(),
            currentUserIDProvider: { ProfileFixtures.userID }
        )
    }
}

#Preview("Detail · loaded") { DetailPreview() }
#Preview("Detail · pushed") { DetailPreview(isPushed: true) }
#Preview("Detail · loading") { DetailPreview(scenario: .loading) }
#Preview("Detail · readers failing") { DetailPreview(scenario: .failing) }
#Preview("Detail · empty note") { DetailPreview(scenario: .emptyNote) }
#Preview("Detail · long note") { DetailPreview(scenario: .longNote) }
#Preview("Detail · under 3 ratings") { DetailPreview(scenario: .underThree) }
#Preview("Detail · no friends") { DetailPreview(scenario: .noFriends) }
#Preview("Detail · AX5") { DetailPreview().environment(\.dynamicTypeSize, .accessibility5) }
#Preview("Detail · Reduce Motion") { DetailPreview().environment(\.wbReduceMotion, true) }
#endif
