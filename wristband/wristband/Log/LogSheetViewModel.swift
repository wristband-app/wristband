//
//  LogSheetViewModel.swift
//  wristband
//
//  Observable state class for the Log sheet (B09).
//  Owns the in-memory draft: score, note, and visibility.
//  No Supabase access in F4-01; persistence lands in F4-02.
//

import PhotosUI
import SwiftUI
import UIKit

// MARK: - LogVisibility

/// Who can see the user's log entry.
///
/// Raw values match the `wristbands.visibility` CHECK constraint from the F0 migration.
/// Lives in Log/ for now; move to Shared/Models/ when a second consumer appears (F4-02).
enum LogVisibility: String, CaseIterable, Sendable, Equatable {
    case friends  = "friends"
    case everyone = "everyone"
    case onlyMe   = "private"

    /// Display label shown in the visibility picker.
    var label: String {
        switch self {
        case .friends:  return "Friends"
        case .everyone: return "Everyone"
        case .onlyMe:   return "Only me"
        }
    }
}

// MARK: - LogNewPhoto

/// A picked photo, already resized and re-encoded. `thumbnail` is only for the sheet.
struct LogNewPhoto: Identifiable {
    let id = UUID()
    let jpeg: Data
    let thumbnail: UIImage
}

// MARK: - LogSheetViewModel

/// In-memory draft for the Log sheet. Destroyed when the sheet dismisses.
///
/// Created as `@State` on `LogSheetView`; not shared with any other view.
/// No Supabase access; pure in-memory state management only (F4-01).
@MainActor
@Observable
final class LogSheetViewModel {

    // MARK: - Draft state

    /// The user's score, 0–10. Nil until the user rates the show.
    var score: Int? = nil
    /// The user's optional note.
    var note: String = "" {
        didSet {
            // Postgres counts code points, not characters.
            guard note.unicodeScalars.count > Self.noteLimit else { return }
            note = String(String.UnicodeScalarView(note.unicodeScalars.prefix(Self.noteLimit)))
        }
    }
    /// Matches `wristbands_note_length`.
    static let noteLimit = 2000
    /// Who can see this log entry. Defaults to `.friends` (V4Log default + DB default).
    var visibility: LogVisibility = .friends

    // MARK: - Who were you with?

    /// People you follow. Empty when not loaded, offline, or nobody is followed yet; only the share button shows then.
    private(set) var people: [PersonResult] = []
    private(set) var companions: Set<UUID>?

    func loadCompanions(eventID: UUID, from store: any CompanionStoring) async {
        guard companions == nil, let options = try? await store.options(eventID: eventID),
              !options.people.isEmpty else { return }
        // Whoever is already picked comes first.
        people = options.people.filter { options.picked.contains($0.id) }
            + options.people.filter { !options.picked.contains($0.id) }
        companions = options.picked
    }

    func toggleCompanion(_ id: UUID) {
        companions?.formSymmetricDifference([id])
    }

    // MARK: - Photos (DF-2c)

    static let maxPhotos = 4
    static let photoErrorMessage = "That photo couldn't be added. Try another one."
    private static let thumbnailPixels: CGFloat = 192 // 64 pt at 3x

    /// Photos already attached to the wristband (edit path).
    private(set) var keptPhotos: [WristbandPhoto] = []
    private(set) var removedPhotos: [WristbandPhoto] = []
    private(set) var newPhotos: [LogNewPhoto] = []
    /// Bound to `PhotosPicker`; cleared after each pick.
    var pickerItems: [PhotosPickerItem] = []
    private(set) var isProcessingPhotos = false
    private(set) var photoError: String?
    /// false when the existing photos couldn't load, so the field is read-only.
    private(set) var photosEditable = true

    private let processor: @Sendable (Data) throws -> Data

    var photoCount: Int { keptPhotos.count + newPhotos.count }
    var remainingPhotoSlots: Int { max(0, Self.maxPhotos - photoCount) }
    var canCollect: Bool { !isProcessingPhotos }

    init(processor: @escaping @Sendable (Data) throws -> Data = ResizedJPEG.photo(from:)) {
        self.processor = processor
    }

    /// Loads the picked items, then processes them. An item that can't load counts as a failure.
    /// Busy for the whole pick, so Collect is disabled and an overlapping pick is ignored.
    func pick(_ items: [PhotosPickerItem]) async {
        await pick(loaders: items.map { item in { try? await item.loadTransferable(type: Data.self) } })
    }

