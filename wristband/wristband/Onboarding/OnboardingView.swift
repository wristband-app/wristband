//
//  OnboardingView.swift
//  wristband
//
//  F9-01: container for the `.onboarding` route. Renders the current step and
//  finishes to the shell. Later steps (F9-03..07) add a case to the switch.
//

import SwiftUI

struct OnboardingView: View {

    @Environment(AppRouter.self) private var router
    // Optional: onboarding sits outside the shell, previews don't inject it.
    @Environment(AppShell.self) private var shell: AppShell?
    @State private var viewModel: OnboardingViewModel

    init(userID: UUID?, progress: OnboardingProgressStore) {
        _viewModel = State(initialValue: OnboardingViewModel(userID: userID, progress: progress))
    }

    var body: some View {
        ZStack {
            switch viewModel.step {
            case .intro:
                IntroSlidesView(onDone: advance)
            case .photo:
                PhotoStepView(userID: viewModel.userID, onBack: viewModel.goBack, onDone: advance)
            case .artists:
                ArtistsStepView(userID: viewModel.userID, onBack: viewModel.goBack, onDone: advance)
            case .city:
                CityStepView(userID: viewModel.userID, onBack: viewModel.goBack, onDone: advance)
            case .friends:
                FriendsStepView(userID: viewModel.userID, onBack: viewModel.goBack, onDone: advance)
            case .location:
                LocationStepView(onBack: viewModel.goBack, onDone: advance)
            case .notify:
                NotifyStepView(onBack: viewModel.goBack, onDone: advance)
            case .ready:
                ReadyStepView(onDone: advance, onSearch: finishToSearch)
            }
        }
        .id(viewModel.step)
        .transition(.opacity)
        .wbAnimation(Motion.standard, value: viewModel.step)
        .background(Color.wbPaper)
    }

    private func advance() {
        if viewModel.advance() == nil {
            router.finishOnboarding()
        }
    }

    /// Finishes onboarding, then asks the shell to open Search over Feed.
    private func finishToSearch() {
        advance()
        shell?.isSearchPresented = true
    }
}

#Preview("OnboardingView") {
    OnboardingView(userID: nil, progress: OnboardingProgressStore())
        .environment(AppRouter())
}
