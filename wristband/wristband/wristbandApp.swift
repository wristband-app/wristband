//
//  wristbandApp.swift
//  wristband
//
//  Created by Jordan Antonio on 2026-11-14.
//

import SwiftUI

@main
struct wristbandApp: App {
    @State private var auth = AuthStore()
    @State private var router = AppRouter()

    var body: some Scene {
        WindowGroup {
            AppRootView()
                .preferredColorScheme(.light)
                .environment(auth)
                .environment(router)
        }
    }
}
