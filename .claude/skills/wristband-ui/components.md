# Components

## WristbandView

One component, `wristband/wristband/Shared/Components/WristbandView.swift`. Never hand-build a
wristband anywhere else.

### API shape

```swift
WristbandView(wristband: Wristband, size: .row | .hero, variant: .yours | .friend | .notLogged)
```
`Wristband` carries: artist/event name, venue, date, optional score (1–10), optional serial number.

### Sizes

| | Row | Hero |
|---|---|---|
| Height | 56 | 96 |
| Corner radius | 10 | 14 |
| Date stub width | 52 | 68 |
| Extras | none | serial "NO. 0024" + small barcode |

Heights are minimums: at accessibility text sizes the row grows; it never truncates.

### Anatomy (leading → trailing)

1. **Date stub**: month (MON, Overline style, uppercase) over day (DD, Title or Display for
   hero), tabular figures.
2. **Perforation**: a dashed vertical line, with two half-circle notches at top and bottom
   cut out in the **page colour** (Paper, or Night on Collected/Share).
3. **Body**: name uppercase ExtraBold (Headline size for row, Title for hero), then
   "Venue · Year" (Caption).
4. **Score**: the number inside a 1.5pt outlined circle. It's big type, not a badge.
   Hidden for `.notLogged`.

### Variants

| Variant | Surface | Text / stroke | Score |
|---|---|---|---|
| `.yours` | Band orange `#E4410A` | Ink | shown |
| `.friend` | Ink `#141418` | White | shown |
| `.notLogged` | Paper + 1pt Hairline outline | Ink / Secondary | none |

### Accessibility

One combined element (`.accessibilityElement(children: .ignore)` + explicit label):
- Yours: "Your wristband. Night Fever, Rogers Place, November 7 2026. Rated 9 out of 10."
- Friend: "Sam's wristband. …" (owner's name first).
- Not logged: "Not logged yet. Night Fever, Rogers Place, November 7 2026."
The serial number and barcode are decorative (hidden from VoiceOver).

## DateTile

The 44pt date stub on its own (MON over DD, radius 10). For dense lists: Search, Lineup,
Tour. Same accessibility rule: it's part of its row's combined label, not its own element.

## Buttons

| Style | Look | Use |
|---|---|---|
| Ink filled | Ink background, white label, capsule | Default primary |
| Orange filled | Orange background, **white** label, capsule | **Only** the action that makes a wristband: "I was there", "Collect wristband". White label is a known 4.15:1 exception (see accessibility.md). Exception (V6ExploreEvent, 2026-12-02): Explore's "I'm going" is orange filled, a 50pt capsule. |
| Fill | Fill background, ink label | Secondary |
| Text | No background, Orange text (links) or ink | Tertiary |
| Pill | 36pt capsule, Headline label | Row actions: Log, Follow |

- Primary buttons are 54pt tall, full width inside the 20pt margins, bottom-anchored.
- Press: scale 0.97 on touch-down over 100ms, back on release (a `ButtonStyle` using
  `configuration.isPressed`). Under Reduce Motion, no scale.
- Disabled: Fill background + Secondary text. **Never** reduce opacity.
- One `ButtonStyle` per row in this table, in `Shared/Components/`.

## Rows and lists

- Rows separated by 1pt Hairline inset to the 20pt margin. Use hairlines before cards.
- Scores in rows use type (Title/Display), never badges.

## Navigation

- The native system `TabView` (Liquid Glass bar) with four tabs: **Feed, Explore, My Shows, Profile**. Each tab owns its own `NavigationStack`. No minimize-on-scroll. No `+` in the bar (#144): Search opens from in-screen entry points (search bar, empty states, "Log a show" buttons). Don't hand-build a tab bar.
- The bar is hidden on Event detail and Wristband detail (`.toolbarVisibility(.hidden, for: .tabBar)`).
- **Log** is a `.sheet` at `.large` detent.
- **Collected** is a `.fullScreenCover` on Night.
- Share is also on Night.

## Materials

- `.ultraThinMaterial` on the tab bar and sticky bottom bars only, with content scrolling
  underneath.
- Sheets: solid Paper over the system dimmed background. No material.
- Never material on material.
- `accessibilityReduceTransparency` → use solid Paper (or Night) instead of material.

## Fields and segmented controls

- Fields: Fill background, radius 12, Body text, 44pt minimum height.
- Segmented tracks: Fill track, capsule.
