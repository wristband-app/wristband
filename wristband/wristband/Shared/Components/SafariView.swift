//
//  SafariView.swift
//  wristband
//
//  An in-app browser sheet (`SFSafariViewController`). Done dismisses the presenting sheet.
//  Only `https` URLs are shown (the Explore decoder drops other schemes).
//

import SafariServices
import SwiftUI

struct SafariView: UIViewControllerRepresentable {

    let url: URL
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss) }

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        private let dismiss: DismissAction

        init(dismiss: DismissAction) { self.dismiss = dismiss }

        func safariViewControllerDidFinish(_ controller: SFSafariViewController) { dismiss() }
    }
}

// MARK: - Preview

#Preview("SafariView") {
    SafariView(url: URL(string: "https://www.ticketmaster.com")!)
}
