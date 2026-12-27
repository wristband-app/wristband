//
//  FloatingTabBar.swift
//  wristband
//
//  Three tabs in a floating pill with a separate orange + beside it (design/v8). Custom because
//  the iOS 27 SDK draws a search-role tab inside the system bar's capsule, never apart (#144).
//
//  Each tab's root screen carries its own bar, so pushing a detail covers it and swiping back
//  uncovers it with no show/hide state to keep in step.
//

import SwiftUI

struct FloatingTabBar: View {

    @Bindable var shell: AppShell
    @Namespace private var pill
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let height: CGFloat = 64

    var body: some View {
        HStack(spacing: Spacing.sm) {
            HStack(spacing: 0) {
                ForEach(AppTab.allCases, id: \.self) { tabButton($0) }
            }
            .padding(5)
            .frame(height: height)
            .background {
                Capsule().fill(Color.wbPaper)
                    .shadow(color: .wbInk.opacity(0.16), radius: 15, y: 8)
            }
            .overlay { Capsule().strokeBorder(Color.wbInk.opacity(0.05), lineWidth: 1) }
            .wbAnimation(Motion.flick, value: shell.selectedTab)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isTabBar)

            Button { shell.isSearchPresented = true } label: {
                Image(systemName: "plus")
                    .font(.wbPlusIcon)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1) // stays inside its circle
                    .foregroundStyle(.white)
                    .wbMotionRotation(shell.isSearchPresented ? 90 : 0)
                    .wbAnimation(Motion.arrival, value: shell.isSearchPresented)
                    .frame(width: height, height: height)
                    .background {
                        Circle().fill(Color.wbOrange)
                            .shadow(color: .wbOrange.opacity(0.32), radius: 12, y: 8)
                    }
                    .contentShape(.circle)
            }
            .buttonStyle(.wbPress)
            .accessibilityLabel("Log a show")
            .accessibilityHint("Opens event search")
            .accessibilityShowsLargeContentViewer { Label("Log a show", systemImage: "plus") }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.xs)
    }

    private func tabButton(_ tab: AppTab) -> some View {
        let isSelected = tab == shell.selectedTab
        return Button { shell.selectedTab = tab } label: {
            VStack(spacing: 1) {
                Image(systemName: tab.systemImage)
                    .font(isSelected ? .wbTabIconSelected : .wbTabIcon)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility3) // the most the bar can hold
                    .symbolVariant(isSelected ? .fill : .none)
                    .symbolEffect(.bounce, value: isSelected)
                    .frame(minHeight: 30) // keeps the three labels on one line
                // The bar can't grow with the text, so the largest sizes use the long-press viewer.
                if !dynamicTypeSize.isAccessibilitySize {
                    Text(tab.title)
                        .wbType(.shareAction)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .fixedSize()
                }
            }
            .foregroundStyle(isSelected ? Color.wbInk : Color.wbInkMuted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isSelected {
                    Capsule().fill(Color.wbFill).matchedGeometryEffect(id: "selected", in: pill)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Label(tab.title, systemImage: tab.systemImage) }
    }
}

extension View {
    /// Puts the tab bar under a tab's root screen and reserves room for it.
    func floatingTabBar(isHidden: Bool = false) -> some View {
        modifier(FloatingTabBarModifier(isHidden: isHidden))
    }
}

private struct FloatingTabBarModifier: ViewModifier {
    let isHidden: Bool
    @Environment(AppShell.self) private var shell: AppShell?
    /// A bottom inset rides up on the keyboard; the system bar would stay behind it.
    @State private var isKeyboardUp = false

    func body(content: Content) -> some View {
        content
            .toolbarVisibility(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let shell, !isHidden, !isKeyboardUp {
                    FloatingTabBar(shell: shell).transition(.opacity)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                isKeyboardUp = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                isKeyboardUp = false
            }
    }
}

#Preview("Tab bar") {
    Color.wbPaper.floatingTabBar().environment(AppShell())
}

#Preview("Tab bar · AX5") {
    Color.wbPaper.floatingTabBar().environment(AppShell()).environment(\.dynamicTypeSize, .accessibility5)
}
