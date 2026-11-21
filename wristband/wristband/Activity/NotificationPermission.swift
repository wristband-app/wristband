//
//  NotificationPermission.swift
//  wristband
//
//  Reads the iOS notification permission for the "Notifications are off" banner (F7-04).
//  Authorization is requested only from the onboarding notify step (F9-06). No push registration (APNs is a later ticket).
//

import Foundation
import UserNotifications

protocol NotificationPermissionChecking: Sendable {
    /// True only when the user has explicitly denied notifications.
    func isDenied() async -> Bool
}

struct SystemNotificationPermission: NotificationPermissionChecking {
    nonisolated init() {}

    func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }
}

protocol NotificationAuthorizationRequesting: Sendable {
    /// Shows the iOS prompt when undetermined. Returns whether alerts were granted.
    func requestAuthorization() async throws -> Bool
}

extension SystemNotificationPermission: NotificationAuthorizationRequesting {
    func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }
}

#if DEBUG
struct PreviewNotificationPermission: NotificationPermissionChecking {
    var denied: Bool
    func isDenied() async -> Bool { denied }
}

struct PreviewNotificationRequester: NotificationAuthorizationRequesting {
    func requestAuthorization() async throws -> Bool { true }
}
#endif
