//
//  ArtistResultsViewModel.swift
//  wristband
//
//  State behind an artist's results (F-SEARCH slice 4, issue #180). One `artist_shows` fetch per artist; the
//  period, Near me, year and sort filters run on that array, so the counts, rows and pins always agree and a
//  filter never refetches. The exception is an artist with more dated days than the RPC's 500-row cap: then
//  "All years" goes away and each year is fetched on its own (cached, stale answers dropped). Following is
//  optimistic and rolls back with a toast; opening a show fetches the full event and publishes it for the push.
//  `ExploreViewModel` owns the camera and the pins; it reads `mappedShows` and listens to `onShowsChange`.
//

import CoreLocation
import Foundation
import Observation
import OSLog

struct ArtistPhoto: Equatable, Sendable {
    let url: URL
    let alternate: URL?
    let credit: PhotoCredit?
}

@MainActor @Observable
final class ArtistResultsViewModel {

    let artist: ArtistRef
    private(set) var photo: ArtistPhoto?

    func loadPhoto() async {
        guard photo == nil else { return }
        photo = try? await repository.artistPhoto(id: artist.id)
    }

    private(set) var genreSummary: String?
    private(set) var home: HomePlace?
    private(set) var recommendations: [SimilarShow] = []
    private(set) var isFollowing: Bool
    private(set) var loadState: LoadState = .idle
    /// The rows the filters read: deduplicated, in server order. For a capped artist, one year's rows.
    private(set) var shows: [ArtistShow] = []
    private(set) var isTruncated = false
    /// Every year with dates, newest first.
    private(set) var years: [Int] = []
    private(set) var year: Int?
    /// Stored, so the map and the list read the same array. `refilter()` rewrites it and calls `onShowsChange`.
    private(set) var visibleShows: [ArtistShow] = []

    var period: ShowPeriod = .all { didSet { refilter() } }
    var nearMe = false { didSet { refilter() } }
    var sort: ShowSort = .newest { didSet { refilter() } }

    /// The list scrolls to this show; set by a stacked cluster tap.
    var scrollTarget: UUID?
    private(set) var openingShowID: UUID?
    /// Bound to Explore's push destination.
    var pushedEvent: Event?
    private(set) var logOnOpen = false

    var onShowsChange: (() -> Void)?
    /// Explore's load-then-fit path; Try again goes through it so a successful retry fits the camera.
    var onRetry: (() -> Void)?
    var onToast: ((WBToastContent) -> Void)?

    private(set) var loadTask: Task<Void, Never>?
    private(set) var yearTask: Task<Void, Never>?
    private(set) var followTask: Task<Void, Never>?
    private(set) var openTask: Task<Void, Never>?
    private(set) var reloadTask: Task<Void, Never>?

    private let repository: any SearchRepository
    private let nearPoint: () -> CLLocationCoordinate2D?
    private let locateHome: () async -> HomePlace?
    private let now: () -> Date
    private let calendar: Calendar
    private var yearCache: [Int: [ArtistShow]] = [:]
    private var yearGeneration = 0
    private var isFollowWriteInFlight = false

    init(
        artist: ArtistRef, repository: any SearchRepository,
        nearPoint: @escaping () -> CLLocationCoordinate2D? = { nil }, locateHome: @escaping () async -> HomePlace? = { nil },
        now: @escaping () -> Date = { Date() }, calendar: Calendar = .current
    ) {
        self.artist = artist
        self.repository = repository
        self.nearPoint = nearPoint
        self.locateHome = locateHome
        self.now = now
        self.calendar = calendar
        isFollowing = artist.isFollowing
    }

    func cancelTasks() {
        [loadTask, yearTask, followTask, openTask, reloadTask].forEach { $0?.cancel() }
    }

    // MARK: Derived

    private var filter: ArtistShowFilter { ArtistShowFilter(year: year, period: period, nearMe: nearMe, sort: sort) }
    var counts: (all: Int, upcoming: Int, past: Int) { ArtistResults.counts(shows, year: year, nearMe: nearMe) }
    var hasAnchor: Bool { ArtistResults.hasAnchor(shows) }
    var sections: [ArtistShowSection] { ArtistResults.sections(visibleShows, home: home) }
    var mappedShows: [ArtistShow] { visibleShows.filter { $0.latitude != nil && $0.longitude != nil } }
    var onTour: Bool { artist.onTour || shows.contains { !$0.isPast } }
    /// nil is "All years", which a capped artist doesn't offer.
    var yearOptions: [Int?] { (isTruncated ? [] : [nil]) + years.map { Optional($0) } }
    var yearTitle: String { year.map(String.init) ?? "All years" }

