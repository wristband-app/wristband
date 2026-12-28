//
//  wristbandApp.swift
//  wristband
//
//  Created by Jordan Antonio on 2026-11-14.
//
//  F4-02: adds the SwiftData container for PendingWristbandWrite and creates
//  PendingWristbandWritesStore, injecting it into the environment. The container
//  is created explicitly in init() so it can be passed to the store
//  at construction time.
//

import SwiftUI
import SwiftData
import OSLog

private let wristbandAppLogger = Logger(subsystem: "com.wristband.wristband", category: "wristbandApp")

@main
struct wristbandApp: App {

    /// APNs device token + foreground presentation of Activity pushes (PushRegistrar.swift).
    @UIApplicationDelegateAdaptor(WristbandAppDelegate.self) private var appDelegate

    @State private var auth: AuthStore
    @State private var router: AppRouter
    @State private var appShell: AppShell
    @State private var pendingStore: PendingWristbandWritesStore?

    // Explicit ModelContainer so we can pass it to the pending store
    // at init time. Using a stored let (not static) avoids actor-isolation issues
    // with static lazy initialization. nil when container creation fails (disk full,
    // migration error) — the app degrades to live-only writes in that case.
    private let modelContainer: ModelContainer?

    init() {
        // Avatars are cached for a year; the defaults (~512 KB / 10 MB) are too small for a feed of them.
        URLCache.shared = URLCache(memoryCapacity: 16 * 1024 * 1024, diskCapacity: 64 * 1024 * 1024)
        // Build the SwiftData container for the offline queue.
        // On failure: log the error and leave the pending store nil; the app falls back
        // to live-only writes. The optional @Environment reads in AppRootView and
        // EventDetailView already handle a nil store gracefully.
        var container: ModelContainer? = nil
        var store: PendingWristbandWritesStore? = nil
        do {
            let mc = try ModelContainer(for: PendingWristbandWrite.self)
            container = mc
            store = PendingWristbandWritesStore(
                container: mc,
                writer: SupabaseWristbandWriter(client: SupabaseClientProvider.shared)
            )
        } catch {
            wristbandAppLogger.error("Failed to create SwiftData container for PendingWristbandWrite — offline queue disabled: \(error)")
        }
        self.modelContainer = container

        _auth = State(initialValue: AuthStore())
        _router = State(initialValue: AppRouter())
        _appShell = State(initialValue: AppShell())
        _pendingStore = State(initialValue: store)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let container = modelContainer, let store = pendingStore {
                    AppRootView()
                        .modelContainer(container)
                        .environment(store)
                } else {
                    AppRootView()
                }
            }
            .environment(auth)
            .environment(router)
            .environment(appShell)
            .onAppear { appDelegate.openStack = { [appShell] in appShell.selectedTab = .stack } }
            .onOpenURL { url in
                auth.handleIncomingURL(url)
            }
        }
    }
}
