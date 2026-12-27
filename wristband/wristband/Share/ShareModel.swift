//
//  ShareModel.swift
//  wristband
//
//  Share to story: the three stickers, the exported PNG, and save errors.
//  Design: design/v8/Share.dc.html.
//

import SwiftUI
import UniformTypeIdentifiers

// MARK: - ShareLayout

/// The stickers, in picker order.
enum ShareLayout: String, CaseIterable, Identifiable {
    case band = "Band"
    case stack = "Stack"
    case score = "Score"

    var id: String { rawValue }

    /// Stack needs the stack, Score needs a score.
    static func available(for wristband: Wristband, bands: [WristbandTower.Band]) -> [ShareLayout] {
        allCases.filter {
            switch $0 {
            case .band: true
            case .stack: !bands.isEmpty
            case .score: wristband.score != nil
            }
        }
    }
}

// MARK: - ShareContent

/// Everything one export draws.
struct ShareContent {
    var layout: ShareLayout = .band
    let wristband: Wristband
    /// The viewer's stack, oldest first. Empty hides the Stack sticker.
    var bands: [WristbandTower.Band] = []
    var photo: UIImage?
    /// Just the sticker on a transparent page, to paste over something else.
    var isSticker = false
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
