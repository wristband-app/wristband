//
//  AppTab.swift
//  wristband
//
//  Tab identifier for the app shell. Pure value type — no SwiftUI import.
//  Labels and SF Symbol names from V4Home.dc.html line 124.
//

// MARK: - AppTab

/// The three permanent tabs in the floating pill tab bar.
///
/// Source: V4Home.dc.html line 124 (anchor labels and SVG icon paths).
enum AppTab: String, CaseIterable, Identifiable {

    case feed
    case lineup
    case profile

    var id: String { rawValue }

    /// Localised display label for the tab. Exact strings per V4Home.dc.html line 124.
    var title: String {
        switch self {
        case .feed:    return "Feed"
        case .lineup:  return "Lineup"
        case .profile: return "Profile"
        }
    }

    /// SF Symbol name to show when this tab is selected.
    ///
    /// For tabs that have a `.fill` variant, the filled symbol is used in the selected state.
    /// `list.number` has no fill variant; weight is swapped by the renderer instead.
    /// Source: V4Home.dc.html line 124 SVG icons.
    var symbolSelected: String {
        switch self {
        case .feed:    return "house.fill"
        case .lineup:  return "list.number"
        case .profile: return "person.fill"
        }
    }

    /// SF Symbol name to show when this tab is unselected.
    var symbolUnselected: String {
        switch self {
        case .feed:    return "house"
        case .lineup:  return "list.number"
        case .profile: return "person"
        }
    }
}
