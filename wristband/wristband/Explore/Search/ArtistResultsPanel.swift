//
//  ArtistResultsPanel.swift
//  wristband
//
//  What the Explore panel shows in artist results (V7SearchResults): the header (artist, Follow, When / Near me / Year
//  filters, the count and sort) at the top of the scrolling list, and the list of dates under it with its loading,
//  error and empty states.
//

import SwiftUI

// MARK: - ArtistResultsHeader

struct ArtistResultsHeader: View {

    @Bindable var results: ArtistResultsViewModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showingCredit = false
    /// The segments have no padding of their own, so the control is given room for "All / Upcoming 0 / Past 5".
    @ScaledMetric(relativeTo: .body) private var segmentedWidth: CGFloat = 264

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let photo = results.photo {
                AsyncImage(url: photo.url) { phase in
                    if case .failure = phase, let alternate = photo.alternate {
                        AsyncImage(url: alternate) { fallback in
                            portrait(fallback, credit: photo.credit)
                        }
                    } else {
                        portrait(phase, credit: photo.credit)
                    }
                }
            } else {
                artistRow
            }
            if let genres = results.genreSummary {
                Text(genres)
                    .wbType(.profileHandle)
                    .foregroundStyle(Color.wbSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.xs)
                    .accessibilityLabel("Genres: \(genres)")
            }
            if results.loadState == .loaded {
                filters
                countRow
            }
        }
        .task(id: results.artist.id) { await results.loadPhoto() }
        .sheet(isPresented: $showingCredit) {
            if let page = results.photo?.credit?.pageURL { SafariView(url: page) }
        }
    }

    @ViewBuilder
    private func portrait(_ phase: AsyncImagePhase, credit: PhotoCredit?) -> some View {
        if phase.error == nil {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                // Keeps the words clear of the button pinned to the corner below.
                followButton.hidden()
                Spacer(minLength: Spacing.xs)
                Text(results.artist.name).wbType(.largeTitle).accessibilityAddTraits(.isHeader)
                Text(results.headerMeta).wbType(.profileHandle)
                if let seen = results.seenText { Text(seen).wbType(.groupTitle) }
                if let credit {
                    let caption = Text(credit.captionText).underline(credit.pageURL != nil).wbType(.finePrint)
                        .accessibilityLabel(credit.accessibilityLabel)
                    if credit.pageURL != nil {
                        Button { showingCredit = true } label: {
                            caption.frame(minHeight: Spacing.touchTarget)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens the photo source")
                    } else {
                        caption
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(Color.wbPaper)
            .multilineTextAlignment(.leading)
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, minHeight: ArtistHeaderStyle.height, alignment: .bottomLeading)
            .overlay(alignment: .topTrailing) { followButton.padding(Spacing.md) }
            .background(dynamicTypeSize.isAccessibilitySize ? ArtistHeaderStyle.fullScrim : ArtistHeaderStyle.scrim)
            .background(alignment: .top) {
                // Until the photo lands, the artist's pattern holds the banner so nothing jumps.
                Group {
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        artistPattern(scale: 2.4)
                    }
                }
                .accessibilityHidden(true)
            }
            .clipShape(.rect(cornerRadius: Radius.sheet, style: .continuous))
            .padding(.horizontal, Spacing.lg)
        } else {
            artistRow
        }
    }

    @ViewBuilder
    private var artistRow: some View {
        let isAccessibility = dynamicTypeSize.isAccessibilitySize
        let identity = HStack(spacing: Spacing.sm) {
            artistPattern(scale: 1)
                .frame(width: ArtistHeaderStyle.avatarDiameter, height: ArtistHeaderStyle.avatarDiameter)
                .clipShape(.circle)
            VStack(alignment: .leading, spacing: 0) {
                Text(results.artist.name)
                    .wbType(.profileName)
                    .foregroundStyle(Color.wbInk)
                    .lineLimit(isAccessibility ? nil : 2)
                    .accessibilityAddTraits(.isHeader)
                Text(results.headerMeta)
                    .wbType(.profileHandle)
                    .foregroundStyle(Color.wbSecondary)
                    .lineLimit(isAccessibility ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                if let seen = results.seenText {
                    Text(seen).wbType(.controlLabel).foregroundStyle(Color.wbInk)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // At accessibility sizes Follow goes under the name so the text gets the full width.
        if isAccessibility {
            VStack(alignment: .leading, spacing: Spacing.sm) { identity; followButton }
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.xxs)
        } else {
            HStack(spacing: Spacing.sm) { identity; followButton }
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.xxs)
        }
    }

    private func artistPattern(scale: CGFloat) -> some View {
        let style = BandStyle(seed: results.artist.name)
        return BandPattern(pattern: style.pattern, scale: scale).background(style.color)
    }

    private var followButton: some View {
        Button(results.isFollowing ? "Following" : "Follow") { results.toggleFollow() }
            .buttonStyle(WBPillButtonStyle(results.isFollowing ? .fill : .ink))
            .fixedSize()
            .accessibilityLabel("\(results.isFollowing ? "Following" : "Follow") \(results.artist.name)")
            .accessibilityHint(results.isFollowing ? "Double tap to unfollow" : "")
    }

    private var filters: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // The stacked segments are wider than any phone, so the control gets its own row.
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    segmented.padding(.horizontal, Spacing.lg)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Spacing.xs) { nearMeChip; yearMenu }.padding(.horizontal, Spacing.lg)
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.xs) {
                        segmented.frame(width: segmentedWidth)
                        nearMeChip
                        yearMenu
                    }
                    .padding(.horizontal, Spacing.lg)
                }
            }
        }
        .padding(.top, Spacing.md)
        .sensoryFeedback(Haptics.selection(), trigger: results.period)
        .sensoryFeedback(Haptics.selection(), trigger: results.nearMe)
        .sensoryFeedback(Haptics.selection(), trigger: results.year)
    }

    private var segmented: some View {
        WBSegmentedControl(
            selection: $results.period, options: ShowPeriod.allCases, title: results.segmentTitle, accessibilityLabel: "When"
        )
    }

    @ViewBuilder
    private var nearMeChip: some View {
        if results.hasAnchor {
            Button { results.nearMe.toggle() } label: {
                ExploreChipLabel(title: "Near me", systemImage: "location.north.fill", showsChevron: false, isSelected: results.nearMe)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(results.nearMe ? .isSelected : [])
            .accessibilityHint("Dates within 300 km")
        }
    }

    private var yearMenu: some View {
        Menu {
            Picker("Year", selection: Binding(get: { results.year }, set: { results.selectYear($0) })) {
                ForEach(results.yearOptions, id: \.self) { option in
                    Text(option.map(String.init) ?? "All years").tag(option)
                }
            }
        } label: {
            ExploreChipLabel(title: results.yearTitle, systemImage: nil, showsChevron: true, isSelected: false)
        }
        .accessibilityLabel("Year")
        .accessibilityValue(results.yearTitle)
    }

    private var countRow: some View {
        HStack {
            Text(results.countLabel).wbType(.controlLabel).foregroundStyle(Color.wbSecondary)
            Spacer(minLength: Spacing.xs)
            sortMenu
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.xs)
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort", selection: $results.sort) {
                ForEach(ShowSort.allCases, id: \.self) { option in
                    if option == .closest && !results.hasAnchor {
                        VStack {
                            Text(option.title)
                            Text("Needs your location or home city")
                        }
                        .disabled(true)
                    } else {
                        Text(option.title)
                    }
                }
            }
        } label: {
            HStack(spacing: Spacing.xxs) {
                Text(results.sort.title)
                Image(systemName: "chevron.down").accessibilityHidden(true)
            }
            .wbType(.exploreSort)
            .foregroundStyle(Color.wbInkMuted)
            .frame(minHeight: Spacing.touchTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Sort")
        .accessibilityValue(results.sort.title)
    }
}

