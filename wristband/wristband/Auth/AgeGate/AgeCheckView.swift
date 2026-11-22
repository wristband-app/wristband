//
//  AgeCheckView.swift
//  wristband
//
//  The minimum-age step right after sign-in, before the username (AppRoute.ageCheck). Shows the
//  birthday sheet over the Paper page. Old enough: on to the username / onboarding / shell. Too
//  young: once the sheet has closed, an alert says so, and OK signs out to Welcome. The outcome
//  isn't kept (see AgeGate.swift), so the next sign-in asks again. Confirmed users never get here.
//

import SwiftUI

struct AgeCheckView: View {

    static let tooYoungMessage = "Sorry, you need to be \(LegalLinks.minimumAge) or older to use Wristband."

    @Environment(AppRouter.self) private var router
    @Environment(AuthStore.self) private var auth

    @State private var showsSheet = false
    @State private var isTooYoung = false
    @State private var showsTooYoungAlert = false

    var body: some View {
        Color.wbPaper
            .ignoresSafeArea()
            .sheet(isPresented: $showsSheet, onDismiss: sheetDismissed) {
                AgeGateSheet { birthday in
                    // Dismissal is handled by the sheet.
                    switch auth.ageGate.confirm(birthday: birthday) {
                    case .passed:
                        router.advanceAfterAgeCheck(needsUsername: auth.needsUsername, needsOnboarding: auth.needsOnboarding)
                    case .tooYoung:
                        isTooYoung = true
                    case .unknown:
                        break
                    }
                }
                .interactiveDismissDisabled()
            }
            // Presented from onDismiss: an alert raised while the sheet is still closing can be dropped.
            .alert(Self.tooYoungMessage, isPresented: $showsTooYoungAlert) {
                Button("OK") { Task { await auth.signOut(router: router) } }
            }
            .task { showsSheet = true }
    }

    private func sheetDismissed() {
        guard isTooYoung else { return }
        isTooYoung = false
        showsTooYoungAlert = true
    }
}

#Preview("Age check") {
    AgeCheckView()
        .environment(AppRouter())
        .environment(AuthStore(client: nil))
}
