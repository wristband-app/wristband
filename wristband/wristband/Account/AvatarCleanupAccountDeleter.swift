//
//  AvatarCleanupAccountDeleter.swift
//  wristband
//
//  F9-02b: removes the user's avatar objects through the Storage API before the account
//  RPC. `storage.objects` is not cascaded and cannot be cleaned in SQL. If removal throws,
//  the account is not deleted; both steps are idempotent so retry is safe.
//

import Foundation

struct AvatarCleanupAccountDeleter: AccountDeleter {

    let avatars: any AvatarStoring
    let currentUserID: @Sendable () -> UUID?
    let inner: any AccountDeleter

    func deleteMyAccount() async throws {
        guard let userID = currentUserID() else { throw AccountDeleterError.notConfigured }
        try await avatars.removeAll(for: userID, keeping: nil)
        try await inner.deleteMyAccount()
    }
}
