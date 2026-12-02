//
//  ExploreViewModel.swift
//  wristband
//
//  State for the Explore map (issue #154): camera, selection, pins, and the debounced,
//  cancellable, 60 s cached refetch of `explore_events` for the visible region.
//

import CoreLocation
import MapKit
import Observation
import OSLog
import SwiftUI

private let exploreLogger = Logger(subsystem: "com.wristband.wristband", category: "explore")

// MARK: - ExploreGeocoder

/// Turns a city name into a coordinate on-device. `CLGeocoder` is deprecated in iOS 26.
enum ExploreGeocoder {
    static func coordinate(for city: String) async -> CLLocationCoordinate2D? {
        guard let request = MKGeocodingRequest(addressString: city) else { return nil }
        return try? await request.mapItems.first?.location.coordinate
    }
}

// MARK: - ExploreViewModel

@MainActor
@Observable
final class ExploreViewModel {

    enum Status: Equatable { case none, loading, empty, failed }

    static let edmontonCenter = CLLocationCoordinate2D(latitude: 53.5461, longitude: -113.4938)
    static let edmontonRegion = MKCoordinateRegion(
        center: edmontonCenter, span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.2)
    )
    private static let cityLatitudeSpan = 0.12
    private static let cityLongitudeSpan = 0.2

    // MARK: State

    var position: MapCameraPosition = .userLocation(fallback: .region(ExploreViewModel.edmontonRegion))
    var selectedEventID: UUID?
    private(set) var events: [ExploreEvent] = []
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    private(set) var didFail = false

    /// The events with the selected one last, so its pin draws on top.
    var pins: [ExploreEvent] {
        guard let selectedEventID, let index = events.firstIndex(where: { $0.id == selectedEventID }) else { return events }
        var ordered = events
        ordered.append(ordered.remove(at: index))
        return ordered
    }

    var status: Status {
        if didFail && !isLoading { return .failed }
        if isLoading && events.isEmpty { return .loading }
        if hasLoaded && events.isEmpty { return .empty }
        return .none
    }

    /// Read by tests to wait for a fetch to settle.
    private(set) var refetchTask: Task<Void, Never>?

    // MARK: Dependencies

    private let repository: any ExploreRepository
    private let geocode: @Sendable (String) async -> CLLocationCoordinate2D?
    private let makeLocationSession: () -> AnyObject?
    private let debounce: Duration
    private let cacheLifetime: TimeInterval
    private let now: () -> Date

    private var lastBox: ExploreBox?
    private var cache: [ExploreBox: (fetchedAt: Date, events: [ExploreEvent])] = [:]
    private var locationSession: AnyObject?
    /// Read by tests.
    var cachedRegionCount: Int { cache.count }
    private var didResolveCity = false

    init(
        repository: any ExploreRepository = SupabaseExploreRepository.live,
        geocode: @escaping @Sendable (String) async -> CLLocationCoordinate2D? = { await ExploreGeocoder.coordinate(for: $0) },
        makeLocationSession: @escaping () -> AnyObject? = { CLServiceSession(authorization: .whenInUse) },
        debounce: Duration = .milliseconds(300),
        cacheLifetime: TimeInterval = 60,
        now: @escaping () -> Date = { Date() }
    ) {
        self.repository = repository
        self.geocode = geocode
        self.makeLocationSession = makeLocationSession
        self.debounce = debounce
        self.cacheLifetime = cacheLifetime
        self.now = now
    }

    // MARK: Lifecycle

    /// Holds the when-in-use location session, centres on the onboarding city once when the
    /// user hasn't moved the camera, and refetches the last box (a tab switch may have cancelled
    /// it; the cache answers within its lifetime). Failures leave the Edmonton default.
    func start() async {
        if locationSession == nil { locationSession = makeLocationSession() }
        if let lastBox { scheduleFetch(lastBox, debounce: false) }
        guard !didResolveCity else { return }
        do {
            guard let city = try await repository.myCity()?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !city.isEmpty,
                  let center = await geocode(city) else { return }
            didResolveCity = true
            guard !position.positionedByUser else { return }
            let region = MKCoordinateRegion(
                center: center,
                span: MKCoordinateSpan(latitudeDelta: Self.cityLatitudeSpan, longitudeDelta: Self.cityLongitudeSpan)
            )
            position = .userLocation(fallback: .region(region))
        } catch {
            exploreLogger.error("Could not load the city for the map: \(error)")
        }
    }

    func stop() {
        refetchTask?.cancel()
        isLoading = false
        locationSession = nil
    }

    // MARK: Actions

    func cameraDidChange(to region: MKCoordinateRegion) {
        scheduleFetch(ExploreBox(region: region), debounce: true)
    }

    func retry() {
        guard let lastBox else { return }
        scheduleFetch(lastBox, debounce: false, bypassCache: true)
    }

    func select(_ id: UUID?) {
        selectedEventID = id
    }

    // MARK: Fetching

    private func scheduleFetch(_ box: ExploreBox, debounce shouldDebounce: Bool, bypassCache: Bool = false) {
        lastBox = box
        refetchTask?.cancel()
        let wait = shouldDebounce ? debounce : .zero
        refetchTask = Task { [weak self] in
            if wait > .zero { try? await Task.sleep(for: wait) }
            guard !Task.isCancelled, let self else { return }
            await fetch(box, bypassCache: bypassCache)
        }
    }

    private func fetch(_ box: ExploreBox, bypassCache: Bool) async {
        if !bypassCache, let entry = cache[box], now().timeIntervalSince(entry.fetchedAt) < cacheLifetime {
            apply(entry.events)
            isLoading = false
            return
        }
        isLoading = true
        do {
            let result = try await repository.events(box.query)
            guard !Task.isCancelled else { return }
            let current = now()
            cache = cache.filter { current.timeIntervalSince($0.value.fetchedAt) < cacheLifetime }
            cache[box] = (current, result)
            apply(result)
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled {
                didFail = true
                exploreLogger.error("Explore fetch failed: \(error)")
            }
        }
        // Only the newest task clears the flag, so a cancelled one can't switch loading off.
        if !Task.isCancelled { isLoading = false }
    }

    private func apply(_ result: [ExploreEvent]) {
        events = result
        hasLoaded = true
        didFail = false
        if let selectedEventID, !result.contains(where: { $0.id == selectedEventID }) {
            self.selectedEventID = nil
        }
    }
}
