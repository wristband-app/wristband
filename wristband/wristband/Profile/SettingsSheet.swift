//
//  SettingsSheet.swift
//  wristband
//
//  Settings (A10 → launch). Opened from Profile.
//    Account: Notifications (status; opens iOS Settings, or asks if never asked),
//             Blocked accounts, Download my data.
//    About:   Terms of Use, Privacy Policy, Contact & support (the wristband-web site), Photo credits (Wikimedia Commons).
//    Then Sign out and Delete account (F10-05a), and the app version.
//
//  Reads AuthStore and AppRouter from the environment so the caller only presents the sheet.
//  Solid `.wbPaper` sheet over the system-dimmed background — no material.
//

import SwiftUI
import UserNotifications

// MARK: - SettingsSheet

struct SettingsSheet: View {

    @Environment(AuthStore.self) private var auth
    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    /// Passed through to the Delete account sheet for its body copy; nil when unknown.
    let wristbandCount: Int?
    private let exporter: any DataExporting

    @State private var showDelete = false
    @State private var notificationStatus: UNAuthorizationStatus?
    @State private var export: ExportState = .idle

    enum ExportState: Equatable {
        case idle, working, ready(URL), failed
    }

    init(wristbandCount: Int? = nil, exporter: (any DataExporting)? = nil) {
        self.wristbandCount = wristbandCount
        self.exporter = exporter ?? SupabaseDataExporter.live
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    sectionHeader("Account")
                    NavigationLink {
                        AccountSettingsView()
                    } label: {
                        SettingsRowLabel(
                            title: "Email and password",
                            systemImage: "person.badge.key",
                            showsChevron: true
                        )
                    }
                    .buttonStyle(.plain)
                    divider
                    notificationsRow
                    divider
                    NavigationLink {
                        GenrePreferencesView()
                    } label: {
                        SettingsRowLabel(title: "Music genres", systemImage: "music.note.list", showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    divider
                    NavigationLink {
                        BlockedAccountsView()
                    } label: {
                        SettingsRowLabel(title: "Blocked accounts", systemImage: "hand.raised", showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    divider
                    exportRow
                    divider
                    SettingsRowLabel(title: "Import past shows", systemImage: "ticket", value: "Soon")
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Import past shows from Ticketmaster. Not available yet.")

                    sectionHeader("About")
                    linkRow("Terms of Use", systemImage: "doc.text", url: LegalLinks.terms)
                    divider
                    linkRow("Privacy Policy", systemImage: "lock.shield", url: LegalLinks.privacy)
                    divider
                    linkRow("Contact & support", systemImage: "envelope", url: LegalLinks.support)
                    divider
                    linkRow("Photo credits", systemImage: "camera", url: LegalLinks.photoCredits, value: "Wikimedia")
                        .accessibilityHint("Artist photos come from Wikimedia Commons under the licence shown with each photo. Opens Wikimedia Commons.")

                    sectionHeader("")
                    Button {
                        Task { await auth.signOut(router: router) }
                    } label: {
                        DangerRowLabel(title: "Sign out")
                    }
                    .disabled(auth.isLoading)
                    divider
                    Button {
                        showDelete = true
                    } label: {
                        DangerRowLabel(title: "Delete account")
                    }
                    .disabled(auth.isLoading)

                    Text(Self.versionLine)
                        .wbType(.caption)
                        .foregroundStyle(Color.wbSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.xl)
                        .padding(.bottom, Spacing.lg)
                }
            }
            .background(Color.wbPaper)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showDelete) { DeleteAccountSheet(username: auth.currentUsername, wristbandCount: wristbandCount) }
        // Fire only on false -> true (sheet opening), as ProfileView does for Settings.
        .sensoryFeedback(Haptics.sheetOpen(), trigger: showDelete) { _, new in new }
        .task { await refreshNotificationStatus() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refreshNotificationStatus() } }
        }
    }

    // MARK: Rows

    private var notificationsRow: some View {
        Button {
            Task { await notificationsTapped() }
        } label: {
            SettingsRowLabel(title: "Notifications", systemImage: "bell", value: notificationValue)
        }
        .buttonStyle(.plain)
        .accessibilityHint(notificationStatus == .notDetermined
                           ? "Asks to send you notifications."
                           : "Opens Wristband's notification settings.")
    }

    private var notificationValue: String? {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral: "On"
        case .denied: "Off"
        case .notDetermined: "Not set"
        default: nil
        }
    }

    @ViewBuilder
    private var exportRow: some View {
        switch export {
        case .idle, .failed:
            Button {
                Task { await runExport() }
            } label: {
                SettingsRowLabel(
                    title: "Download my data",
                    systemImage: "arrow.down.doc",
                    value: export == .failed ? "Couldn't export. Try again" : nil
                )
            }
            .buttonStyle(.plain)
            .accessibilityHint("Creates a file with everything Wristband stores about you.")
        case .working:
            HStack(spacing: Spacing.sm) {
                ProgressView().tint(.wbSecondary)
                Text("Preparing your data…")
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, Spacing.lg)
        case .ready(let url):
            ShareLink(item: url) {
                SettingsRowLabel(title: "Save or share your data file", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.plain)
        }
    }

    private func linkRow(_ title: String, systemImage: String, url: URL, value: String? = nil) -> some View {
        Button {
            openURL(url)
        } label: {
            SettingsRowLabel(title: title, systemImage: systemImage, value: value, showsExternal: true)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isLink)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .wbType(.overline)
            .foregroundStyle(Color.wbSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.xl)
            .padding(.bottom, Spacing.xs)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHidden(title.isEmpty)
    }

    private var divider: some View {
        Color.wbHairline.frame(height: 1).padding(.leading, Spacing.lg)
    }

    // MARK: Actions

    private func refreshNotificationStatus() async {
        notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func notificationsTapped() async {
        if notificationStatus == .notDetermined {
            if (try? await SystemNotificationPermission().requestAuthorization()) == true {
                await PushRegistrar.shared.registerIfAuthorized()
            }
            await refreshNotificationStatus()
        } else if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            openURL(url)
        }
    }

    private func runExport() async {
        export = .working
        do {
            let data = try await exporter.exportMyData()
            export = .ready(try DataExportFile.write(data))
        } catch {
            export = .failed
        }
    }

    private static var versionLine: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Wristband \(version) (\(build))"
    }
}

