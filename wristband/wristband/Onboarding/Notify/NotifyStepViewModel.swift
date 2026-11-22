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
    /// Runs after the user allows notifications: registers this phone for Activity pushes.
    private let onGranted: @MainActor () async -> Void

    init(
        requester: any NotificationAuthorizationRequesting = SystemNotificationPermission(),
        onGranted: @escaping @MainActor () async -> Void = { await PushRegistrar.shared.registerIfAuthorized() }
    ) {
        self.requester = requester
        self.onGranted = onGranted
    }

    /// Returns true when the caller should advance. False means a request is already in flight.
    func allow() async -> Bool {
        guard !isRequesting else { return false }
        isRequesting = true
        defer { isRequesting = false }
        do {
            if try await requester.requestAuthorization() { await onGranted() }
        } catch {
            logger.error("Notification authorization failed: \(error.localizedDescription, privacy: .public)")
        }
        return true
    }
}
