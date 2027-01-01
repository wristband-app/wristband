//
//  SearchFixtures.swift
//  wristband
//
//  Daniel Caesar and his five August 2026 dates, with the same cities, venues, coordinates and dates as `supabase/seed.sql`
//  (event ids here are made up; the seed keys its rows by `seed-dc-01..05`)
//  (the seed has no users, so the score and friends exist only here). For previews and tests.
//

#if DEBUG
import Foundation

enum SearchFixtures {

    static let danielCaesarID = UUID(uuidString: "dc000000-0000-4000-8000-000000000001")!
    private static let maya = FriendRef(id: UUID(uuidString: "aa000000-0000-4000-8000-000000000001")!, displayName: "Maya Chen", username: "maya")
    private static let dev = FriendRef(id: UUID(uuidString: "aa000000-0000-4000-8000-000000000002")!, displayName: "Dev Patel", username: "dev")

    static let danielCaesar = ArtistRef(id: danielCaesarID, name: "Daniel Caesar", onTour: false, isFollowing: false)

    static let danielCaesarShows: [ArtistShow] = [
        show(1, "Toronto", "ON", "Scotiabank Arena", 43.6435, -79.3791, "2026-08-03", "2026-08-04T00:00:00Z"),
        show(2, "Edmonton", "AB", "Rogers Place", 53.5469, -113.4979, "2026-08-13", "2026-08-14T02:00:00Z",
             score: 9, friends: [maya, dev], friendCount: 2, distance: 1_200),
        show(3, "Calgary", "AB", "Scotiabank Saddledome", 51.0374, -114.0519, "2026-08-14", "2026-08-15T02:00:00Z", distance: 280_000),
        show(4, "Vancouver", "BC", "Rogers Arena", 49.2778, -123.1089, "2026-08-16", "2026-08-17T03:00:00Z",
             friends: [dev], friendCount: 1),
        show(5, "Vancouver", "BC", "Rogers Arena", 49.2778, -123.1089, "2026-08-17", "2026-08-18T03:00:00Z"),
    ]

    /// The same dates with every distance beyond Near me's 300 km.
    static let danielCaesarShowsFarAway: [ArtistShow] = danielCaesarShows.enumerated().map { index, show in
        var far = show
        far.distanceMeters = 1_000_000 + Double(index) * 1_000
        return far
    }

    static let suggestedArtists: [SuggestedArtist] = [
        SuggestedArtist(artist: ArtistRef(id: danielCaesarID, name: "Daniel Caesar", onTour: true), reason: .onTour),
        SuggestedArtist(artist: ArtistRef(id: UUID(uuidString: "dc000000-0000-4000-8000-000000000002")!, name: "Dijon"),
                        reason: .friendLoves(friend: maya)),
        SuggestedArtist(artist: ArtistRef(id: UUID(uuidString: "dc000000-0000-4000-8000-000000000004")!, name: "Giveon", onTour: true),
                        reason: .onTour),
        SuggestedArtist(artist: ArtistRef(id: UUID(uuidString: "dc000000-0000-4000-8000-000000000003")!, name: "Charlotte Day Wilson"),
                        reason: .nearYou),
    ]

    static let recents = ["daniel caesar", "Folk Fest", "Rogers Place"]

    /// A map-search recents store on its own suite, seeded with `recents` (or empty).
    @MainActor
    static func previewRecents(seeded: Bool = true) -> RecentSearchesStore {
        let defaults = UserDefaults(suiteName: "preview.mapRecents") ?? .standard
        defaults.removeObject(forKey: RecentSearchesStore.mapDefaultsKey)
        let store = RecentSearchesStore(defaults: defaults, key: RecentSearchesStore.mapDefaultsKey)
        if seeded { recents.reversed().forEach(store.add) }
        return store
    }

