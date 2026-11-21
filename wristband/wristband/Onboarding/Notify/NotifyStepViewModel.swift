//
//  NotifyStepViewModel.swift
//  wristband
//
//  F9-06: asks iOS for notification permission once, then lets onboarding move on whatever the answer.
//

import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "NotifyStep")

@MainActor
@Observable
final class NotifyStepViewModel {

    private(set) var isRequesting = false
    private let requester: any NotificationAuthorizationRequesting

    init(requester: any NotificationAuthorizationRequesting = SystemNotificationPermission()) {
        self.requester = requester
    }

    /// Returns true when the caller should advance. False means a request is already in flight.
    func allow() async -> Bool {
        guard !isRequesting else { return false }
        isRequesting = true
        defer { isRequesting = false }
        do {
            _ = try await requester.requestAuthorization()
        } catch {
            logger.error("Notification authorization failed: \(error.localizedDescription, privacy: .public)")
        }
        return true
    }
}
