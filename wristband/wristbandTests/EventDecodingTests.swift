//
//  EventDecodingTests.swift
//  wristbandTests
//
//  Pure JSONDecoder tests for the Event value type (F2-01).
//  No Supabase SDK imports; no network calls.
//  Covers the exact timestamp shape PostgREST returns: "2025-04-05T02:00:00+00:00".
//

import Testing
import Foundation
@testable import wristband

@Suite("Event Decoding")
struct EventDecodingTests {

    // JSONDecoder configured to parse the ISO 8601 format PostgREST emits.
    // withInternetDateTime handles the "+00:00" timezone offset without
    // fractional seconds, matching the exact shape in the seed file.
    // Uses .custom(_:) because DateDecodingStrategy.formatted(_:) requires
    // DateFormatter, not ISO8601DateFormatter.
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        d.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = formatter.date(from: string) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Cannot decode date string: \(string)"
                )
            }
            return date
        }
        return d
    }()

    // MARK: - Helpers

    private func decode(_ json: String) throws -> Event {
        try Self.decoder.decode(Event.self, from: Data(json.utf8))
    }

    private let fullJSON = """
    {
        "id": "11111111-1111-1111-1111-111111111111",
        "name": "Crimson Echo",
        "venue_name": "Meridian Hall",
        "venue_city": "Chicago",
        "starts_at": "2025-04-05T02:00:00+00:00",
        "year": 2025,
        "source": "seed",
        "source_id": "seed-001"
    }
    """

    // MARK: - Happy path

    @Test("happy path: all fields decode correctly")
    func happyPathDecodesAllFields() throws {
        let event = try decode(fullJSON)
        #expect(event.id == UUID(uuidString: "11111111-1111-1111-1111-111111111111"))
        #expect(event.name == "Crimson Echo")
        #expect(event.venueName == "Meridian Hall")
        #expect(event.venueCity == "Chicago")
        #expect(event.year == 2025)
        #expect(event.source == "seed")
        #expect(event.sourceId == "seed-001")
    }

    // MARK: - Nullable venue_city

    @Test("venue_city null decodes to nil")
    func venueCityNullDecodesToNil() throws {
        let json = """
        {
            "id": "22222222-2222-2222-2222-222222222222",
            "name": "Test Event",
            "venue_name": "Test Venue",
            "venue_city": null,
            "starts_at": "2025-04-05T02:00:00+00:00",
            "year": 2025,
            "source": "seed",
            "source_id": "seed-test"
        }
        """
        let event = try decode(json)
        #expect(event.venueCity == nil)
    }

    // MARK: - Date decoding

    @Test("starts_at ISO 8601 string decodes to Date with correct UTC year")
    func startsAtDecodesWithCorrectUTCYear() throws {
        let event = try decode(fullJSON)
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(identifier: "UTC")!
        let year = utcCalendar.component(.year, from: event.startsAt)
        // Sanity link between the generated column and the decoded timestamp.
        #expect(year == event.year, "UTC year from decoded Date must match the year column")
        #expect(year == 2025)
    }

    // MARK: - CodingKeys mapping

    @Test("venue_name maps to venueName (camelCase)")
    func venueNameMapsToCamelCase() throws {
        let json = """
        {
            "id": "44444444-4444-4444-4444-444444444444",
            "name": "Test Event",
            "venue_name": "My Venue",
            "venue_city": null,
            "starts_at": "2025-04-05T02:00:00+00:00",
            "year": 2025,
            "source": "seed",
            "source_id": "seed-test"
        }
        """
        let event = try decode(json)
        #expect(event.venueName == "My Venue")
    }

    // MARK: - Missing required field

    @Test("missing required field 'name' throws DecodingError")
    func missingRequiredFieldThrowsDecodingError() {
        let json = """
        {
            "id": "55555555-5555-5555-5555-555555555555",
            "venue_name": "My Venue",
            "venue_city": null,
            "starts_at": "2025-04-05T02:00:00+00:00",
            "year": 2025,
            "source": "seed",
            "source_id": "seed-test"
        }
        """
        #expect(throws: (any Error).self) {
            _ = try Self.decoder.decode(Event.self, from: Data(json.utf8))
        }
    }

    // MARK: - DF-1 artist_name / tour_name

    @Test("artist_name and tour_name present decode to values")
    func artistAndTourPresent() throws {
        let json = fullJSON.replacingOccurrences(
            of: "\"source_id\": \"seed-001\"",
            with: "\"source_id\": \"seed-001\", \"artist_name\": \"Crimson Echo\", \"tour_name\": \"Echo Chamber Tour\"")
        let event = try decode(json)
        #expect(event.artistName == "Crimson Echo")
        #expect(event.tourName == "Echo Chamber Tour")
    }

    @Test("artist_name and tour_name null decode to nil")
    func artistAndTourNull() throws {
        let json = fullJSON.replacingOccurrences(
            of: "\"source_id\": \"seed-001\"",
            with: "\"source_id\": \"seed-001\", \"artist_name\": null, \"tour_name\": null")
        let event = try decode(json)
        #expect(event.artistName == nil)
        #expect(event.tourName == nil)
    }

    @Test("artist_name and tour_name absent decode to nil, other fields intact")
    func artistAndTourAbsent() throws {
        let event = try decode(fullJSON)
        #expect(event.artistName == nil)
        #expect(event.tourName == nil)
        #expect(event.name == "Crimson Echo")
    }

    @Test("selectColumns is the exact PostgREST column list")
    func selectColumns() {
        #expect(Event.selectColumns == "id,name,venue_name,venue_city,starts_at,year,source,source_id,source_url,artist_name,tour_name")
    }

    @Test("memberwise init without artist/tour yields nil")
    func memberwiseDefaults() {
        let event = Event(id: UUID(), name: "n", venueName: "v", venueCity: nil,
                          startsAt: .now, year: 2026, source: "seed", sourceId: "s")
        #expect(event.artistName == nil && event.tourName == nil)
    }
}