    /// A search view model on canned data with no debounce, in the state a preview asks for.
    @MainActor
    static func previewSearch(
        focused: Bool = false, query: String = "", scope: SearchScope = .artists, expanded: Bool = false,
        repository: any SearchRepository = PreviewSearchRepository(), recents seeded: Bool = true
    ) -> SearchViewModel {
        let search = SearchViewModel(repository: repository, recents: previewRecents(seeded: seeded), debounce: .zero)
        if focused { search.isFieldFocused = true }
        search.scope = scope
        search.query = query
        if expanded { search.submit() }
        return search
    }

    /// Explore on the canned events, with the search on canned data: no debounce and seeded recents.
    @MainActor
    static func explore(searchRepository: any SearchRepository = PreviewSearchRepository()) -> ExploreViewModel {
        ExploreViewModel(
            repository: PreviewExploreRepository(), geocode: { _ in nil }, makeLocationSession: { nil },
            now: { ExploreFixtures.reference }, userLocation: { nil }, locationAccess: { .allowed },
            searchRepository: searchRepository, recentSearches: previewRecents(), searchDebounce: .zero
        )
    }

    /// Typing "dan". The view focuses the field (`focusesSearchOnAppear`); a test sets `search.isFieldFocused` itself.
    @MainActor
    static func exploreTyping() -> ExploreViewModel {
        let viewModel = explore()
        viewModel.search.query = "dan"
        return viewModel
    }

    /// Results for Daniel Caesar with the camera on Edmonton, as V7SearchResults shows them. `settle` picks and waits.
    @MainActor
    static func exploreResults(
        searchRepository: any SearchRepository = PreviewSearchRepository(),
        configure: @escaping @MainActor (ArtistResultsViewModel) -> Void = { _ in }
    ) -> (ExploreViewModel, settle: @MainActor () async -> Void) {
        let viewModel = explore(searchRepository: searchRepository)
        let settle: @MainActor () async -> Void = {
            viewModel.mapWidth = 393
            viewModel.cameraDidChange(to: ExploreViewModel.edmontonRegion)
            viewModel.search.pickArtist(danielCaesar)
            await viewModel.resultsTask?.value
            if let results = viewModel.search.artistResults { configure(results) }
        }
        return (viewModel, settle)
    }

    /// Typeahead hits for "dan", in the reference's order.
    static let hits: [SearchHit] = [
        SearchHit(id: "artist:\(danielCaesarID.uuidString.lowercased())", kind: .artist, entityID: danielCaesarID,
                  title: "Daniel Caesar", meta: "Artist · On tour", artistID: danielCaesarID, onTour: true),
        SearchHit(id: "artist:dc000000-0000-4000-8000-000000000005", kind: .artist,
                  entityID: UUID(uuidString: "dc000000-0000-4000-8000-000000000005"), title: "Danny Brown", meta: "Artist",
                  artistID: UUID(uuidString: "dc000000-0000-4000-8000-000000000005")),
        showHit(danielCaesarShows[2], city: "Calgary"),
        showHit(danielCaesarShows[1], city: "Edmonton"),
        SearchHit(id: "venue:danforth music hall|toronto", kind: .venue, title: "Danforth Music Hall", meta: "Venue · Toronto",
                  city: "Toronto", latitude: 43.6765, longitude: -79.3571),
    ]

    private static func showHit(_ show: ArtistShow, city: String) -> SearchHit {
        SearchHit(id: "show:\(show.id.uuidString.lowercased())", kind: .show, entityID: show.id,
                  title: "Daniel Caesar · \(city)", meta: "\(show.venueName) · Past show", artistID: danielCaesarID,
                  startsAt: show.startsAt, day: show.day, isPast: true, venueName: show.venueName, city: city,
                  latitude: show.latitude, longitude: show.longitude, myScore: show.myScore)
    }

