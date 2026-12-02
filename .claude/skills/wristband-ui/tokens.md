# Tokens

The values below are the spec. Implement them once in `wristband/wristband/Shared/Design/`
and reference the Swift names from then on. The Swift names below are the proposed
names; once `Shared/Design/` exists, the code is authoritative. Colours go in `Assets.xcassets` as named colour
sets with Any/Dark appearances, exposed as `Color` statics.

## Colour

| Token (Swift) | Light | Dark | Use |
|---|---|---|---|
| `.wbOrange` | `#E4410A` | TBD | The one primary action on Event / Log / Collected. Unread dot. Own score. |
| `.wbBandOrange` | `#E4410A` | TBD | Surface of the user's own wristbands. Ink text on it is 4.43:1, which is below 4.5:1 AA for small text; the user accepted this as a design exception, matching the white-on-orange button exception. |
| `.wbInk` | `#141418` | TBD | Text, icons, default filled buttons, friends' wristbands. |
| `.wbPaper` | `#FFFFFF` | `#0E0E11` | Page background. |
| `.wbFill` | `#F4F4F7` | `#1C1C22` | Fields, quiet buttons, segmented tracks, disabled buttons. |
| `.wbHairline` | `#E9E9EE` | `#2A2A30` | 1pt separators. |
| `.wbSecondary` | `#6E6E7A` | TBD | Metadata, captions, overlines, disabled text. |
| `.wbOrangeText` | `#C43507` | TBD | Links and orange text on paper (5.44:1). |
| `.wbDanger` | `#B02C08` | TBD | Destructive text and actions (6.54:1 on paper). |
| `.wbNight` | `#0E0E11` | `#0E0E11` | Collected and Share screens only. |
| `.wbTicketmaster` | `#026CDF` | — | Ticketmaster import row only (brand). |
| `.wbAvatar1…4` | `#FFE3D6` `#E3E8FF` `#DDF5EC` `#F3E3FF` | — | Initials avatar backgrounds only, picked by a stable hash of the user id. |
| `.wbToastAction` | `#FF8A5C` | — | Toast action label on ink (V4States line 134). 7.9:1 on Ink. |
| `.wbTabInactive` | `#5C5C68` | — | Unselected tab label and icon foreground. Added F0-06 to match V4Home line 124 (colour: #5C5C68; lighter than wbSecondary #6E6E7A). |

Rules:
- Text on Orange `#E4410A` never passes 4.5:1 (ink 4.43, white 4.15). Use Band orange for
  wristband surfaces. The orange button's label colour is an **open item**; don't pick one.
- **MVP is light-only** (app locked to light appearance); dark values come in F12.
- Dark values marked TBD must reach ≥ 4.5:1 on `#0E0E11` (Secondary `#6E6E7A` is only
  3.83:1, Orange text `#C43507` only 3.54:1). Ask before choosing values.

## Type

Plus Jakarta Sans (bundled; register in Info.plist `UIAppFonts`). Every style is built with
`Font.custom(_:size:relativeTo:)` and uses tabular figures (`.monospacedDigit()`).
Line height = leading; apply with `.lineSpacing(lineHeight - size)` or a text style helper.

| Token | Size / line | Weight | Tracking | relativeTo | Notes |
|---|---|---|---|---|---|
| `.wbDisplay` | 44 / 46 | ExtraBold | -1.6 | `.largeTitle` | Scores, hero numbers |
| `.wbLargeTitle` | 34 / 38 | ExtraBold | -1.1 | `.largeTitle` | Screen titles |
| `.wbTitle` | 20 / 24 | ExtraBold | -0.4 | `.title3` | Section titles |
| `.wbHeadline` | 16 / 22 | Bold | 0 | `.headline` | Row titles, button labels |
| `.wbBody` | 15 / 22 | Medium | 0 | `.body` | Body copy |
| `.wbCaption` | 13 / 18 | Medium | 0 | `.footnote` | Metadata; colour Secondary |
| `.wbOverline` | 11 / 14 | ExtraBold | +1.2 | `.caption2` | Uppercase; colour Secondary |
| `.wbRowTitle` | 14 / 18 | ExtraBold | +0.3 | `.subheadline` | Row wristband name (uppercase) |
| `.wbHeroDay` | 30 / 30 | ExtraBold | -0.5 | `.title` | Hero wristband day digits |
| `.wbMeta` | 13 / 18 | SemiBold | 0 | `.footnote` | Counts, wristband venue line, metadata in SemiBold per spec |
| `.wbStubMonth` | 9 / 12 | ExtraBold | +1.2 | `.caption2` | Row stub month (uppercase, e.g. "NOV"). Added F0-04 to match V4System lines 66/77/88 (letter-spacing: 1.2px). |
| `.wbStubDay` | 20 / 20 | ExtraBold | -0.5 | `.title3` | Row wristband stub day digits. Added F0-04 to match V4System line 66. |
| `.wbTileDay` | 16 / 16 | ExtraBold | 0 | `.headline` | DateTile day digits (ExtraBold vs .wbHeadline Bold). Added F0-04 to match V4System line 98. |
| `.wbHeroName` | 19 / 22 | ExtraBold | -0.1 | `.title3` | Hero wristband event name. Added F0-04 to match V4System line 58 (19pt vs .wbTitle 20pt). |
| `.wbTileMonth` | 9 / 12 | ExtraBold | +1.0 | `.caption2` | DateTile month (uppercase, e.g. "JUL"). Added F0-04 correction; V4System line 98 uses letter-spacing: 1px, distinct from row stubMonth 1.2px. |
| `.wbRowScore` | 15 / 15 | ExtraBold | 0 | `.body` | Row wristband score digit inside the ring. Added F0-04 correction to match V4System line 72 (15px weight 800, normal tracking). |
| `.wbHeroScore` | 20 / 20 | ExtraBold | 0 | `.title3` | Hero wristband score digit inside the ring. Added F0-04 correction to match V4System line 59 (20px weight 800, normal tracking). |
| `.wbSerial` | 9 / 12 | ExtraBold | +1.4 | `.caption2` | Hero serial label "NO. XXXX". Added F0-04 correction to match V4System line 58 (9px weight 800, letter-spacing: 1.4px; .wbOverline was 11px +1.2). |
| `.wbHeroVenue` | 12 / 16 | SemiBold | 0 | `.caption` | Hero wristband venue · year subtitle. Added F0-04 correction to match V4System line 58 (12px weight 600; .wbMeta was 13px). |
| `.wbRowVenue` | 11 / 14 | SemiBold | 0 | `.caption2` | Row wristband venue · year subtitle. Added F0-04 correction to match V4System lines 71/82/93 (11px weight 600; .wbMeta was 13px). |
| `.wbTabLabelSelected` | 11 / 14 | ExtraBold | 0 | `.caption2` | Selected tab label. Added F0-06 to match V4Home line 124 (font-weight: 800). |
| `.wbTabLabel` | 11 / 14 | SemiBold | 0 | `.caption2` | Unselected tab label. Added F0-06 to match V4Home line 124 (font-weight: 600). |
| `.wbArtistMonogram` | 26 / 26 | ExtraBold | -0.5 | `.title2` | Artist disc monogram (white). Added F9-03 to match V4Artists. |
| `.wbArtistLabel` | 13 / 16 | Bold | 0 | `.footnote` | Artist disc label. Added F9-03 to match V4Artists (13px weight 700). |
| `.wbPinLabel` | 12 / 16 | ExtraBold | 0 | `.caption` | Explore map pin label (start time, selected name). Added for the Explore map to match V6ExploreEvent line 162 (12px weight 800). |
| `.wbExploreCardTitle` | 18 / 24 | ExtraBold | -0.3 | `.headline` | Explore event card title (V6Explore). |
| `.wbExploreDateMonth` | 12 / 16 | ExtraBold | +0.8 | `.caption` | Explore card date chip month, uppercase. |
| `.wbExploreDateDay` | 15 / 20 | ExtraBold | 0 | `.body` | Explore card date chip day. |
| `.wbExploreSort` | 15 / 20 | SemiBold | 0 | `.body` | Explore sort menu label. |
| `.wbExploreRow` | 15 / 20 | SemiBold | 0 | `.body` | Explore event detail row titles. |

The spec also uses SemiBold (600); bundle it. Check exact sizes/tracking against the
spec file the ticket names: the spec wins.

Bagel Fat One: the wordmark only. Never for headings or numbers.

## Spacing

4pt grid. Allowed values: **4, 8, 12, 16, 20, 24, 32**.

| Token | Value |
|---|---|
| `Spacing.xxs` | 4 |
| `Spacing.xs` | 8 |
| `Spacing.sm` | 12 |
| `Spacing.md` | 16 |
| `Spacing.lg` | 20 (side margins, everywhere) |
| `Spacing.xl` | 24 |
| `Spacing.xxl` | 32 |

- Between sections: 22–28 (use 24 unless a reference says otherwise).
- Inside a group: 8–12.

## Radii

| Token | Value | Use |
|---|---|---|
| `Radius.row` | 10 | Row-size wristband, date tile |
| `Radius.chip` | 10 | Explore filter chips, Friends going badge |
| `Radius.field` | 12 | Text fields |
| `Radius.hero` | 14 | Hero-size wristband |
| `Radius.poster` | 16 | Posters / artwork |
| `Radius.sheet` | 28 | Sheets |
| capsule | full | Buttons, chips |

Use `.continuous` corner style.

## Sizes

| Token | Value |
|---|---|
| Min touch target | 44 (`Spacing.touchTarget`) |
| Primary button height | 54 (bottom-anchored) |
| Row action pill height | 36 (hit area padded to 44) |
| Wristband row height | 56 (stub 52) |
| Wristband hero height | 96 (stub 68) |
| DateTile | 44 |
| Hairline | 1pt |
| Score ring stroke | 1.5 |
