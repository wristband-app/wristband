//
//  EmailAuthView.swift
//  wristband
//
//  Email sign-up and sign-in on one screen, with a switch between them
//  (design/v8/Account.dc.html). What you typed as your email survives the switch.
//

import SwiftUI

enum EmailAuthMode: String, CaseIterable, Identifiable {
    case new = "New here"
    case returning = "Been before"
    var id: Self { self }
    var title: String { self == .new ? "Nice to meet you." : "Welcome back." }
}

struct EmailAuthView: View {

    @Binding var path: NavigationPath
    @State private var mode: EmailAuthMode
    @State private var email = ""

    init(path: Binding<NavigationPath>, mode: EmailAuthMode = .new) {
        _path = path
        _mode = State(initialValue: mode)
    }

    var body: some View {
        ZStack {
            switch mode {
            case .new: EmailSignUpView(path: $path, mode: $mode, email: $email)
            case .returning: EmailSignInView(path: $path, mode: $mode, email: $email)
            }
        }
        .transition(.opacity)
        .wbAnimation(Motion.standard, value: mode)
        .background(Color.wbPaper)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct EmailAuthHeader: View {
    @Binding var mode: EmailAuthMode

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            Text(mode.title)
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)
            WBSegmentedControl(selection: $mode, options: EmailAuthMode.allCases, title: \.rawValue,
                               accessibilityLabel: "Do you have an account?")
        }
        .padding(.top, Spacing.sm)
    }
}

#Preview("Email · new here") {
    @Previewable @State var path = NavigationPath()
    NavigationStack(path: $path) { EmailAuthView(path: $path) }
        .environment(AuthStore(client: nil))
        .environment(AppRouter())
}

#Preview("Email · been before") {
    @Previewable @State var path = NavigationPath()
    NavigationStack(path: $path) { EmailAuthView(path: $path, mode: .returning) }
        .environment(AuthStore(client: nil))
        .environment(AppRouter())
}
