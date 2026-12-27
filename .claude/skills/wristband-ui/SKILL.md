---
name: wristband-ui
description: Wristband v8 design system. Use whenever creating or changing any SwiftUI view, component, style, animation or copy in this app.
---

# Wristband UI (design system v8)

Wristband is a concert-logging app. The collectible is a **wristband**. This skill is the
source of truth for how every screen looks, moves, reads and sounds. Approved screens are
reproduced, never redesigned. The approved screens are `design/v8/*.dc.html`; v8 replaces v4 to v7
wherever they disagree.

## Where the values live

Use the Swift tokens in `wristband/wristband/Shared/Design/`. Typography and bundled
fonts live in `Typography.swift` and `Fonts/`. Layout and interaction tokens live in
`Spacing.swift`, `Radius.swift`, `Motion.swift` and `Haptics.swift`. Use the named
colours from the asset catalog and render collectibles with `Shared/Components/WristbandView.swift`.
Add missing tokens at the source before using them in a view.

Read the reference file for the task you're doing:

| Read | When |
|---|---|
| [tokens.md](tokens.md) | Any colour, font, spacing, radius or size. Creating or changing `Shared/Design/`. |
| [components.md](components.md) | Building or using WristbandView, the tower, show tiles, buttons, navigation, sheets, materials. |
| [motion.md](motion.md) | Any animation, transition, gesture, or haptic. |
| [accessibility.md](accessibility.md) | Every new view (VoiceOver labels, Dynamic Type, contrast) and every review. |

## Principles

1. **Every show has its own colour and pattern.** `BandStyle(eventID:)` picks one of 6 colours and
   6 patterns from the event ID, so a show looks the same on every screen and for everyone. The
   colour belongs to the show: use it for bands, tiles, pins and the show's own pages, never as
   decoration. Everything else is white, ink and one orange.
2. **One orange action per screen.** Orange filled is reserved for the action that makes a
   wristband ("I was there", "Collect wristband") and the + button. Every other primary is ink.
3. **Hairlines before cards.** Separate rows with 1pt hairlines. Reach for a card only when
   hairlines can't express the grouping.
4. **Scores are big type, never badges.** A score is a number set in the type scale, not a
   pill, chip or coloured badge.
5. **Colour never carries meaning alone.** Pair it with text, shape or an icon.

## Naming (UI, code and copy)

- The collectible is always a **wristband**: `WristbandView`, `Wristband` model, "Collect
  wristband", "Your wristbands", "No wristbands yet".
- **"Ticket"** means only real tickets someone bought on Ticketmaster ("ticket history").
  Never call a wristband a ticket, stub, badge or card in UI, identifiers or comments.

## Non-negotiable rules

- **Every wristband goes through a shared component**: `WristbandView` (flat band), `WristbandRing`
  and `WristbandThumbnail` (ring), `WristbandTower` (stack). Never hand-build one from shapes.
  Upcoming shows use `ShowTile`.
- **Fonts**: Bricolage Grotesque ExtraBold for titles and scores, Plus Jakarta Sans for everything
  else, each style `relativeTo:` a Dynamic Type style, tabular figures for numbers. Bagel Fat One is
  only for the wordmark.
- **Layout**: 4pt grid, 20pt side margins everywhere, touch targets ≥ 44pt, primary buttons
  54pt tall and bottom-anchored.
- **Surfaces**: Paper is the page. A show's own pages (event header, your wristband, Collected) flood
  with its colour, with ink text. Share, the year recap and the welcome screen sit on Ink or colour.
- **Copy**: short and friendly. No exclamation marks, emoji or em dashes.
- **Materials**: `.ultraThinMaterial` only on sticky bottom bars, with
  content scrolling underneath. Sheets are solid paper over a dimmed background. Never put
  material on material. Reduce Transparency makes materials solid.
- **Motion**: springs from `motion.md` only, interruptible, starting from the current
  on-screen value. Reduce Motion swaps them for 0.2s cross-fades.
- **Haptics**: exactly four feedbacks (land, selection, sheet/stack open, delete committed). `.selection` is for rating steps, Explore pin selection and filter chip toggles. Light impact also marks "I'm going" turning on in Explore detail. Nothing else.
- **Disabled** = fill background + secondary text. Never lower opacity.
- **Icons**: SF Symbols only.

## Building a view: checklist

1. Lay it out on the 4pt grid with spacing tokens (22–28 between sections, 8–12 in a group).
2. Use type styles from `tokens.md`; no `.font(.system(size:))`.
3. Count the orange: at most one orange action, plus the unread dot and own score.
4. Wristbands via `WristbandView` with the right variant (yours / friend / not logged).
5. Loading, empty and error states exist and follow the same rules.
6. VoiceOver: one combined element per wristband/row; labels on icon buttons.
7. Check AX5 Dynamic Type in a preview: rows grow, nothing truncates.
8. `#Preview` with representative data for each variant and state.

## Reviewing a UI diff: compliance check

Flag each as a finding, citing the rule:
- A show drawn in a colour or pattern that isn't its `BandStyle`.
- Raw hex / point size / spring / `Color.orange` instead of a token.
- A hand-built wristband, or a wristband not using the shared components.
- More than one orange action on a screen; orange used for a non-collect primary.
- Score shown as a badge; meaning carried by colour alone.
- "Ticket" used for a wristband anywhere (UI, code, comments).
- Opacity used for disabled; material on material.
- Animation that can't be interrupted, or no Reduce Motion path; a haptic not on the list.
- Missing VoiceOver label, truncation at accessibility sizes, contrast under 4.5:1.

## Decided exceptions (2026-11-14)

- **When the HTML spec (`design/v8/`) and this skill differ on a value, the spec
  wins**; add the missing token rather than approximating.
- **Text on a show colour is always Ink**, all six pass 4.5:1.
- **Orange button label is white**, as in the spec (4.15:1, an accepted exception).
- **MVP is light mode only.** Lock the app to light appearance until F12 picks dark values
  for Ink, Secondary, Orange text, Danger and the oranges.
- **Ticketmaster blue `#026CDF`** is allowed only on the Ticketmaster import row (brand mark).
- **Avatar pastels** are tokens (see tokens.md), used only for initials avatars.
