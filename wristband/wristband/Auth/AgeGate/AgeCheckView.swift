//
//  AgeCheckView.swift
//  wristband
//
//  The minimum-age step right after sign-in, before the username (AppRoute.ageCheck). Shows the
//  birthday sheet over the Paper page. Old enough: on to the username / onboarding / shell. Too
//  young: sign out, and Welcome then shows the too-young message (the outcome is kept on this
//  device, see AgeGate.swift). Already confirmed users never get here.
//

import SwiftUI

struct AgeCheckView: View {

    @Environment(AppRouter.self) private var router
    @Environment(AuthStore.self) private var auth

    @State private var showsSheet = false

    var body: some View {
        Color.wbPaper
            .ignoresSafeArea()
            .sheet(isPresented: $showsSheet) {
                AgeGateSheet { birthday in
                    // Dismissal is handled by the sheet; advance once the outcome is stored.
                    resolve(auth.ageGate.confirm(birthday: birthday))
                }
                .interactiveDismissDisabled()
            }
            .task {
                // A "too young" from an earlier attempt on this device signs out straight away.
                if auth.ageGate.status == .tooYoung { resolve(.tooYoung) } else { showsSheet = true }
            }
    }

    private func resolve(_ status: AgeGateStatus) {
        switch status {
        case .passed:
            router.advanceAfterAgeCheck(needsUsername: auth.needsUsername, needsOnboarding: auth.needsOnboarding)
        case .tooYoung:
            Task { await auth.signOut(router: router) }
        case .unknown:
            break
        }
    }
}

#Preview("Age check") {
    AgeCheckView()
        .environment(AppRouter())
        .environment(AuthStore(client: nil))
}
