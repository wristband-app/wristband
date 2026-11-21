//
//  StickerKeyline.swift
//  wristband
//
//  A tight dark keyline for white share-export elements, so they stay legible when the
//  transparent PNG lands on a light photo or Photos' light viewer (F8-01).
//  Not for the wristband band or the orange score digit.
//

import SwiftUI

extension View {
    func wbStickerKeyline() -> some View {
        shadow(color: Color.wbInk.opacity(0.45), radius: 1, x: 0, y: 0)
    }
}
