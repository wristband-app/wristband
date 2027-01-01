//
//  ActivityModelTests.swift
//  wristbandTests
//
//  F7-04: grouping, copy, names, spoken text and decoding of PostgREST rows.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("ActivityModel")
struct ActivityModelTests {

    @Test func knownKindFilterMatchesTheEnum() {
        #expect(Set(ActivityKind.knownRawValues) == ["follow", "same_show", "first_wristband", "show_invite"])
    }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let now = ISO8601DateFormatter().date(from: "2026-11-18T15:30:00Z")!

    private static func item(
        _ kind: ActivityKind = .follow, name: String? = "Dev Patel", username: String? = "dev",
        ago: TimeInterval = 3_600, unread: Bool = true, score: Int? = nil, showName: String? = nil
    ) -> ActivityItem {
        let event = showName.map {
            Event(id: UUID(), name: $0, venueName: "Rogers Place", venueCity: nil, startsAt: now, year: 2026, source: "t", sourceId: "t")
        }
        return ActivityItem(
            id: UUID(), kind: kind, actorID: UUID(), actorDisplayName: name, actorUsername: username,
            createdAt: now.addingTimeInterval(-ago), isUnread: unread, event: event, score: score
        )
    }

    // MARK: Grouping

    @Test("grouping: today, 3 days ago and 10 days ago land in their sections, in order")
    func grouping() {
        let today = Self.item(ago: 3_600)
        let recent = Self.item(ago: 3 * 86_400)
        let old = Self.item(ago: 10 * 86_400)
        let groups = ActivitySection.group([today, recent, old], now: Self.now, calendar: Self.utc)
        #expect(groups.map(\.section) == [.today, .thisWeek, .earlier])
        #expect(groups.map { $0.items.map(\.id) } == [[today.id], [recent.id], [old.id]])
    }

    @Test("grouping: empty sections are omitted")
    func emptySectionsOmitted() {
        let groups = ActivitySection.group([Self.item(ago: 10 * 86_400)], now: Self.now, calendar: Self.utc)
        #expect(groups.map(\.section) == [.earlier])
        #expect(ActivitySection.group([], now: Self.now, calendar: Self.utc).isEmpty)
    }

    @Test("grouping: midnight splits today from this week")
    func midnightBoundary() {
        let midnight = Self.utc.startOfDay(for: Self.now)
        let justAfter = ActivityItem(id: UUID(), kind: .follow, actorID: UUID(), actorDisplayName: nil, actorUsername: nil,
                                     createdAt: midnight, isUnread: false, event: nil, score: nil)
        let justBefore = ActivityItem(id: UUID(), kind: .follow, actorID: UUID(), actorDisplayName: nil, actorUsername: nil,
                                      createdAt: midnight.addingTimeInterval(-1), isUnread: false, event: nil, score: nil)
        let groups = ActivitySection.group([justAfter, justBefore], now: Self.now, calendar: Self.utc)
        #expect(groups.map(\.section) == [.today, .thisWeek])
    }

    @Test("grouping: seven days before today is this week, eight is earlier")
    func weekBoundary() {
        let weekStart = Self.utc.startOfDay(for: Self.now).addingTimeInterval(-7 * 86_400)
        func item(at date: Date) -> ActivityItem {
            ActivityItem(id: UUID(), kind: .follow, actorID: UUID(), actorDisplayName: nil, actorUsername: nil,
                         createdAt: date, isUnread: false, event: nil, score: nil)
        }
        let groups = ActivitySection.group([item(at: weekStart), item(at: weekStart.addingTimeInterval(-1))], now: Self.now, calendar: Self.utc)
        #expect(groups.map(\.section) == [.thisWeek, .earlier])
    }

    // MARK: Copy

    @Test("copy for the three kinds")
    func copy() {
        #expect(Self.item(.follow).spokenText == "Dev Patel started following you")
        #expect(Self.item(.sameShow, score: 10, showName: "Night Fever").spokenText == "Dev Patel was at Night Fever too and gave it a 10")
        #expect(Self.item(.sameShow, score: 0, showName: "Night Fever").actionText == "was at Night Fever too and gave it a 0")
        #expect(Self.item(.sameShow, score: nil, showName: "Night Fever").actionText == "was at Night Fever too")
        #expect(Self.item(.firstWristband, showName: "Night Fever").spokenText == "Dev Patel logged their first wristband: Night Fever")
    }

    @Test("actor name falls back to username then Someone; initials from the first two words")
    func names() {
        #expect(Self.item(name: "  Maya Chen ").actorName == "Maya Chen")
        #expect(Self.item(name: "Maya Chen").initials == "MC")
        #expect(Self.item(name: " ", username: "dev").actorName == "dev")
        #expect(Self.item(name: nil, username: nil).actorName == "Someone")
        #expect(Self.item(name: "Cher", username: nil).initials == "C")
    }

    @Test("section titles")
    func titles() {
        #expect(ActivitySection.allCases.map(\.title) == ["Today", "This week", "Earlier"])
    }

    // MARK: Decoding

