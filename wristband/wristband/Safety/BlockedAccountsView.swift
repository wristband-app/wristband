//
//  BlockedAccountsView.swift
//  wristband
//
//  Settings → Blocked accounts. Lists the people you blocked with an Unblock button each.
//  Loading / empty / error states; unblocking removes the row (and restores it with a toast
//  if the request fails).
//

import Observation
import OSLog
import SwiftUI

private let logger = Logger(subsystem: "com.wristband.wristband", category: "BlockedAccounts")

// MARK: - View model

@MainActor
@Observable
final class BlockedAccountsViewModel {

    enum LoadState: Equatable { case loading, loaded, failed }

    private(set) var state: LoadState = .loading
    private(set) var accounts: [BlockedAccount] = []
    private(set) var inFlightIDs: Set<UUID> = []
    var toast: WBToastContent?

    private let client: any SafetyClient

    init(client: (any SafetyClient)? = nil) {
        self.client = client ?? SupabaseSafetyClient.live
    }

    func load() async {
        do {
            accounts = try await client.blockedAccounts()
            state = .loaded
        } catch {
            logger.error("Loading blocked accounts failed: \(error.localizedDescription, privacy: .public)")
            if state != .loaded { state = .failed }
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    func unblock(_ account: BlockedAccount) async {
        guard !inFlightIDs.contains(account.id),
              let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        inFlightIDs.insert(account.id)
        defer { inFlightIDs.remove(account.id) }
        accounts.remove(at: index)
        do {
            try await client.unblock(account.id)
            toast = WBToastContent(message: "Unblocked \(account.name).", variant: .success)
        } catch {
            logger.error("Unblock failed: \(error.localizedDescription, privacy: .public)")
            accounts.insert(account, at: min(index, accounts.count))
            toast = WBToastContent(message: "Couldn't unblock. Try again.", variant: .error)
        }
    }
}

// MARK: - View

struct BlockedAccountsView: View {

    @State private var viewModel: BlockedAccountsViewModel

    init(viewModel: BlockedAccountsViewModel? = nil) {
        _viewModel = State(initialValue: viewModel ?? BlockedAccountsViewModel())
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
        }
        .background(Color.wbPaper)
        .navigationTitle("Blocked accounts")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await viewModel.load() }
        .wbToast(Bindable(viewModel).toast)
        .task { await viewModel.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.top, Spacing.xxl)
                .accessibilityLabel("Loading blocked accounts")
        case .failed:
            VStack(spacing: Spacing.md) {
                Text("We couldn't load your blocked accounts.")
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
                    .multilineTextAlignment(.center)
                Button("Retry") { Task { await viewModel.retry() } }
                    .buttonStyle(.wbFill)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, Spacing.xxl)
        case .loaded:
            if viewModel.accounts.isEmpty {
                Text("You haven't blocked anyone. Block someone from the ••• menu on their profile.")
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
                    .padding(.top, Spacing.md)
            } else {
                Text("They can't see your profile or wristbands, or follow you. They aren't told when you block or unblock them.")
                    .wbType(.caption)
                    .foregroundStyle(Color.wbSecondary)
                    .padding(.bottom, Spacing.sm)
                ForEach(viewModel.accounts) { account in
                    row(account)
                    Color.wbHairline.frame(height: 1)
                }
            }
        }
    }

    private func row(_ account: BlockedAccount) -> some View {
        HStack(spacing: Spacing.sm) {
            AvatarView(
                url: AvatarStorage.publicURL(path: account.avatarPath),
                initial: String(account.name.drop(while: { $0 == "@" }).prefix(1)).uppercased(),
                seed: account.id,
                diameter: 40,
                type: .avatarSmall
            )
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(account.name)
                    .wbType(.rowTitle)
                    .foregroundStyle(Color.wbInk)
                    .lineLimit(1)
                if let username = account.username, account.displayName != nil {
                    Text("@\(username)")
                        .wbType(.meta)
                        .foregroundStyle(Color.wbSecondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Unblock") { Task { await viewModel.unblock(account) } }
                .buttonStyle(.wbPill)
                .disabled(viewModel.inFlightIDs.contains(account.id))
                .accessibilityLabel("Unblock \(account.name)")
        }
        .padding(.vertical, Spacing.xs)
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Blocked · loaded") {
    NavigationStack { BlockedAccountsView(viewModel: BlockedAccountsViewModel(client: PreviewSafetyClient())) }
}
#Preview("Blocked · empty") {
    NavigationStack { BlockedAccountsView(viewModel: BlockedAccountsViewModel(client: PreviewSafetyClient(.empty))) }
}
#Preview("Blocked · failed") {
    NavigationStack { BlockedAccountsView(viewModel: BlockedAccountsViewModel(client: PreviewSafetyClient(.failing))) }
}
#Preview("Blocked · AX5") {
    NavigationStack { BlockedAccountsView(viewModel: BlockedAccountsViewModel(client: PreviewSafetyClient())) }
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
