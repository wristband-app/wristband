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

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.light)
                .environment(auth)
        }
    }
}