    func segmentTitle(_ period: ShowPeriod) -> String {
        let counts = counts
        switch period {
        case .all: return "All"
        case .upcoming: return "Upcoming \(counts.upcoming)"
        case .past: return "Past \(counts.past)"
        }
    }

    /// "Artist · 5 shows in 2026 · not touring".
    var headerMeta: String {
        // Until the dates are in there is no count to claim.
        guard loadState == .loaded else { return onTour ? "Artist · on tour" : "Artist" }
        let count = ArtistResults.scoped(shows, year: year, nearMe: false).count
        var parts = ["Artist", "\(count) \(count == 1 ? "show" : "shows")" + (year.map { " in \($0)" } ?? "")]
        parts.append(onTour ? "on tour" : "not touring")
        return parts.joined(separator: " · ")
    }

    /// "You've seen them twice". Nil when you haven't.
    var seenText: String? {
        switch shows.count(where: \.isLogged) {
        case 0: nil
        case 1: "You've seen them once"
        case 2: "You've seen them twice"
        case let count: "You've seen them \(count) times"
        }
    }

    /// "5 SHOWS", "1 SHOW", "2 SHOWS NEAR YOU".
    var countLabel: String {
        let count = visibleShows.count
        return "\(count) \(count == 1 ? "SHOW" : "SHOWS")" + (nearMe ? " NEAR YOU" : "")
    }

    var emptyState: ArtistResultsEmpty? {
        guard loadState == .loaded, visibleShows.isEmpty else { return nil }
        // Say what is actually in the way: Near me, the year, or both together, before claiming the artist has nothing.
        func hasRows(_ relax: (inout ArtistShowFilter) -> Void) -> Bool {
            var relaxed = filter
            relax(&relaxed)
            return !ArtistResults.apply(shows, relaxed).isEmpty
        }
        if nearMe, hasRows({ $0.nearMe = false }) { return .nothingNear }
        if year != nil, hasRows({ $0.year = nil }) { return .noneInYear }
        if nearMe, year != nil, hasRows({ $0.nearMe = false; $0.year = nil }) { return .nothingNearInYear }
        if period == .upcoming || shows.isEmpty { return .noUpcoming }
        if period == .past { return .noPast }
        return nearMe ? .nothingNear : nil
    }

    func show(id: UUID) -> ArtistShow? { shows.first { $0.id == id } }

    // MARK: Loading

    private func query(year: Int?) -> ArtistShowsQuery {
        let point = nearPoint()
        return ArtistShowsQuery(
            artistID: artist.id, year: year, period: .all, nearMe: false, sort: .newest,
            nearLatitude: point?.latitude, nearLongitude: point?.longitude
        )
    }

    func loadRecommendations() async {
        let point = nearPoint()
        let query = SimilarShowsQuery(artist: artist.id, near_lng: (point?.longitude).map(coarseDegrees), near_lat: (point?.latitude).map(coarseDegrees))
        let matches = try? await repository.similarShows(query)
        guard !Task.isCancelled else { return }
        recommendations = matches ?? []
    }

    func loadHome() async {
        guard home == nil else { return }
        home = await locateHome()
    }

    func loadGenres() async {
        guard genreSummary == nil,
              let genres = try? await repository.artistGenres(artistID: artist.id),
              !Task.isCancelled else { return }
        let labels = genres.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if !labels.isEmpty {
            genreSummary = labels.prefix(3).joined(separator: " · ")
        }
    }

    /// The first load, for the view model's owner to await. Shows the skeleton until the rows land.
    func load() async {
        loadState = .loading
        do {
            let fetched = try await repository.artistShows(query(year: nil))
            guard !Task.isCancelled else { return loadState = .idle }
            isTruncated = fetched.count >= ArtistResults.rowCap
            let rows = ArtistResults.deduplicated(fetched)
            years = ArtistResults.years(rows)
            year = ArtistResults.defaultYear(
                years: years, currentYear: calendar.component(.year, from: now()), isTruncated: isTruncated
            )
            if let year, isTruncated {
                yearCache[year] = rows.filter { $0.day.year == year }
                shows = yearCache[year] ?? []
            } else {
                shows = rows
            }
            loadState = .loaded
            refilter()
        } catch {
            fail(error)
        }
    }

