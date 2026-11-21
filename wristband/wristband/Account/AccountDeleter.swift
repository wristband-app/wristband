//
//  AccountDeleter.swift
//  wristband
//
//  Server seam for B20 Delete account (F10-05a). Calls the `delete_my_account`
//  SECURITY DEFINER RPC, which deletes only the caller's auth.users row; every
//  user-owned table cascades from it.
//

import Foundation
import Supabase

// MARK: - AccountDeleter

protocol AccountDeleter: Sendable {
    /// Permanently deletes the signed-in user's account. Idempotent on the server.
    func deleteMyAccount() async throws
}

// MARK: - AccountDeleterError

enum AccountDeleterError: Error {
    case notConfigured
}

// MARK: - SupabaseAccountDeleter

struct SupabaseAccountDeleter: AccountDeleter {

    let client: SupabaseClient?

    func deleteMyAccount() async throws {
        guard let client else { throw AccountDeleterError.notConfigured }
        try await client.rpc("delete_my_account").execute()
    }
}