// MARK: - Row labels

/// A regular Settings row: icon, title, optional trailing value / chevron / external-link mark.
private struct SettingsRowLabel: View {
    let title: String
    let systemImage: String
    var value: String? = nil
    var showsChevron = false
    var showsExternal = false

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: systemImage)
                .foregroundStyle(Color.wbInk)
                .frame(minWidth: 24)
                .accessibilityHidden(true)
            Text(title)
                .wbType(.body)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let value {
                Text(value)
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
                    .multilineTextAlignment(.trailing)
            }
            if showsChevron || showsExternal {
                Image(systemName: showsExternal ? "arrow.up.right" : "chevron.right")
                    .imageScale(.small)
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.horizontal, Spacing.lg)
        .contentShape(Rectangle())
    }
}

/// Label for a danger row (Sign out, Delete account). Reads `.isEnabled` to apply the design-system
/// disabled rule (fill background + secondary text; never opacity).
private struct DangerRowLabel: View {

    @Environment(\.isEnabled) private var isEnabled

    var title: String

    var body: some View {
        Text(title)
            .wbType(.body)
            .foregroundStyle(isEnabled ? Color.wbDanger : Color.wbSecondary)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, Spacing.lg)
            .background(isEnabled ? Color.clear : Color.wbFill)
    }
}

// MARK: - Previews

#if DEBUG
#Preview("SettingsSheet — Default") {
    Color.wbPaper
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            SettingsSheet(exporter: PreviewDataExporter())
                .environment(AuthStore(client: nil))
                .environment(AppRouter())
        }
}

#Preview("SettingsSheet — export fails") {
    Color.wbPaper
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            SettingsSheet(exporter: PreviewDataExporter(fails: true))
                .environment(AuthStore(client: nil))
                .environment(AppRouter())
        }
}

#Preview("SettingsSheet — AX5") {
    Color.wbPaper
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            SettingsSheet(exporter: PreviewDataExporter())
                .environment(AuthStore(client: nil))
                .environment(AppRouter())
                .environment(\.dynamicTypeSize, .accessibility5)
        }
}
#endif
