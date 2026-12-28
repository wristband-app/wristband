//
//  ReportViewModel.swift
//  wristband
//
//  Report a person (and optionally one of their wristbands). Pick a reason, add optional
//  details, send. Optionally block them in the same step. Moderators review reports within
//  24 hours (docs/launch/moderation.md).
//

import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "Report")

/// Who or what is being reported.
struct ReportTarget: Equatable, Sendable {
    let userID: UUID
    /// "@maya", or the display name when there's no username.
    let label: String
    /// Set when the report is about one wristband (its note).
    var wristbandID: UUID?
    /// Set when the report is about one reply.
    var replyID: UUID?
}

@MainActor
@Observable
final class ReportViewModel {

    enum Phase: Equatable {
        case choosing, sending, sent
        case failed(String)
    }

    static let detailsLimit = 1000

    let target: ReportTarget
    var reason: ReportReason?
    var details = ""
    /// Also block the person when the report is sent.
    var alsoBlock = false
    private(set) var phase: Phase = .choosing
    /// True once a block was made as part of sending, so the caller can refresh.
    private(set) var didBlock = false

    private let client: any SafetyClient

    init(target: ReportTarget, client: (any SafetyClient)? = nil) {
        self.target = target
        self.client = client ?? SupabaseSafetyClient.live
    }

    var canSend: Bool {
        reason != nil && phase != .sending && phase != .sent && details.count <= Self.detailsLimit
    }

    var errorText: String? {
        if case .failed(let message) = phase { return message }
        return nil
    }

    func send() async {
        guard canSend, let reason else { return }
        phase = .sending
        do {
            try await client.report(target.userID, wristbandID: target.wristbandID, replyID: target.replyID, reason: reason, details: details)
            if alsoBlock {
                do {
                    try await client.block(target.userID)
                    didBlock = true
                } catch {
                    // The report went through; a failed block is reported but doesn't undo it.
                    logger.error("Block after report failed: \(error.localizedDescription, privacy: .public)")
                }
            }
            phase = .sent
        } catch SafetyError.rateLimited {
            phase = .failed("You've sent a lot of reports today. Try again tomorrow.")
        } catch {
            logger.error("Report failed: \(error.localizedDescription, privacy: .public)")
            phase = .failed("We couldn't send your report. Check your connection and try again.")
        }
    }
}
