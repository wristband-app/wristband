//
//  NotificationPermission.swift
//  wristband
//
//  Reads and asks for the iOS notification permission. It is asked for after a wristband is
//  collected (RevealView) or from Settings, never on launch.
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

extension SystemNotificationPermission {
    /// iOS shows its prompt only once, so there is nothing to offer after that.
    static func canAsk() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined
    }

    /// Shows the iOS prompt when undetermined. Returns whether alerts were granted.
    func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }
}

#if DEBUG
struct PreviewNotificationPermission: NotificationPermissionChecking {
    var denied: Bool
    func isDenied() async -> Bool { denied }
}
#endif
