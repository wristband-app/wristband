//
//  AppTab.swift
//  wristband
//
//  Tab identifier for the native TabView shell. Pure value type, no SwiftUI import.
//

// MARK: - AppTab

/// Feed, Explore, My Shows (formerly Lineup) and Profile, in tab bar order.
enum AppTab: String, CaseIterable {

    case feed
    case explore
    case myShows
    case profile

    var title: String {
        switch self {
        case .feed:     return "Feed"
        case .explore:  return "Explore"
        case .myShows:  return "My Shows"
        case .profile:  return "Profile"
        }
    }

    /// The system fills the symbol itself in the selected state.
    var systemImage: String {
        switch self {
        case .feed:     return "safari"
        case .explore:  return "map"
        case .myShows:  return "music.note.list"
        case .profile:  return "person"
        }
    }
}
