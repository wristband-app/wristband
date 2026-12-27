//
//  ArtistsStepView.swift
//  wristband
//
//  Favourite artists (design/v8/Artists.dc.html).
//

import SwiftUI

struct ArtistsStepView: View {

    private static let searchTopGap: CGFloat = 18
    private static let gridTopGap: CGFloat = 14
    private static let gridRowGap: CGFloat = 16
    private static let gridColumnGap: CGFloat = 10
    private static let ringBleed: CGFloat = 8        // room for the 6px selection ring
    private static let contentTopPadding: CGFloat = 12
    private static let contentBottomPadding: CGFloat = 34

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: ArtistsStepViewModel
    @State private var showingGenres = false
    private let genreStore: (any GenrePreferenceStore)?
    private let onBack: () -> Void
    private let onDone: () -> Void

    init(userID: UUID?, onBack: @escaping () -> Void, onDone: @escaping () -> Void) {
        genreStore = userID.map { SupabaseGenrePreferenceStore(userID: $0) }
        _viewModel = State(initialValue: ArtistsStepViewModel(
            store: SupabaseFavouriteArtistsStore(client: SupabaseClientProvider.shared),
            userID: userID
        ))
        self.onBack = onBack
        self.onDone = onDone
    }

#if DEBUG
    /// Previews: an injected view model keeps them offline.
    init(viewModel: ArtistsStepViewModel, onBack: @escaping () -> Void = {}, onDone: @escaping () -> Void = {}) {
        genreStore = PreviewGenreStore()
        _viewModel = State(initialValue: viewModel)
        self.onBack = onBack
        self.onDone = onDone
    }
#endif

    private var columnCount: Int {
        if dynamicTypeSize >= .accessibility4 { return 1 }
        return dynamicTypeSize.isAccessibilitySize ? 2 : 3
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        VStack(spacing: 0) {
            OnboardingTopBar(current: OnboardingStep.artists.progressPosition, isLocked: viewModel.controlsLocked, onBack: onBack, skipHint: "Skips picking artists", onSkip: onDone)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    OnboardingTitle(title: "Who do you love live?",
                                    subtitle: "We'll find their shows, and the ones you may have been to.")
                    if genreStore != nil {
                        Button {
                            showingGenres = true
                        } label: {
                            Label("Choose music genres", systemImage: "music.note.list")
                                .wbType(.pillLabel)
                                .foregroundStyle(Color.wbInk)
                                .frame(minHeight: Spacing.touchTarget)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.controlsLocked)
                        .accessibilityHint("Optional. Genre choices save separately from artists.")
                    }
                    WBSearchField(text: $viewModel.query, prompt: "Search artists", label: "Search artists")
                        .padding(.top, genreStore == nil ? Self.searchTopGap : Spacing.xs)
                    searchNotes
                    grid
                        .padding(.top, Self.gridTopGap)
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Self.contentTopPadding)
                .padding(.bottom, Spacing.md)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.wbPaper)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .sheet(isPresented: $showingGenres) {
            if let genreStore {
                NavigationStack {
                    GenrePreferencesView(store: genreStore, inSheet: true)
                }
            }
        }
        .task { await viewModel.load() }
        .task(id: viewModel.query) { await viewModel.queryChanged() }
        .onChange(of: viewModel.resultAnnouncement) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
    }

    // MARK: - Pieces

    @ViewBuilder
    private var searchNotes: some View {
        if viewModel.searchFailed {
            Text("Couldn't search shows right now.")
                .wbType(.caption)
                .foregroundStyle(Color.wbSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Spacing.xs)
        }
    }

    private static let skeletonCount = 9

    @ViewBuilder
    private var grid: some View {
        if viewModel.showsSkeleton {
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: Self.gridColumnGap), count: columnCount),
                spacing: Self.gridRowGap
            ) {
                ForEach(0..<Self.skeletonCount, id: \.self) { _ in
                    ArtistDiscSkeleton()
                }
            }
            .padding(.top, Self.ringBleed)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading artists")
        } else if viewModel.showsNoResults {
            Text("No artists match \u{201C}\(viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines))\u{201D}.")
                .wbType(.introBody)
                .foregroundStyle(Color.wbSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, Spacing.xl)
        } else {
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: Self.gridColumnGap), count: columnCount),
                spacing: Self.gridRowGap
            ) {
                ForEach(viewModel.gridItems, id: \.name) { artist in
                    ArtistDiscButton(
                        name: artist.name,
                        isSelected: viewModel.isSelected(artist.name),
                        photoURL: artist.primaryPhotoURL,
                        fallbackPhotoURL: artist.fallbackPhotoURL
                    ) {
                        viewModel.toggle(artist.name)
                    }
                    .disabled(viewModel.controlsLocked)
                }
            }
            .padding(.top, Self.ringBleed)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            if let message = viewModel.saveError {
                Text(message)
                    .wbType(.meta)
                    .foregroundStyle(Color.wbDanger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, Spacing.sm)
                    .accessibilityLabel("Error, \(message)")
                    .accessibilityAddTraits(.updatesFrequently)
            }
            Button(viewModel.ctaTitle) {
                Task { if await viewModel.save() { onDone() } }
            }
            .buttonStyle(.wbInk)
            .disabled(!viewModel.canContinue)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.sm)
        .padding(.bottom, Self.contentBottomPadding)
        .frame(maxWidth: .infinity)
        .background(Color.wbPaper)
    }
}

