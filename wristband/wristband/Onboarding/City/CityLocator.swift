//
//  CityLocator.swift
//  wristband
//
//  Turns "Use my location" into a city name. Asks for permission if iOS hasn't been asked yet.
//

import CoreLocation
import MapKit

enum CityLocator {

    nonisolated enum Result: Equatable, Sendable {
        case city(String), denied, unavailable
    }

    static func currentCity() async -> Result {
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                if update.authorizationDenied || update.authorizationDeniedGlobally { return .denied }
                if update.locationUnavailable { return .unavailable }
                guard let location = update.location else { continue }
                let items = try await MKReverseGeocodingRequest(location: location)?.mapItems
                return items?.first?.addressRepresentations?.cityName.map(Result.city) ?? .unavailable
            }
        } catch {}
        return .unavailable
    }
}
