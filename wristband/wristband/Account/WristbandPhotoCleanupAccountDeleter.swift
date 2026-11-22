//
//  WristbandPhotoCleanupAccountDeleter.swift
//  wristband
//
//  DF-2b: removes the user's wristband photo objects before the avatar step and the account RPC
//  (`storage.objects` is not cascaded). If removal throws, the account is not deleted; every
//  step is idempotent so retry is safe.
//

import Foundation

struct WristbandPhotoCleanupAccountDeleter: AccountDeleter {

    let photos: any WristbandPhotoStoring
    let currentUserID: @Sendable () -> UUID?
    let inner: any AccountDeleter

    func deleteMyAccount() async throws {
        guard let userID = currentUserID() else { throw AccountDeleterError.notConfigured }
        try await photos.removeAll(ownerID: userID)
        try await inner.deleteMyAccount()
    }
}