// MARK: - Previews

#if DEBUG
private struct PreviewStore: FavouriteArtistsStoring {
    var names: [String] = []
    var failsSearch = false
    var failsSave = false
    var stallsSave = false
    func load(userID: UUID) async throws -> [String] { names }
    func save(userID: UUID, add: [String], remove: [String]) async throws {
        if stallsSave { try await Task.sleep(for: .seconds(600)) }
        if failsSave { throw FavouriteArtistsStoreError.notConfigured }
    }
    func searchNames(_ query: String, limit: Int) async throws -> [String] {
        if failsSearch { throw FavouriteArtistsStoreError.notConfigured }
        return ["Crimson Echo", "Crimson Circuit"].filter { $0.localizedCaseInsensitiveContains(query) }
    }
}

private enum PreviewState { case empty, twoPicked, threePicked, searching, noResults, searchError, saving, saveError }

@MainActor
private func previewStep(_ state: PreviewState) -> ArtistsStepView {
    let picked = state == .twoPicked ? ["Night Fever", "Glass Coast"]
        : (state == .threePicked ? ["Night Fever", "Glass Coast", "Afterglow"] : [])
    let viewModel = ArtistsStepViewModel(
        store: PreviewStore(names: picked, failsSearch: state == .searchError,
                            failsSave: state == .saveError, stallsSave: state == .saving),
        userID: UUID(),
        debounce: state == .searching ? .seconds(600) : .zero
    )
    switch state {
    case .searching: viewModel.query = "crim"
    case .noResults: viewModel.query = "zzzz"
    case .searchError: viewModel.query = "crim"
    default: break
    }
    Task {
        await viewModel.load()
        if state == .saving || state == .saveError {
            ["Night Fever", "Glass Coast", "Afterglow"].forEach(viewModel.toggle)
            _ = await viewModel.save()
        }
    }
    return ArtistsStepView(viewModel: viewModel)
}

#Preview("ArtistsStepView — empty") { previewStep(.empty) }
#Preview("ArtistsStepView — 2 picked") { previewStep(.twoPicked) }
#Preview("ArtistsStepView — 3 picked") { previewStep(.threePicked) }
#Preview("ArtistsStepView — searching") { previewStep(.searching) }
#Preview("ArtistsStepView — no results") { previewStep(.noResults) }
#Preview("ArtistsStepView — search error") { previewStep(.searchError) }
#Preview("ArtistsStepView — saving") { previewStep(.saving) }
#Preview("ArtistsStepView — save error") { previewStep(.saveError) }
#Preview("ArtistsStepView — AX5") {
    previewStep(.saveError).environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("ArtistsStepView — Reduce Motion") {
    previewStep(.threePicked).environment(\.wbReduceMotion, true)
}
#endif