    private func decode(_ json: String) throws -> [ActivityNotificationRow] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([ActivityNotificationRow].self, from: Data(json.utf8))
    }

    private static let eventJSON = """
    {"id":"00000000-0000-0000-0000-0000000000E1","name":"Night Fever","venue_name":"Rogers Place","venue_city":"Edmonton",
     "starts_at":"2026-11-07T19:00:00Z","year":2026,"source":"t","source_id":"t"}
    """

    @Test("decodes a follow, a same_show and a first_wristband row; read_at decides isUnread")
    func decodesKnownKinds() throws {
        let json = """
        [
         {"id":"00000000-0000-0000-0000-000000000001","kind":"follow","read_at":null,"created_at":"2026-11-18T10:00:00Z",
          "actor_id":"00000000-0000-0000-0000-0000000000A1","actor":{"id":"00000000-0000-0000-0000-0000000000A1","username":"dev","display_name":"Dev Patel"},"wristband":null},
         {"id":"00000000-0000-0000-0000-000000000002","kind":"same_show","read_at":"2026-11-18T11:00:00Z","created_at":"2026-11-18T09:00:00Z",
          "actor_id":"00000000-0000-0000-0000-0000000000A2","actor":{"id":"00000000-0000-0000-0000-0000000000A2","username":"maya","display_name":null},
          "wristband":{"id":"00000000-0000-0000-0000-0000000000B1","score":10,"event":\(Self.eventJSON)}},
         {"id":"00000000-0000-0000-0000-000000000003","kind":"first_wristband","read_at":null,"created_at":"2026-11-17T09:00:00Z",
          "actor_id":"00000000-0000-0000-0000-0000000000A3","actor":null,
          "wristband":{"id":"00000000-0000-0000-0000-0000000000B2","score":8,"event":\(Self.eventJSON)}}
        ]
        """
        let items = try decode(json).compactMap { $0.item(avatarBase: nil) }
        #expect(items.map(\.kind) == [.follow, .sameShow, .firstWristband])
        #expect(items.map(\.isUnread) == [true, false, true])
        #expect(items[0].actorName == "Dev Patel")
        #expect(items[1].actorName == "maya")
        #expect(items[1].score == 10 && items[1].event?.name == "Night Fever")
        #expect(items[2].actorName == "Someone")
    }

    @Test("actor avatar_url resolves to the public URL only for a valid own-folder path")
    func resolvesAvatar() throws {
        let base = URL(string: "https://proj.supabase.co")!
        func url(_ avatar: String) throws -> URL? {
            let json = """
            [{"id":"00000000-0000-0000-0000-000000000001","kind":"follow","read_at":null,"created_at":"2026-11-18T10:00:00Z",
              "actor_id":"00000000-0000-0000-0000-0000000000A1","actor":{"username":"dev","display_name":"Dev","avatar_url":\(avatar)},"wristband":null}]
            """
            return try decode(json)[0].item(avatarBase: base)?.actorAvatarURL
        }
        let path = "0a0a0a0a-0a0a-0a0a-0a0a-0a0a0a0a0a0a/1700000000000.jpg"
        #expect(try url("\"\(path)\"") == URL(string: "https://proj.supabase.co/storage/v1/object/public/avatars/\(path)"))
        #expect(try url("null") == nil)
        #expect(try url("\"https://evil.example/a.jpg\"") == nil)
    }

    @Test("an invite takes its show from events when the wristband isn't readable, and needs a standing invite")
    func decodesInvite() throws {
        let band = UUID(uuidString: "00000000-0000-0000-0000-0000000000B9")!
        let json = """
        [{"id":"00000000-0000-0000-0000-000000000009","kind":"show_invite","read_at":null,"created_at":"2026-11-18T10:00:00Z",
          "actor_id":"00000000-0000-0000-0000-0000000000A1","actor":{"username":"maya","display_name":"Maya"},
          "wristband_id":"\(band.uuidString)","wristband":null}]
        """
        let row = try #require(try decode(json).first)
        let show = ProfileFixtures.wristbands()[0].event
        func text(collected: Bool) -> String? {
            let invite = ShowInvite(wristbandID: band, eventID: show.id, accepted: false, collected: collected)
            return row.item(avatarBase: nil, invites: [invite], events: [show])?.spokenText
        }
        #expect(text(collected: false) == "Maya invited you as going to \(show.name) with them. Post your wristband too")
        #expect(text(collected: true) == "Maya invited you as going to \(show.name) with them")
        #expect(row.item(avatarBase: nil, invites: [], events: [show]) == nil)
    }

    @Test("unknown kinds and wristband kinds without a visible event are dropped")
    func dropsUnusableRows() throws {
        let json = """
        [
         {"id":"00000000-0000-0000-0000-000000000001","kind":"like","read_at":null,"created_at":"2026-11-18T10:00:00Z",
          "actor_id":"00000000-0000-0000-0000-0000000000A1","actor":null,"wristband":null},
         {"id":"00000000-0000-0000-0000-000000000002","kind":"same_show","read_at":null,"created_at":"2026-11-18T10:00:00Z",
          "actor_id":"00000000-0000-0000-0000-0000000000A1","actor":null,"wristband":null},
         {"id":"00000000-0000-0000-0000-000000000003","kind":"follow","read_at":null,"created_at":"2026-11-18T10:00:00Z",
          "actor_id":"00000000-0000-0000-0000-0000000000A1","actor":null,"wristband":null}
        ]
        """
        let items = try decode(json).compactMap { $0.item(avatarBase: nil) }
        #expect(items.count == 1)
        #expect(items.first?.kind == .follow)
    }
}
