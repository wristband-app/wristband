//
//  ArtistsModel.swift
//  wristband
//
//  F9-03b: curated artist list, monogram rule and name filtering for the artists step.
//

import Foundation

/// One artist cell in the onboarding artists grid, with optional photo URLs from `artists`.
struct ArtistSuggestion: Equatable, Hashable, Sendable {
    let name: String
    var imageURL: URL? = nil
    var thumbURL: URL? = nil

    var primaryPhotoURL: URL? { thumbURL ?? imageURL }

    var fallbackPhotoURL: URL? {
        guard let thumbURL, let imageURL, thumbURL != imageURL else { return nil }
        return imageURL
    }
}

enum ArtistCatalog {

    /// V4Artists names in design order. Replace with real artist data when F11 lands.
    static let featured = [
        "Night Fever", "Glass Coast", "Low Satellites", "Harbor Lights",
        "Big Quiet", "Cassette Hearts", "Moth & Wire", "Paper Lanterns",
        "Juniper Static", "Field Notes", "Afterglow", "Sundial Club",
    ]

    static let maximumNameLength = 100
    static let minimumQueryLength = 2

    /// First letter of each word, first two only (V4Artists rule): "Moth & Wire" gives "M&".
    static func monogram(for name: String) -> String {
        String(name.split(whereSeparator: \.isWhitespace).compactMap(\.first).prefix(2))
    }

    /// Drops names the table would reject (over 100 characters or control characters) and
    /// case-insensitive duplicates (first spelling wins), keeping order. `limit` caps the result.
    static func distinctValid(_ names: [String], limit: Int = .max) -> [String] {
        var seen = Set<String>()
        var kept: [String] = []
        for name in names {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  trimmed.count <= maximumNameLength,
                  !trimmed.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }),
                  seen.insert(trimmed.lowercased()).inserted
            else { continue }
            kept.append(trimmed)
            if kept.count == limit { break }
        }
        return kept
    }

    /// Drops invalid names and case-insensitive duplicates (first spelling wins), merging any
    /// later photo URLs into the kept entry when the first had none. `limit` caps the result.
    static func distinctValidSuggestions(_ items: [ArtistSuggestion], limit: Int = .max) -> [ArtistSuggestion] {
        var indexByKey: [String: Int] = [:]
        var kept: [ArtistSuggestion] = []
        for item in items {
            let trimmed = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  trimmed.count <= maximumNameLength,
                  !trimmed.unicodeScalars.contains(where: { $0.properties.generalCategory == .control })
            else { continue }
            let key = trimmed.lowercased()
            if let existing = indexByKey[key] {
                if kept[existing].thumbURL == nil, let thumb = item.thumbURL {
                    kept[existing].thumbURL = thumb
                }
                if kept[existing].imageURL == nil, let image = item.imageURL {
                    kept[existing].imageURL = image
                }
                continue
            }
            if kept.count == limit { continue }
            indexByKey[key] = kept.count
            kept.append(ArtistSuggestion(name: trimmed, imageURL: item.imageURL, thumbURL: item.thumbURL))
        }
        return kept
    }

    /// PostgREST treats these as filter syntax, so they are removed before `ilike`.
    static func sanitisedQuery(_ query: String) -> String {
        let reserved = Set("%_*\\,()")
        return String(query.filter { !reserved.contains($0) })
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