    private static func show(
        _ number: Int, _ city: String, _ region: String, _ venue: String, _ latitude: Double, _ longitude: Double,
        _ day: String, _ start: String, score: Int? = nil, friends: [FriendRef] = [], friendCount: Int = 0, distance: Double? = nil
    ) -> ArtistShow {
        ArtistShow(
            id: UUID(uuidString: "dc100000-0000-4000-8000-00000000000\(number)")!,
            name: "Daniel Caesar", venueName: venue, city: city, region: region, country: "CA", tourName: "Son of Spergy Tour",
            startsAt: ISO8601DateFormatter().date(from: start) ?? .distantPast,
            day: ShowDay(isoDate: day) ?? ShowDay(isoDate: "2026-08-01")!, isPast: true,
            latitude: latitude, longitude: longitude, distanceMeters: distance, myScore: score,
            myWristbandID: score == nil ? nil : UUID(uuidString: "dc200000-0000-4000-8000-000000000001"),
            friendsThere: friends, friendsThereCount: friendCount
        )
    }
}

/// Canned dates for one artist, with distances far from anyone (the Near me empty state); everything else is canned too.
struct FixedShowsSearchRepository: SearchRepository {
    func similarShows(_ query: SimilarShowsQuery) async throws -> [SimilarShow] { [] }
    func artistGenres(artistID: UUID) async throws -> [String] { [] }
    let shows: [ArtistShow]
    private let base = PreviewSearchRepository()
    func suggest(_ query: SearchSuggestQuery) async throws -> [SearchHit] { try await base.suggest(query) }
    func suggestedArtists(limit: Int, nearLatitude: Double?, nearLongitude: Double?) async throws -> [SuggestedArtist] {
        try await base.suggestedArtists(limit: limit, nearLatitude: nearLatitude, nearLongitude: nearLongitude)
    }
    func artistPhoto(id: UUID) async throws -> ArtistPhoto? { nil }
    func artist(leading text: String) async throws -> ArtistRef? { nil }
    func artistShows(_ query: ArtistShowsQuery) async throws -> [ArtistShow] { shows }
    func setFollowing(_ following: Bool, artistID: UUID) async throws -> Bool { following }
    func event(id: UUID) async throws -> Event { try await base.event(id: id) }
}

/// Never answers, for the loading states.
struct HangingSearchRepository: SearchRepository {
    func similarShows(_ query: SimilarShowsQuery) async throws -> [SimilarShow] { [] }
    func artistGenres(artistID: UUID) async throws -> [String] { try await hang() }
    func suggest(_ query: SearchSuggestQuery) async throws -> [SearchHit] { try await hang() }
    func suggestedArtists(limit: Int, nearLatitude: Double?, nearLongitude: Double?) async throws -> [SuggestedArtist] { try await hang() }
    func artistPhoto(id: UUID) async throws -> ArtistPhoto? { nil }
    func artist(leading text: String) async throws -> ArtistRef? { nil }
    func artistShows(_ query: ArtistShowsQuery) async throws -> [ArtistShow] { try await hang() }
    func setFollowing(_ following: Bool, artistID: UUID) async throws -> Bool { try await hang() }
    func event(id: UUID) async throws -> Event { try await hang() }
    private func hang<T>() async throws -> T {
        try await Task.sleep(for: .seconds(3600))
        throw CancellationError()
    }
}

/// Always throws, for the error states (and the hosted database before the search migrations are pushed).
struct FailingSearchRepository: SearchRepository {
    func similarShows(_ query: SimilarShowsQuery) async throws -> [SimilarShow] { [] }
    func artistGenres(artistID: UUID) async throws -> [String] { throw Failure() }
    struct Failure: Error {}
    func suggest(_ query: SearchSuggestQuery) async throws -> [SearchHit] { throw Failure() }
    func suggestedArtists(limit: Int, nearLatitude: Double?, nearLongitude: Double?) async throws -> [SuggestedArtist] { throw Failure() }
    func artistPhoto(id: UUID) async throws -> ArtistPhoto? { nil }
    func artist(leading text: String) async throws -> ArtistRef? { throw Failure() }
    func artistShows(_ query: ArtistShowsQuery) async throws -> [ArtistShow] { throw Failure() }
    func setFollowing(_ following: Bool, artistID: UUID) async throws -> Bool { throw Failure() }
    func event(id: UUID) async throws -> Event { throw Failure() }
}
#endif
