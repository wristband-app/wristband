//
//  NotificationPermission.swift
//  wristband
//
//  Reads the iOS notification permission for the "Notifications are off" banner (F7-04).
//  Never requests authorization: push is a later ticket.
//

import Foundation
import UserNotifications

protocol NotificationPermissionChecking: Sendable {
    /// True only when the user has explicitly denied notifications.
    func isDenied() async -> Bool
}

struct SystemNotificationPermission: NotificationPermissionChecking {
    func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }
}

#if DEBUG
struct PreviewNotificationPermission: NotificationPermissionChecking {
    var denied: Bool
    func isDenied() async -> Bool { denied }
}
#endif
