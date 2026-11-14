//
//  Color+Tokens.swift
//  wristband
//
//  Wristband design-system colour tokens — canonical reference.
//
//  Values live in Assets.xcassets/Colors/ as named colour sets.
//  Xcode auto-generates the Swift API surface (Color.wbOrange, .wbPaper, etc.)
//  via ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS, so no
//  manual Color extension is needed here.  To change a value, edit the
//  .colorset in the asset catalog — not this file.
//
//  Token table: .pipeline/f0-design-tokens/spec.md
//
//  Light hex values and intended use:
//
//    .wbOrange      #E4410A   Primary action, unread dot, own score
//    .wbBandOrange  #E8470E   Wristband surface (ink text 4.67:1)
//                             Note: tokens.md value used; V4System has #E4410A.
//                             See spec open question 1.
//    .wbInk         #141418   Text, icons, default filled buttons
//    .wbPaper       #FFFFFF   Page background          dark: #0E0E11
//    .wbFill        #F4F4F7   Fields, quiet buttons    dark: #1C1C22
//    .wbHairline    #E9E9EE   1pt separators           dark: #2A2A30
//    .wbSecondary   #6E6E7A   Metadata, captions       dark: TBD (F12)
//    .wbOrangeText  #C43507   Orange text on paper (5.44:1 on paper)
//                             dark: TBD (F12 — only 3.54:1 on Night)
//    .wbDanger      #B02C08   Destructive text/actions (6.54:1 on paper)
//                             dark: TBD (F12)
//    .wbNight       #0E0E11   Collected and Share screens only
//                             Same value in light and dark by design.
//
//  Dark overrides that are explicitly set now (others inherit Any):
//    wbPaper, wbFill, wbHairline, wbNight
//
//  F12 must supply dark values for wbInk, wbSecondary, wbOrangeText,
//  wbDanger, and wbBandOrange that clear 4.5:1 on Night (#0E0E11).
//

import SwiftUI