    /// Test seam for `pick(_:)`: each loader returns nil when its item can't load.
    func pick(loaders: [() async -> Data?]) async {
        guard !loaders.isEmpty, !isProcessingPhotos else { return }
        isProcessingPhotos = true
        defer { isProcessingPhotos = false }
        var loaded: [Data] = []
        var failedLoads = 0
        for loader in loaders {
            if let data = await loader() { loaded.append(data) } else { failedLoads += 1 }
        }
        pickerItems = []
        await process(photoData: loaded, priorFailures: failedLoads)
    }

    /// Test seam: processes each input off the main actor and keeps the first `remainingPhotoSlots`.
    func add(photoData: [Data], priorFailures: Int = 0) async {
        guard !isProcessingPhotos else { return }
        isProcessingPhotos = true
        defer { isProcessingPhotos = false }
        await process(photoData: photoData, priorFailures: priorFailures)
    }

    private func process(photoData: [Data], priorFailures: Int) async {
        var failures = priorFailures
        let processor = processor
        for data in photoData {
            guard remainingPhotoSlots > 0 else { break }
            guard let jpeg = try? await Task.detached(operation: { try processor(data) }).value else {
                failures += 1
                continue
            }
            let thumbnail = await Self.thumbnail(of: jpeg)
            newPhotos.append(LogNewPhoto(jpeg: jpeg, thumbnail: thumbnail))
        }
        photoError = failures > 0 ? Self.photoErrorMessage : nil
    }

    func remove(existing photo: WristbandPhoto) {
        guard let index = keptPhotos.firstIndex(of: photo) else { return }
        removedPhotos.append(keptPhotos.remove(at: index))
    }

    func remove(newPhotoID: UUID) {
        newPhotos.removeAll { $0.id == newPhotoID }
    }

    func makePhotoChanges() -> LogPhotoChanges {
        LogPhotoChanges(added: newPhotos.map(\.jpeg), removed: removedPhotos)
    }

    private static func thumbnail(of jpeg: Data) async -> UIImage {
        guard let image = UIImage(data: jpeg) else { return UIImage() }
        let size = CGSize(width: thumbnailPixels, height: thumbnailPixels)
        return await image.byPreparingThumbnail(ofSize: size) ?? image
    }

    // MARK: - Mutations

    /// Sets the score, clamped to 0…10.
    ///
    /// Score 0 ("Walked out") is a valid rating; it is not treated as "unset".
    func setScore(_ next: Int) {
        score = min(10, max(0, next))
    }

    /// Clears the rating so the log can be saved unrated.
    func clearScore() {
        score = nil
    }

    /// Increments or decrements the score for VoiceOver adjustable actions.
    ///
    /// The first adjustment on an unrated log starts at 9. Overshooting at 0 or 10 is a no-op.
    func adjustScore(_ direction: AccessibilityAdjustmentDirection) {
        let current = score ?? 9
        switch direction {
        case .increment: setScore(score == nil ? 9 : current + 1)
        case .decrement: setScore(score == nil ? 9 : current - 1)
        @unknown default: break
        }
    }

    // MARK: - Rating word

    /// Returns the mood word for the given score (0…10).
    ///
    /// Returns `""` for out-of-range values so the view renders an empty `Text("")`.
    /// Pure function; unit-testable without a view host.
    static func ratingWord(for score: Int) -> String {
        let words = [
            "Walked out",    // 0
            "Rough night",   // 1
            "Not for me",    // 2
            "Forgettable",   // 3
            "It was fine",   // 4
            "Decent",        // 5
            "Good night",    // 6
            "Really good",   // 7
            "Great show",    // 8
            "Unreal",        // 9
            "All-time best", // 10
        ]
        guard words.indices.contains(score) else { return "" }
        return words[score]
    }

    // MARK: - Prefill init

    /// Convenience init that seeds the draft from an existing wristband.
    ///
    /// Used by `LogSheetView` when the user re-opens logging for an event they
    /// have already collected. Score is applied through `setScore` so clamping
    /// (0…10) is always enforced.
    convenience init(
        prefill: LogDraftPrefill,
        processor: @escaping @Sendable (Data) throws -> Data = ResizedJPEG.photo(from:)
    ) {
        self.init(processor: processor)
        keptPhotos = prefill.photos ?? []
        photosEditable = prefill.photos != nil
        if let score = prefill.score {
            setScore(score)
        } else {
            clearScore()
        }
        note = prefill.note
        visibility = prefill.visibility
    }

    // MARK: - Draft factory

    /// Builds a `LogDraft` from the current state for the given event.
    func makeDraft(for event: Event) -> LogDraft {
        LogDraft(
            eventID: event.id,
            score: score,
            note: note,
            visibility: visibility,
            companions: companions
        )
    }
}
