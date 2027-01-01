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
    case showInvite = "show_invite"

    /// Raw values sent to the server filter, so unknown kinds never count toward the bell dot.
    static let knownRawValues = allCases.map(\.rawValue)
}

/// Where the viewer stands on "Maya said you were there too", as `show_invites()` returns it.
struct ShowInvite: Decodable, Hashable, Sendable {
    let wristbandID: UUID
    let eventID: UUID
    var accepted: Bool
    /// The viewer has their own wristband for the show.
    let collected: Bool

    enum CodingKeys: String, CodingKey {
        case wristbandID = "wristband_id", eventID = "event_id", accepted, collected
    }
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
    /// The show, for every kind but `follow`.
    let event: Event?
    /// The actor's live score, for `sameShow`.
    let score: Int?
    var actorAvatarURL: URL? = nil
    /// Set for `showInvite` only.
    var invite: ShowInvite? = nil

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
        case .sameShow: return "was at \(showName) too" + (score.map { " and gave it a \($0)" } ?? "")
        case .firstWristband: return "logged their first wristband: \(showName)"
        case .showInvite:
            return "invited you as going to \(showName) with them"
                + (invite?.collected == true ? "" : ". Post your wristband too")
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
        let score: Int?
        let event: Event?
    }

    let id: UUID
    let kind: String
    let readAt: Date?
    let createdAt: Date
    let actorID: UUID
    let actor: Actor?
    let wristband: Wristband?
    let wristbandID: UUID?

    enum CodingKeys: String, CodingKey {
        case id, kind, actor, wristband
        case readAt = "read_at"
        case createdAt = "created_at"
        case actorID = "actor_id"
        case wristbandID = "wristband_id"
    }

    /// Nil for an unknown kind, or a wristband kind whose wristband or event isn't visible.
    /// `avatarBase` is the Supabase project URL; nil leaves the avatar unresolved (initials).
    /// An invite's wristband may be friends-only and unreadable, so its show comes from `events`.
    func item(avatarBase: URL?, invites: [ShowInvite] = [], events: [Event] = []) -> ActivityItem? {
        guard let kind = ActivityKind(rawValue: kind) else { return nil }
        let invite = kind == .showInvite ? invites.first { $0.wristbandID == wristbandID } : nil
        if kind == .showInvite, invite == nil { return nil }
        let event = invite.flatMap { invite in events.first { $0.id == invite.eventID } } ?? wristband?.event
        if kind != .follow, event == nil { return nil }
        return ActivityItem(
            id: id, kind: kind, actorID: actorID,
            actorDisplayName: actor?.displayName, actorUsername: actor?.username,
            createdAt: createdAt, isUnread: readAt == nil,
            event: event, score: wristband?.score,
            actorAvatarURL: avatarBase.flatMap { AvatarStorage.publicURL(path: actor?.avatarPath, base: $0) },
            invite: invite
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

    static func invite(now: Date = Date(), accepted: Bool = false, collected: Bool = false) -> ActivityItem {
        let show = event(4, "Golden Hour", "2026-12-30T19:00:00Z")
        return ActivityItem(
            id: id(4), kind: .showInvite, actorID: PreviewFollowsClient.maya, actorDisplayName: "Maya Chen",
            actorUsername: "maya", createdAt: now.addingTimeInterval(-3_600), isUnread: true, event: show, score: nil,
            invite: ShowInvite(wristbandID: id(40), eventID: show.id, accepted: accepted, collected: collected)
        )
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
