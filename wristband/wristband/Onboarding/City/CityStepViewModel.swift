//
//  CityStepViewModel.swift
//  wristband
//
//  F9-04: state for the city step. Nothing is written until Continue; an unchanged value skips the write.
//

import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "CityStep")

@MainActor
@Observable
final class CityStepViewModel {

    nonisolated enum Phase: Equatable { case idle, loading, saving }

    /// A catalog city, or the typed text as-is.
    struct Row: Identifiable, Equatable {
        let id: String
        let name: String
        let subtitle: String?
        let isFreeText: Bool
    }

    static let saveErrorMessage = "We couldn't save your city. Check your connection and try again."

    var query = ""
    private(set) var selection: String?
    private(set) var phase: Phase = .idle
    private(set) var saveError: String?
    private(set) var loaded: String?

    private(set) var isLocating = false
    /// Why the location button didn't pick a city.
    private(set) var locationNote: String?

    private let store: any CityStoring
    private let locateCity: () async -> CityLocator.Result
    private let userID: UUID?

    init(store: any CityStoring, userID: UUID?,
         locateCity: @escaping () async -> CityLocator.Result = CityLocator.currentCity) {
        self.store = store
        self.userID = userID
        self.locateCity = locateCity
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var rows: [Row] {
        var result = CityCatalog.matches(query).map {
            Row(id: $0.id, name: $0.name, subtitle: $0.subtitle, isFreeText: false)
        }
        let typed = trimmedQuery
        let isExact = CityCatalog.all.contains { $0.name.caseInsensitiveCompare(typed) == .orderedSame }
        if typed.count >= CityCatalog.minimumFreeTextLength, !isExact, let value = CityCatalog.sanitised(typed) {
            result.append(Row(id: "free|\(value)", name: value, subtitle: nil, isFreeText: true))
        }
        return result
    }

    var canContinue: Bool { selection != nil && phase == .idle }
    var controlsLocked: Bool { phase == .saving }
    var ctaTitle: String { phase == .saving ? "Saving\u{2026}" : "Continue" }

    /// Spoken once the query changes; nil with an empty query.
    var resultAnnouncement: String? {
        guard !trimmedQuery.isEmpty else { return nil }
        let count = rows.count
        return count == 0 ? "No cities match" : "\(count) \(count == 1 ? "city" : "cities")"
    }

    func isSelected(_ row: Row) -> Bool {
        guard let selection else { return false }
        return selection.caseInsensitiveCompare(row.name) == .orderedSame
    }

    /// Picks the city you're in and shows it in the list.
    func useLocation() async {
        guard !isLocating, !controlsLocked else { return }
        isLocating = true
        locationNote = nil
        defer { isLocating = false }
        switch await locateCity() {
        case .city(let name):
            guard let city = CityCatalog.sanitised(name) else { return }
            query = city
            selection = city
        case .denied:
            locationNote = "Location is off for wristband. Pick your city below, or turn it on later in Settings."
        case .unavailable:
            locationNote = "We couldn't find you. Pick your city below."
        }
    }

    func select(_ row: Row) {
        guard !controlsLocked else { return }
        selection = row.name
    }

    /// Preselects the saved city. A failure starts empty.
    func load() async {
        guard let userID, phase == .idle else { return }
        phase = .loading
        defer { phase = .idle }
        do {
            loaded = try await store.load(userID: userID)
            if selection == nil { selection = loaded }
        } catch {
            logger.error("City load failed: \(error)")
        }
    }

    /// True when the step is done and the flow should advance.
    func save() async -> Bool {
        guard phase == .idle else { return false }
        guard let userID else { return true }
        guard let city = selection.flatMap(CityCatalog.sanitised) else { return false }
        guard city != loaded else { return true }
        phase = .saving
        saveError = nil
        defer { phase = .idle }
        do {
            try await store.save(userID: userID, city: city)
            loaded = city
            return true
        } catch {
            logger.error("City save failed: \(error)")
            saveError = Self.saveErrorMessage
            return false
        }
    }
}
