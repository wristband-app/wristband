//
//  ExploreView.swift
//  wristband
//
//  Explore tab placeholder; content TBD.
//

import SwiftUI

// MARK: - ExploreView

struct ExploreView: View {

    var body: some View {
        Color.wbPaper
            .ignoresSafeArea()
            .navigationTitle(AppTab.explore.title)
            .toolbarTitleDisplayMode(.inline)
    }
}

// MARK: - Previews

#Preview("Explore") {
    NavigationStack { ExploreView() }
}

#Preview("Explore · AX5") {
    NavigationStack { ExploreView() }
        .environment(\.dynamicTypeSize, .accessibility5)
}
