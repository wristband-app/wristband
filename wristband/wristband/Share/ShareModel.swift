//
//  ShareModel.swift
//  wristband
//
//  Share to story (F8-01). The three export layouts, the exported PNG, and save errors.
//  Design: design/v4/screens/V4Share.dc.html. The HTML's "stub" layout is called `mini` here.
//

import SwiftUI
import UniformTypeIdentifiers

// MARK: - ShareLayout

/// The export layouts, in tile order. (V4Share's fourth tile, "My top 3", is deferred.)
enum ShareLayout: String, CaseIterable, Identifiable {
    case wristband
    case score
    case mini

    var id: String { rawValue }

    /// VoiceOver label of the layout tile.
    var accessibilityLabel: String {
        switch self {
        case .wristband: "Layout: wristband"
        case .score:     "Layout: score"
        case .mini:      "Layout: mini wristband"
        }
    }

    /// The score is drawn only when there is one.
    func showsScore(for wristband: Wristband) -> Bool { wristband.score != nil }

    // MARK: String helpers (pinned to en_US_POSIX + Gregorian, like WristbandView.stubMonth)

    /// "Rogers Place · Nov 7, 2026"
    static func scoreMeta(
        venue: String,
        date: Date,
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> String {
        "\(venue) · \(format(date, "MMM d, yyyy", calendar))"
    }

    /// "NOV 07 2026"
    static func miniDate(_ date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        format(date, "MMM dd yyyy", calendar).uppercased()
    }

    private static func format(_ date: Date, _ pattern: String, _ calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}

// MARK: - SharedStoryImage

/// A rendered 1080×1920 PNG, ready for the share sheet, pasteboard or Photos.
nonisolated struct SharedStoryImage: Transferable, Sendable {
    let data: Data
    let uiImage: UIImage
    let eventName: String

    /// "wristband-night-fever.png"
    var fileName: String {
        let slug = eventName.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: "-")
        return "wristband-\(slug.isEmpty ? "share" : slug).png"
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.data }
            .suggestedFileName { $0.fileName }
    }
}

// MARK: - PhotoSaveError

enum PhotoSaveError: Error, Equatable {
    /// Photos add access is denied, restricted or not determined.
    case denied
}
