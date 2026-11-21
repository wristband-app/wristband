//
//  AccountDeleter.swift
//  wristband
//
//  Server seam for B20 Delete account (F10-05a/05b). Calls the `delete-account` edge
//  function, which revokes the Apple link (best effort) and then calls the
//  `delete_my_account` SECURITY DEFINER RPC as the caller; every user-owned table
//  cascades from the deleted auth.users row.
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
    /// The user cancelled Apple re-auth; nothing was deleted.
    case canceled
}

// MARK: - DeleteAccountRequest

/// Body of the `delete-account` edge function. A nil code is omitted from the JSON.
struct DeleteAccountRequest: nonisolated Encodable, nonisolated Equatable {
    let appleAuthorizationCode: String?
}

// MARK: - EdgeFunctionAccountDeleter

struct EdgeFunctionAccountDeleter: AccountDeleter {

    static let functionName = "delete-account"

    let client: SupabaseClient?
    let appleAuthorizationCode: String?

    func deleteMyAccount() async throws {
        guard let client else { throw AccountDeleterError.notConfigured }
        // Read after the Apple prompt, which can take a while; refreshes the token if needed.
        let session = try await client.auth.session
        try await client.functions.invoke(
            Self.functionName,
            options: FunctionInvokeOptions(
                headers: ["Authorization": "Bearer \(session.accessToken)"],
                body: DeleteAccountRequest(appleAuthorizationCode: appleAuthorizationCode)
            )
        )
    }
}
