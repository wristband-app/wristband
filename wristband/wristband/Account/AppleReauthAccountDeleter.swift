//
//  AppleReauthAccountDeleter.swift
//  wristband
//
//  F10-05b: outermost decorator of the delete chain. Apple accounts re-authorise first,
//  so a cancel deletes nothing (not even avatars) and the fresh authorization code can
//  go to the edge function, which revokes the Apple link. Any other re-auth problem
//  deletes without a code: intent is already confirmed and the revoke is best effort.
//

import Auth
import Foundation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "AccountDeleter")

struct AppleReauthorization: Sendable, Equatable {
    let authorizationCode: String
    /// `ASAuthorizationAppleIDCredential.user` (the Apple "sub").
    let user: String
}

struct AppleReauthAccountDeleter: AccountDeleter {

    /// The account's Apple identity id, or nil for a non-Apple account (no prompt).
    let appleUserID: @Sendable () -> String?
    /// Throws `AppleSignInSupport.SignInError.canceled` when the user cancels.
    let reauthorize: @Sendable () async throws -> AppleReauthorization
    let makeInner: @Sendable (_ appleAuthorizationCode: String?) -> any AccountDeleter

    func deleteMyAccount() async throws {
        let code = try await authorizationCode()
        try await makeInner(code).deleteMyAccount()
    }

    /// nil = delete without revoke. Throws `AccountDeleterError.canceled` on user cancel only.
    func authorizationCode() async throws -> String? {
        guard let expectedUser = appleUserID() else { return nil }
        do {
            let result = try await reauthorize()
            guard result.user == expectedUser else {
                logger.error("Apple re-auth user mismatch, deleting without revoke")
                return nil
            }
            return result.authorizationCode
        } catch AppleSignInSupport.SignInError.canceled {
            throw AccountDeleterError.canceled
        } catch {
            logger.error("Apple re-auth failed, deleting without revoke: \(error)")
            return nil
        }
    }

    /// `UserIdentity.id` is the provider's user id (the Apple "sub").
    nonisolated static func appleUserID(from user: User?) -> String? {
        user?.identities?.first { $0.provider == "apple" }?.id
    }
}
