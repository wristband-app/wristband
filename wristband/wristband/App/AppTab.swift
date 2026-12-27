//
//  AppTab.swift
//  wristband
//
//  Tab identifier for the native TabView shell. Pure value type, no SwiftUI import.
//

/// Feed, Explore and Stack, in tab bar order.
enum AppTab: String, CaseIterable {

    case feed
    case explore
    case stack

    var title: String {
        switch self {
        case .feed:     return "Feed"
        case .explore:  return "Explore"
        case .stack:    return "Stack"
        }
    }

    /// The bar fills the symbol in the selected state.
    var systemImage: String {
        switch self {
        case .feed:     return "house"
        case .explore:  return "map"
        case .stack:    return "square.stack.3d.up"
        }
    }
}
