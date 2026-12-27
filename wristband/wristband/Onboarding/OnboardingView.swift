//
//  OnboardingView.swift
//  wristband
//
//  Container for the `.onboarding` route. Renders the current step and finishes to the shell.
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
            case .photo:
                PhotoStepView(userID: viewModel.userID, onDone: advance)
            case .artists:
                ArtistsStepView(userID: viewModel.userID, onBack: viewModel.goBack, onDone: advance)
            case .city:
                CityStepView(userID: viewModel.userID, onBack: viewModel.goBack, onDone: advance)
            case .friends:
                FriendsStepView(userID: viewModel.userID, onBack: viewModel.goBack, onDone: advance)
            case .ready:
                ReadyStepView(onBack: viewModel.goBack, onDone: finishToStack, onSearch: finishToSearch)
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

    /// Lands on the stack when there is one to look at, else on the feed.
    private func finishToStack(collected: Int) {
        advance()
        if collected > 0 { shell?.selectedTab = .stack }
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
