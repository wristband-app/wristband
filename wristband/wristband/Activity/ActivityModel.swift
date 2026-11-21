//
//  ActivityModel.swift
//  wristband
//
//  Data types for Activity (F7-04): one notification (`ActivityItem`), the Today / This week /
//  Earlier grouping and the PostgREST row it decodes from. Relative times reuse `FeedTime`.
//

import Foundation

/// The notification kinds the app shows. Rows with any other `kind` are dropped at decode.
enum ActivityKind: String, CaseIterable, Sendable {
    case follow
    case sameShow = "same_show"
    case firstWristband = "first_wristband"

    /// Raw values sent to the server filter, so unknown kinds never count toward the bell dot.
    static let knownRawValues = allCases.map(\.rawValue)
}

/// One notification for the viewer.
struct ActivityItem: Identifiable, Hashable, Sendable {
    /// `notifications.id`.
    let id: UUID
    let kind: ActivityKind
    let actorID: UUID
    let actorDisplayName: String?
    let actorUsername: String?
    let createdAt: Date
    /// True when `read_at` was null as loaded; the dot stays for this visit.
    let isUnread: Bool
    /// The show, for the two wristband kinds.
    let event: Event?
    /// The actor's live score, for `sameShow`.
    let score: Int?
    var actorAvatarURL: URL? = nil

    /// Trimmed display name, else username, else "Someone" (same rule as `FeedItem.ownerName`).
    var actorName: String {
        Self.nonEmpty(actorDisplayName) ?? Self.nonEmpty(actorUsername) ?? "Someone"
    }

    /// First letter of the first two words, uppercased.
    var initials: String {
        let letters = actorName.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first)
        return String(letters).uppercased()
    }

    /// The sentence after the name, e.g. "started following you".
    var actionText: String {
        let showName = event?.name ?? "a show"
        switch kind {
        case .follow: return "started following you"
        case .sameShow: return "was at \(showName) too and gave it a \(score ?? 0)"
        case .firstWristband: return "logged their first wristband: \(showName)"
        }
    }

    /// Name plus sentence, without the time.
    var spokenText: String { "\(actorName) \(actionText)" }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}

/// The list's section headers, newest first.
enum ActivitySection: CaseIterable, Sendable {
    case today, thisWeek, earlier

    var title: String {
        switch self {
        case .today: return "Today"
        case .thisWeek: return "This week"
        case .earlier: return "Earlier"
        }
    }

    /// Today = same calendar day as `now`; this week = within the 7 days before the start of today;
    /// everything else is earlier. Empty sections are omitted and the item order is kept.
    static func group(_ items: [ActivityItem], now: Date, calendar: Calendar) -> [(section: ActivitySection, items: [ActivityItem])] {
        let startOfToday = calendar.startOfDay(for: now)
        let weekStart = calendar.date(byAdding: .day, value: -7, to: startOfToday) ?? startOfToday
        func section(for date: Date) -> ActivitySection {
            if date >= startOfToday { return .today }
            return date >= weekStart ? .thisWeek : .earlier
        }
        return allCases.compactMap { target in
            let matching = items.filter { section(for: $0.createdAt) == target }
            return matching.isEmpty ? nil : (target, matching)
        }
    }
}

// MARK: - Decoding

/// One `notifications` row with its embeds, as `ActivityReader.recent` selects it.
struct ActivityNotificationRow: Decodable, Sendable {
    struct Actor: Decodable, Sendable {
        let username: String?
        let displayName: String?
        let avatarPath: String?
        enum CodingKeys: String, CodingKey { case username, displayName = "display_name", avatarPath = "avatar_url" }
    }
    struct Wristband: Decodable, Sendable {
        let score: Int
        let event: Event?
    }

    let id: UUID
    let kind: String
    let readAt: Date?
    let createdAt: Date
    let actorID: UUID
    let actor: Actor?
    let wristband: Wristband?

    enum CodingKeys: String, CodingKey {
        case id, kind, actor, wristband
        case readAt = "read_at"
        case createdAt = "created_at"
        case actorID = "actor_id"
    }

    /// Nil for an unknown kind, or a wristband kind whose wristband or event isn't visible.
    var item: ActivityItem? { resolved(withAvatar: false) }

    /// `withAvatar: false` leaves the avatar unresolved (initials), for tests with no project URL.
    func resolved(withAvatar: Bool = true) -> ActivityItem? {
        guard let kind = ActivityKind(rawValue: kind) else { return nil }
        if kind != .follow, wristband?.event == nil { return nil }
        return ActivityItem(
            id: id, kind: kind, actorID: actorID,
            actorDisplayName: actor?.displayName, actorUsername: actor?.username,
            createdAt: createdAt, isUnread: readAt == nil,
            event: wristband?.event, score: wristband?.score,
            actorAvatarURL: withAvatar ? AvatarStorage.publicURL(path: actor?.avatarPath) : nil
        )
    }
}

// MARK: - Fixtures

#if DEBUG
/// Mirrors V4Activity: Maya (same show, unread), Dev (follow, unread), Sam (first wristband, read), plus Earlier.
enum ActivityFixtures {
    private static func event(_ index: Int, _ name: String, _ iso: String) -> Event {
        let startsAt = ISO8601DateFormatter().date(from: iso)!
        return Event(
            id: UUID(uuidString: "00000000-0000-0000-0000-0000000004\(String(format: "%02d", index))")!,
            name: name, venueName: "Rogers Place", venueCity: "Edmonton", startsAt: startsAt,
            year: Calendar(identifier: .gregorian).component(.year, from: startsAt),
            source: "preview", sourceId: "activity-\(index)"
        )
    }

    private static func id(_ index: Int) -> UUID {
        UUID(uuidString: "00000000-0000-0000-0000-0000000005\(String(format: "%02d", index))")!
    }

    static func items(now: Date = Date()) -> [ActivityItem] {
        [
            ActivityItem(
                id: id(0), kind: .sameShow, actorID: PreviewFollowsClient.maya, actorDisplayName: "Maya Chen",
                actorUsername: "maya", createdAt: now.addingTimeInterval(-2 * 3_600), isUnread: true,
                event: event(0, "Night Fever", "2026-11-07T19:00:00Z"), score: 10
            ),
            ActivityItem(
                id: id(1), kind: .follow, actorID: PreviewFollowsClient.dev, actorDisplayName: "Dev Patel",
                actorUsername: "dev", createdAt: now.addingTimeInterval(-5 * 3_600), isUnread: true,
                event: nil, score: nil
            ),
            ActivityItem(
                id: id(2), kind: .firstWristband, actorID: PreviewFollowsClient.nina, actorDisplayName: "Sam Okafor",
                actorUsername: "sam", createdAt: now.addingTimeInterval(-4 * 86_400), isUnread: false,
                event: event(2, "Folk Fest", "2026-08-08T19:00:00Z"), score: 9
            ),
            ActivityItem(
                id: id(3), kind: .follow, actorID: id(30), actorDisplayName: "Nina Kaur",
                actorUsername: "nina", createdAt: now.addingTimeInterval(-20 * 86_400), isUnread: false,
                event: nil, score: nil
            ),
        ]
    }
}
#endif
