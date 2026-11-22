//
//  PhotoCleanupWristbandDeleter.swift
//  wristband
//
//  DF-2b: after a wristband is deleted (rows cascade), removes its photo objects. Best effort:
//  the wristband is already gone, leftovers are readable only by the owner, and account deletion
//  sweeps the folder. If the delete itself fails, nothing is removed and the error propagates.
//

import Foundation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "PhotoCleanupWristbandDeleter")

struct PhotoCleanupWristbandDeleter: WristbandDeleter {

    let inner: any WristbandDeleter
    let photos: any WristbandPhotoStoring
    let currentUserID: @Sendable () -> UUID?

    func delete(wristbandID: UUID) async throws {
        try await inner.delete(wristbandID: wristbandID)
        guard let ownerID = currentUserID() else { return }
        do {
            try await photos.removeAll(ownerID: ownerID, wristbandID: wristbandID)
        } catch {
            logger.error("photo cleanup after wristband delete failed: \(error)")
        }
    }
}
