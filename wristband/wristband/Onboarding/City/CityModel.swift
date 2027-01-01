//
//  CityModel.swift
//  wristband
//
//  F9-04: the static city list for the A12 step. Only `name` is stored (it matches events.venue_city).
//

import Foundation

struct City: Hashable, Identifiable, Sendable {
    let name: String
    let region: String
    let country: String

    var id: String { "\(name)|\(region)" }
    var subtitle: String { "\(region), \(country)" }
    var countryCode: String { country == "Canada" ? "CA" : "US" }
}

enum CityCatalog {

    static let maximumLength = 60
    static let minimumFreeTextLength = 2

    private static func canada(_ rows: [(String, String)]) -> [City] {
        rows.map { City(name: $0.0, region: $0.1, country: "Canada") }
    }
    private static func usa(_ rows: [(String, String)]) -> [City] {
        rows.map { City(name: $0.0, region: $0.1, country: "United States") }
    }

    static let all: [City] = canada([
        ("Edmonton", "Alberta"), ("Calgary", "Alberta"), ("Toronto", "Ontario"), ("Vancouver", "British Columbia"),
        ("Montreal", "Quebec"), ("Ottawa", "Ontario"), ("Winnipeg", "Manitoba"), ("Saskatoon", "Saskatchewan"),
        ("Regina", "Saskatchewan"), ("Halifax", "Nova Scotia"), ("Victoria", "British Columbia"),
        ("Edmundston", "New Brunswick"), ("Quebec City", "Quebec"), ("Hamilton", "Ontario"),
        ("London", "Ontario"), ("Kitchener", "Ontario"), ("Windsor", "Ontario"), ("Kelowna", "British Columbia"),
        ("Red Deer", "Alberta"), ("Lethbridge", "Alberta"), ("St. John's", "Newfoundland and Labrador"),
        ("Moncton", "New Brunswick"), ("Fredericton", "New Brunswick"), ("Charlottetown", "Prince Edward Island"),
    ]) + usa([
        ("Edmond", "Oklahoma"), ("Austin", "Texas"), ("Boston", "Massachusetts"), ("Chicago", "Illinois"),
        ("Cleveland", "Ohio"), ("Dallas", "Texas"), ("Denver", "Colorado"), ("Detroit", "Michigan"),
        ("Memphis", "Tennessee"), ("Minneapolis", "Minnesota"), ("Nashville", "Tennessee"),
        ("Phoenix", "Arizona"), ("Portland", "Oregon"), ("Seattle", "Washington"), ("New York", "New York"),
        ("Los Angeles", "California"), ("San Francisco", "California"), ("San Diego", "California"),
        ("Philadelphia", "Pennsylvania"), ("Atlanta", "Georgia"), ("Houston", "Texas"), ("Miami", "Florida"),
        ("New Orleans", "Louisiana"), ("Las Vegas", "Nevada"), ("Salt Lake City", "Utah"),
        ("Washington", "District of Columbia"), ("Pittsburgh", "Pennsylvania"), ("St. Louis", "Missouri"),
        ("Kansas City", "Missouri"), ("Brooklyn", "New York"), ("Oakland", "California"), ("Orlando", "Florida"),
        ("Tampa", "Florida"), ("Charlotte", "North Carolina"), ("Raleigh", "North Carolina"),
        ("Indianapolis", "Indiana"), ("Columbus", "Ohio"), ("Milwaukee", "Wisconsin"), ("San Antonio", "Texas"),
        ("Sacramento", "California"),
    ])

    /// Shown with an empty query: Canadian cities first, Edmonton first.
    static let featured: [City] = Array(all.prefix(8))

    /// Prefix matches first, then contains matches. Case and diacritic insensitive.
    static func matches(_ query: String) -> [City] {
        let needle = fold(query)
        guard !needle.isEmpty else { return featured }
        let prefix = all.filter { fold($0.name).hasPrefix(needle) }
        let contains = all.filter { !fold($0.name).hasPrefix(needle) && fold($0.name).contains(needle) }
        return prefix + contains
    }

    /// Trimmed, control characters removed, at most 60 characters. Nil when nothing is left.
    static func sanitised(_ text: String) -> String? {
        let cleaned = String(String.UnicodeScalarView(text.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }))
        let trimmed = String(cleaned.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumLength))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func fold(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
