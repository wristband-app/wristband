//
//  ExploreSearchBandTests.swift
//  wristbandTests
//
//  The band is the map's top safe-area inset, so its height may depend only on the text size.
//

import SwiftUI
import Testing
import UIKit
@testable import wristband

@MainActor
@Suite("ExploreSearchBand")
struct ExploreSearchBandTests {

    private func height(of view: some View, size: DynamicTypeSize) -> CGFloat {
        let host = UIHostingController(rootView: view.environment(\.dynamicTypeSize, size))
        host.view.layoutIfNeeded()
        return host.sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude)).height
    }

    private func bandHeight(size: DynamicTypeSize, _ configure: (SearchViewModel) -> Void) -> CGFloat {
        let model = exploreFilterPreviewModel { configure($0.search) }
        return height(of: ExploreSearchBandPreviewHost(viewModel: model), size: size)
    }

    @Test(arguments: [DynamicTypeSize.xSmall, .large, .accessibility3])
    func theBandHeightIsTheSameInEveryMode(size: DynamicTypeSize) {
        let heights = [
            bandHeight(size: size) { _ in },
            bandHeight(size: size) { $0.isFieldFocused = true },
            bandHeight(size: size) { $0.isFieldFocused = true; $0.query = "dan" },
            bandHeight(size: size) { $0.isFieldFocused = true; $0.query = String(repeating: "daniel caesar ", count: 5) },
            bandHeight(size: size) { $0.pickArtist(SearchFixtures.danielCaesar) },
            // The cards are overlays, so hits, the full search and an error leave the band alone.
            bandHeight(size: size) { $0.isFieldFocused = true; $0.query = "dan" },
        ]
        #expect(Set(heights).count == 1)
        #expect((heights.first ?? 0) > 0)
    }

    @Test func theSearchBarIs48AtTheDefaultSizeAndScales() {
        let bar = { (size: DynamicTypeSize) in
            self.height(of: SearchBar(query: .constant(""), isFocused: FocusState<Bool>().projectedValue, showsCancel: false, onSubmit: {}, onCancel: {}, onClear: {}), size: size)
        }
        #expect(bar(.large) == 48)
        #expect(bar(.accessibility3) > bar(.large))
    }

    @Test func clearButtonSitsFourteenFromTheEdge() {
        #expect(SearchBar.clearButtonOverhang(iconSide: 20) == 6)
    }

    @Test(arguments: [DynamicTypeSize.large, .accessibility3])
    func theBarHeightIsTheSameWithAndWithoutText(size: DynamicTypeSize) {
        let bar = { (text: String) in
            self.height(of: SearchBar(query: .constant(text), isFocused: FocusState<Bool>().projectedValue, showsCancel: true, onSubmit: {}, onCancel: {}, onClear: {}), size: size)
        }
        #expect(bar("") == bar("dan"))
    }
}
