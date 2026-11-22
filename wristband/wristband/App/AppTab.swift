//
//  AppTab.swift
//  wristband
//
//  Tab identifier for the native TabView shell. Pure value type, no SwiftUI import.
//

// MARK: - AppTab

/// Discover (formerly Feed), Explore, My Shows (formerly Lineup) and Profile, plus `.log`: the
/// system search-role slot. `.log` is an action, never a selected tab.
enum AppTab: String, CaseIterable {

    case discover
    case explore
    case myShows
    case profile
    case log

    var title: String {
        switch self {
        case .discover: return "Discover"
        case .explore:  return "Explore"
        case .myShows:  return "My Shows"
        case .profile:  return "Profile"
        case .log:      return "Log a show"
        }
    }

    /// The system fills the symbol itself in the selected state.
    var systemImage: String {
        switch self {
        case .discover: return "safari"
        case .explore:  return "map"
        case .myShows:  return "music.note.list"
        case .profile:  return "person"
        case .log:      return "plus"
        }
    }
}
