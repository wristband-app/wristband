//
//  PushRegistrar.swift
//  wristband
//
//  Activity push notifications. Once the user allows notifications (onboarding Notify step or
//  Settings), the app registers with APNs; the device token is saved for the signed-in account
//  with `register_push_token` and removed on sign-out. The `send-push` edge function delivers a
//  push for every new Activity row (docs/launch/push.md).
//
//  Debug builds get sandbox tokens; TestFlight and App Store builds get production ones.
//

import OSLog
import Supabase
import UIKit
import UserNotifications

private let logger = Logger(subsystem: "com.wristband.wristband", category: "Push")

@MainActor
final class PushRegistrar {

    static let shared = PushRegistrar()

    /// Hex APNs token for this install, once iOS hands it over.
    private(set) var deviceToken: String?
    /// The account the current token was last saved for, so it isn't re-sent on every launch.
    private var savedFor: UUID?

    private init() {}

    nonisolated static var environment: String {
        #if DEBUG
        "sandbox"
        #else
        "production"
        #endif
    }

    nonisolated static func hex(_ token: Data) -> String {
        token.map { String(format: "%02x", $0) }.joined()
    }

    /// Asks iOS for a device token if notifications are allowed. Safe to call repeatedly.
    func registerIfAuthorized() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }

    func didRegister(deviceToken data: Data) {
        let token = Self.hex(data)
        if token != deviceToken { savedFor = nil }
        deviceToken = token
        Task { await saveForCurrentUser() }
    }

    /// Saves the token for whoever is signed in. Called when a token arrives and on sign-in.
    func saveForCurrentUser() async {
        guard let token = deviceToken,
              let client = SupabaseClientProvider.shared,
              let user = client.auth.currentUser?.id,
              savedFor != user else { return }
        struct Params: Encodable {
            let p_token: String
            let p_environment: String
        }
        do {
            try await client.rpc("register_push_token", params: Params(p_token: token, p_environment: Self.environment)).execute()
            savedFor = user
        } catch {
            logger.error("register_push_token failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Stops pushes to this phone for the account that's signing out. Call before the session ends.
    func removeForSignOut() async {
        defer { savedFor = nil }
        guard let token = deviceToken,
              let client = SupabaseClientProvider.shared,
              client.auth.currentUser != nil else { return }
        struct Params: Encodable { let p_token: String }
        do {
            try await client.rpc("unregister_push_token", params: Params(p_token: token)).execute()
        } catch {
            logger.error("unregister_push_token failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

// MARK: - App delegate

/// Receives the APNs token and shows Activity pushes while the app is open.
final class WristbandAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    /// Opens Stack. A tap that launched the app can arrive before the app sets this.
    var openStack: (() -> Void)? {
        didSet { if wantsStack, let openStack { wantsStack = false; openStack() } }
    }
    private var wantsStack = false

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Task { await PushRegistrar.shared.registerIfAuthorized() }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushRegistrar.shared.didRegister(deviceToken: deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        // Expected on the simulator and on builds signed without the Push capability.
        logger.error("APNs registration failed: \(error.localizedDescription, privacy: .public)")
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.notification.request.identifier == ChecklistReminder.identifier else { return }
        await reminderTapped()
    }

    func reminderTapped() {
        if let openStack { openStack() } else { wantsStack = true }
    }
}
