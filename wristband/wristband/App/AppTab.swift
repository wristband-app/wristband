//
//  AppTab.swift
//  wristband
//
//  Tab identifier for the native TabView shell. Pure value type, no SwiftUI import.
//

/// Feed, Explore and Stack, then the separate + that opens Search.
enum AppTab: String, CaseIterable {

    case feed
    case explore
    case stack
    case log

    var title: String {
        switch self {
        case .feed:     return "Feed"
        case .explore:  return "Explore"
        case .stack:    return "Stack"
        case .log:      return "Log a show"
        }
    }

    /// The system fills the symbol itself in the selected state.
    var systemImage: String {
        switch self {
        case .feed:     return "house"
        case .explore:  return "map"
        case .stack:    return "square.stack.3d.up"
        case .log:      return "plus"
        }
    }
}
