//
//  PhotoStepViewModel.swift
//  wristband
//
//  F9-02b: state for the photo and name step. Nothing is written until Continue.
//

import Foundation
import Observation
import OSLog
import PhotosUI
import SwiftUI

private let logger = Logger(subsystem: "com.wristband.wristband", category: "PhotoStep")

@MainActor
@Observable
final class PhotoStepViewModel {

    nonisolated enum Phase: Equatable { case idle, processingPhoto, saving }

    static let nameLimit = 40
    static let photoErrorMessage = "We couldn't use that photo. Try another one."
    static let saveErrorMessage = "We couldn't save your photo and name. Check your connection and try again."
    static let nameNotAllowedMessage = "That name isn't allowed."

    /// Clamped to `nameLimit` Unicode scalars (Postgres counts code points), dropping trailing graphemes.
    var name = "" {
        didSet {
            // The database rejects control characters anywhere (glibc also counts U+2028/2029);
            // generalCategory keeps emoji ZWJ sequences intact.
            var cleaned = name
            if cleaned.unicodeScalars.contains(where: Self.isRejectedScalar) {
                cleaned = String(String.UnicodeScalarView(cleaned.unicodeScalars.filter { !Self.isRejectedScalar($0) }))
            }
            while cleaned.unicodeScalars.count > Self.nameLimit { cleaned.removeLast() }
            if cleaned != name { name = cleaned }
        }
    }
    private static func isRejectedScalar(_ scalar: Unicode.Scalar) -> Bool {
        [.control, .lineSeparator, .paragraphSeparator].contains(scalar.properties.generalCategory)
    }

    var pickerItem: PhotosPickerItem?
    private(set) var previewImage: UIImage?
    private(set) var phase: Phase = .idle
    private(set) var photoError: String?
    private(set) var saveError: String?

    private let avatars: any AvatarStoring
    private let profiles: any ProfileWriting
    private let userID: UUID?
    private let processor: @Sendable (Data) throws -> Data
    private var pickedJPEG: Data?
    private var uploadedPath: String?

    init(avatars: any AvatarStoring, profiles: any ProfileWriting, userID: UUID?,
         processor: @escaping @Sendable (Data) throws -> Data = AvatarImage.jpeg(from:)) {
        self.avatars = avatars
        self.profiles = profiles
        self.userID = userID
        self.processor = processor
    }

    var canContinue: Bool { phase == .idle }
    var hasPhoto: Bool { previewImage != nil }

    func pick(_ item: PhotosPickerItem?) async {
        guard phase == .idle, let item else { return }
        phase = .processingPhoto
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            photoError = Self.photoErrorMessage
            phase = .idle
            return
        }
        await process(data)
    }

    func usePhoto(data: Data) async {
        guard phase == .idle else { return }
        await process(data)
    }

    private func process(_ data: Data) async {
        phase = .processingPhoto
        let processor = processor
        let jpeg = try? await Task.detached { try processor(data) }.value
        defer { phase = .idle }
        guard let jpeg, let image = UIImage(data: jpeg) else {
            photoError = Self.photoErrorMessage
            return
        }
        pickedJPEG = jpeg
        previewImage = image
        uploadedPath = nil
        photoError = nil
    }

    /// True when the step is done and the flow should advance.
    func save() async -> Bool {
        guard canContinue else { return false }
        guard let userID else { return true }
        phase = .saving
        saveError = nil
        do {
            if let pickedJPEG, uploadedPath == nil {
                uploadedPath = try await avatars.upload(pickedJPEG, for: userID)
            }
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = trimmed.isEmpty ? nil : trimmed
            if uploadedPath != nil || displayName != nil {
                try await profiles.update(userID: userID, displayName: displayName, avatarPath: uploadedPath)
            }
        } catch {
            logger.error("Photo step save failed: \(error)")
            saveError = isObjectionableContentError(error) ? Self.nameNotAllowedMessage : Self.saveErrorMessage
            phase = .idle
            return false
        }
        phase = .idle
        if let path = uploadedPath {
            let avatars = avatars
            Task {
                do { try await avatars.removeAll(for: userID, keeping: path) }
                catch { logger.error("Old avatar cleanup failed: \(error)") }
            }
        }
        return true
    }
}
