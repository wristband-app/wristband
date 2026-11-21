//
//  DeleteAccountViewModel.swift
//  wristband
//
//  State for the B20 Delete account sheet (F10-05a). Delete is enabled only when the
//  trimmed input equals the username exactly. A cancelled Apple re-auth returns to idle
//  quietly. The VM does no routing or local cleanup.
//

import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "DeleteAccountViewModel")

@MainActor
@Observable
final class DeleteAccountViewModel {

    enum Phase: Equatable {
        case idle
        case deleting
        case failed(String)
        case deleted
    }

    static let errorMessage = "We couldn't delete your account. Check your connection and try again."
    static let usernameUnavailableMessage = "We couldn't load your account. Close and try again."

    var username: String?
    var wristbandCount: Int?
    /// False while the profile reload for a missing username is still running.
    var didAttemptLoad: Bool
    var input = ""
    private(set) var phase: Phase = .idle

    private let deleter: any AccountDeleter

    init(username: String?, wristbandCount: Int?, deleter: any AccountDeleter, didAttemptLoad: Bool? = nil) {
        self.username = username
        self.didAttemptLoad = didAttemptLoad ?? (username != nil)
        self.wristbandCount = wristbandCount
        self.deleter = deleter
    }

    var isBusy: Bool { phase == .deleting || phase == .deleted }

    var canDelete: Bool {
        guard !isBusy, let username else { return false }
        return input.trimmingCharacters(in: .whitespacesAndNewlines) == username
    }

    var bodyText: String { Self.bodyText(wristbandCount: wristbandCount) }

    var errorText: String? {
        if case .failed(let message) = phase { return message }
        return username == nil && didAttemptLoad ? Self.usernameUnavailableMessage : nil
    }

    /// Returns true when the server deleted the account. Ignored unless `canDelete`.
    func delete() async -> Bool {
        guard canDelete else { return false }
        phase = .deleting
        do {
            try await deleter.deleteMyAccount()
            phase = .deleted
            return true
        } catch AccountDeleterError.canceled {
            phase = .idle
            return false
        } catch {
            logger.error("delete_my_account failed: \(error)")
            phase = .failed(Self.errorMessage)
            return false
        }
    }

    static func bodyText(wristbandCount: Int?) -> String {
        switch wristbandCount {
        case .none, .some(0):
            return "Your account and everything in it will be permanently removed. This can't be undone."
        case .some(1):
            return "Your wristband, rating and note will be permanently removed. This can't be undone."
        case .some(let count):
            return "Your \(count) wristbands, ratings and notes will be permanently removed. This can't be undone."
        }
    }
}
