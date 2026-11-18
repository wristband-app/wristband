//
//  LogOutcome.swift
//  wristband
//
//  Result of a collect attempt (F4-02). Consumed by EventDetailViewModel;
//  F4-03 will inspect it to decide whether to show the Reveal animation.
//

import Foundation

/// The result of a wristband-collect attempt.
enum LogOutcome: Sendable, Equatable {
    /// The write succeeded on the live network.
    case posted
    /// The write was deferred to the SwiftData offline queue.
    case queued
}