    private func fail(_ error: Error) {
        // A cancelled load (Cancel, or another artist) isn't a failure and may load again.
        if Task.isCancelled || error is CancellationError {
            loadState = .idle
        } else {
            loadState = .failed
            exploreLogger.error("Artist shows failed: \(error)")
            refilter()
        }
    }

    /// What Try again loads: the failed year for a capped artist, else the whole first load. Awaitable, so Explore can fit after it.
    func retryLoad() async {
        if isTruncated, let year {
            yearCache[year] = nil
            selectYear(year, force: true)
            await yearTask?.value
        } else {
            await load()
        }
    }

    func retry() {
        guard let onRetry else {
            loadTask?.cancel()
            loadTask = Task { await retryLoad() }
            return
        }
        onRetry()
    }

    /// A quiet refresh after returning from an opened show: rows and filters stay, no skeleton. A failure keeps the old rows.
    func reload() {
        guard loadState == .loaded else { return }
        reloadTask?.cancel()
        let reloadedYear = isTruncated ? year : nil
        reloadTask = Task {
            do {
                let fetched = ArtistResults.deduplicated(try await repository.artistShows(query(year: reloadedYear)))
                guard !Task.isCancelled else { return }
                if let reloadedYear { yearCache[reloadedYear] = fetched } else { years = ArtistResults.years(fetched) }
                guard !isTruncated || year == reloadedYear else { return }
                shows = fetched
                refilter()
            } catch {
                if !Task.isCancelled { exploreLogger.error("Artist shows reload failed: \(error)") }
            }
        }
    }

    func selectYear(_ newYear: Int?) { selectYear(newYear, force: false) }

    private func selectYear(_ newYear: Int?, force: Bool) {
        guard newYear != year || force else { return }
        reloadTask?.cancel()
        year = newYear
        guard isTruncated, let newYear else { return refilter() }
        yearGeneration += 1
        if let cached = yearCache[newYear] {
            yearTask?.cancel()
            shows = cached
            loadState = .loaded
            return refilter()
        }
        let generation = yearGeneration
        yearTask?.cancel()
        loadState = .loading
        yearTask = Task {
            do {
                let fetched = ArtistResults.deduplicated(try await repository.artistShows(query(year: newYear)))
                // A newer pick (or a cancel) owns the screen now.
                guard generation == yearGeneration, !Task.isCancelled else { return }
                yearCache[newYear] = fetched
                shows = fetched
                loadState = .loaded
                refilter()
            } catch {
                guard generation == yearGeneration else { return }
                fail(error)
            }
        }
    }

    private func refilter() {
        visibleShows = loadState == .loaded ? ArtistResults.apply(shows, filter) : []
        onShowsChange?()
    }

    // MARK: Actions

    func applyArtistFollow(_ updated: ArtistRef) {
        guard updated.id == artist.id else { return }
        isFollowing = updated.isFollowing
    }

    /// Optimistic: flips at once, rolls back with a toast. A tap while a write is in flight is ignored.
    func toggleFollow() {
        guard !isFollowWriteInFlight else { return }
        isFollowWriteInFlight = true
        let target = !isFollowing
        isFollowing = target
        followTask = Task {
            defer { isFollowWriteInFlight = false }
            do {
                isFollowing = try await repository.setFollowing(target, artistID: artist.id)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                isFollowing = !target
                onToast?(WBToastContent(
                    message: "We couldn't \(target ? "follow" : "unfollow") \(artist.name). Please try again.", variant: .error
                ))
                exploreLogger.error("Could not set the follow: \(error)")
            }
        }
    }

    /// Fetches the whole event, then publishes it for the push. Ignored while another open is in flight.
    func open(_ show: ArtistShow, log: Bool) {
        openEvent(id: show.id, log: log)
    }

    func openRecommendation(_ show: SimilarShow) {
        openEvent(id: show.id, log: false)
    }

    private func openEvent(id: UUID, log: Bool) {
        guard openingShowID == nil else { return }
        openingShowID = id
        openTask = Task {
            do {
                let event = try await repository.event(id: id)
                guard !Task.isCancelled else { return openingShowID = nil }
                logOnOpen = log
                pushedEvent = event
            } catch {
                if !Task.isCancelled {
                    onToast?(WBToastContent(message: "We couldn't open this show. Please try again.", variant: .error))
                    exploreLogger.error("Could not open the show: \(error)")
                }
            }
            openingShowID = nil
        }
    }

    /// Scrolls the list to the newest of these shows.
    func reveal(_ ids: [UUID]) {
        scrollTarget = ids.compactMap { show(id: $0) }.max { $0.day < $1.day }?.id
    }
}
