//
//  ChecklistReminder.swift
//  wristband
//
//  The one local notification behind "Remind me". Tapping it opens Stack (WristbandAppDelegate).
//

import UserNotifications

enum ChecklistReminder {
    nonisolated static let identifier = "wb.checklist.reminder"

    /// Asks for permission if needed. False when notifications are off.
    static func schedule(at date: Date) async throws -> Bool {
        guard try await SystemNotificationPermission().requestAuthorization() else { return false }
        await PushRegistrar.shared.registerIfAuthorized()
        let content = UNMutableNotificationContent()
        content.title = "More shows to look through"
        content.body = "Were you at any of them?"
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        try await UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: identifier, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        ))
        return true
    }

    static func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }
}