// MARK: - ArtistResultsList

struct ArtistResultsList: View {

    let results: ArtistResultsViewModel
    let isScrollDisabled: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride
    private static let bodyMaxWidth: CGFloat = 280

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                ArtistResultsHeader(results: results)
                LazyVStack(spacing: 0) {
                    content
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, Spacing.md)
            }
            .task(id: ObjectIdentifier(results)) { await results.loadHome() }
            .task(id: ObjectIdentifier(results)) { await results.loadGenres() }
            .task(id: ObjectIdentifier(results)) { await results.loadRecommendations() }
            .scrollDisabled(isScrollDisabled)
            .scrollDismissesKeyboard(.immediately)
            .onChange(of: results.scrollTarget) { _, target in
                guard let target else { return }
                withAnimation(Motion.resolved(Motion.standard, reduceMotion: systemReduceMotion || reduceMotionOverride)) { proxy.scrollTo(target, anchor: .top) }
                results.scrollTarget = nil
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch results.loadState {
        case .idle, .loading:
            ForEach(0..<3, id: \.self) { _ in ArtistShowRowSkeleton() }
        case .failed:
            VStack(spacing: Spacing.sm) {
                Text("Couldn't load dates").wbType(.groupTitle).foregroundStyle(Color.wbInk)
                Button("Try again") { results.retry() }.buttonStyle(.wbPill)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.xxl)
        case .loaded:
            if let empty = results.emptyState {
                emptyBlock(empty)
            } else {
                ForEach(results.sections) { section in
                    sectionTitle(section.area.title(home: results.home))
                    ForEach(section.shows) { show in
                        ArtistShowRow(
                            show: show, artistName: results.artist.name, isOpening: results.openingShowID == show.id,
                            onOpen: { results.open(show, log: false) }, onLog: { results.open(show, log: true) }
                        )
                        .id(show.id)
                    }
                }
            }
            recommendations
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .wbType(.groupTitle)
            .foregroundStyle(Color.wbInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, Spacing.lg)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var recommendations: some View {
        if !results.recommendations.isEmpty {
            sectionTitle("You might also like")
            ForEach(results.recommendations) { show in
                Button {
                    results.openRecommendation(show)
                } label: {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(show.artistName).wbType(.headline).foregroundStyle(Color.wbInk)
                        Text("\(show.day.shortText()), \(String(show.day.year)) · \(show.venue)")
                            .wbType(.profileHandle)
                        Text("Also plays \(show.sharedGenre)").wbType(.caption)
                    }
                    .foregroundStyle(Color.wbSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Spacing.sm)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens show details")
                .disabled(results.openingShowID != nil)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.wbHairline).frame(height: 1) }
            }
        }
    }

    private func emptyBlock(_ empty: ArtistResultsEmpty) -> some View {
        let copy: (title: String, body: String) = switch empty {
        case .noUpcoming: ("No upcoming dates yet", "Follow \(results.artist.name) to keep their new dates close.")
        case .nothingNear: ("Nothing near you", "Turn off Near me to see every date.")
        case .noneInYear: ("Nothing in \(results.yearTitle)", "Pick another year to see more dates.")
        case .nothingNearInYear: ("Nothing near you in \(results.yearTitle)", "Turn off Near me or pick another year.")
        case .noPast: ("No past dates", "Shows they've played will appear here.")
        }
        return VStack(spacing: Spacing.xxs) {
            Text(copy.title).wbType(.groupTitle).foregroundStyle(Color.wbInk)
            Text(copy.body).wbType(.profileHandle).foregroundStyle(Color.wbSecondary).frame(maxWidth: Self.bodyMaxWidth)
            if empty == .noUpcoming {
                Button { results.toggleFollow() } label: {
                    Label(results.isFollowing ? "Following" : "Notify me", systemImage: "bell")
                }
                .buttonStyle(WBPillButtonStyle(.ink))
                .padding(.top, Spacing.sm)
                .disabled(results.isFollowing)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.md)
    }
}

