//
//  AvatarImage.swift
//  wristband
//
//  F9-02b: turns a picked photo into a 512 px square JPEG (quality 0.8) with no metadata.
//  The work is `ResizedJPEG`, shared with wristband photos.
//

import Foundation

nonisolated enum AvatarImage {

    typealias Failure = ResizedJPEG.Failure

    static let maxPixel = 512
    static let maxBytes = 1_000_000

    static func jpeg(from data: Data) throws -> Data {
        try ResizedJPEG.make(from: data, maxPixel: maxPixel, squareCrop: true, maxBytes: maxBytes)
    }
}