#if DEBUG
@MainActor
private func previewResults(repository: (any SearchRepository)? = nil) -> ArtistResultsViewModel {
    ArtistResultsViewModel(
        artist: SearchFixtures.danielCaesar, repository: repository ?? PreviewSearchRepository(),
        locateHome: { HomePlace(city: "Edmonton", countryCode: "CA") }, now: { ExploreFixtures.reference }
    )
}

private struct ResultsPanelPreview: View {
    @State var results: ArtistResultsViewModel
    let configure: (ArtistResultsViewModel) -> Void
    var body: some View {
        VStack(spacing: 0) {
            ArtistResultsList(results: results, isScrollDisabled: false)
        }
        .background(Color.wbPaper)
        .task {
            await results.load()
            configure(results)
        }
    }
}

#Preview("Results · reference") { ResultsPanelPreview(results: previewResults(), configure: { _ in }) }
#Preview("Results · Upcoming empty") { ResultsPanelPreview(results: previewResults(), configure: { $0.period = .upcoming }) }
#Preview("Results · Near me empty") {
    ResultsPanelPreview(
        results: previewResults(repository: FixedShowsSearchRepository(shows: SearchFixtures.danielCaesarShowsFarAway)),
        configure: { $0.nearMe = true }
    )
}
#Preview("Results · loading") { ResultsPanelPreview(results: previewResults(repository: HangingSearchRepository()), configure: { _ in }) }
#Preview("Results · failed") { ResultsPanelPreview(results: previewResults(repository: FailingSearchRepository()), configure: { _ in }) }
#Preview("Results · long name AX5") {
    ResultsPanelPreview(results: ArtistResultsViewModel(
        artist: ArtistRef(id: UUID(), name: "The Last Shadow Puppets and Friends"),
        repository: PreviewSearchRepository()
    ), configure: { _ in }).environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Genres and recommendations · AX5") {
    ResultsPanelPreview(results: previewResults(), configure: { $0.period = .upcoming }).environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("Results · AX3") {
    ResultsPanelPreview(results: previewResults(), configure: { _ in }).environment(\.dynamicTypeSize, .accessibility3)
}
#endif
