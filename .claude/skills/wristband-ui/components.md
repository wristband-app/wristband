# Components

## Bands

Never hand-build a wristband. All of these take a `BandStyle`, which comes from the event ID.

| Component | Look | Use |
|---|---|---|
| `WristbandView(wristband:size:variant:)` | Flat band: white date disc, name and venue, pattern, score in the hole | Rows (`.row`), the log sheet and shares (`.hero`) |
| `WristbandRing` | The band as a loop, drawn in perspective | The wristband page, stickers |
| `WristbandThumbnail(style:size:pageColor:)` | A small ring | Rows, the podium, avatars of shows |
| `WristbandTower(bands:…)` | A stack of rings that drop in | Stack, Friend, Collected, Welcome, recap. A nil style is a ghost band |
| `EmptyTower` | Ghost bands | Empty and loading states |
| `ShowTile(event:)` | Square of the show's pattern with the date in a disc; in Explore the artist's photo, with the date in a disc of the show's colour | Upcoming shows |
| `SkeletonRows`, `SkeletonBar`, `.wbSkeleton(_:)` | Pulsing grey placeholders | Every content load. Spinners are only for an action in progress (sending, saving) |
| `ShowHero` | Full-width header in the show's colour | Event and artist pages |
| `BandPattern(pattern:scale:)` | Just the pattern | Large areas |

`WristbandView` variants: `.yours` and `.friend` show a score, `.notLogged` never does. Ownership is
said in the label ("Sam's wristband"), not by colour: a show has one colour for everybody.

Heights are minimums: at accessibility text sizes rows grow and stack; they never truncate.

### Accessibility

One combined element (`.accessibilityElement(children: .ignore)` + explicit label):
- Yours: "Your wristband. Night Fever, Rogers Place, November 7 2026. Rated 9 out of 10."
- Friend: "Sam's wristband. …" (owner's name first).
- Not logged: "Not logged yet. Night Fever, Rogers Place, November 7 2026."
The serial number and barcode are decorative (hidden from VoiceOver).

## Buttons

| Style | Look | Use |
|---|---|---|
| Ink filled | Ink background, white label, capsule | Default primary |
| Orange filled | Orange background, **white** label, capsule | **Only** the action that makes a wristband: "I was there", "Collect wristband". White label is a known 4.15:1 exception (see accessibility.md). The + button is the only other orange control. Exception (V6ExploreEvent, 2026-12-02): Explore's "I'm going" is orange filled, a 50pt capsule. |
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

## Feed posts

- Photo first, edge to edge at 4:5, with the band over the photo's lower edge on a 4pt white edge.
  Order: who and venue, photos, band (city and year, since the venue is above), actions, note.
- No photo: the note moves above the band, in `.noteBody`.
- Posts are split by `FeedPostDivider` (8pt, full width). Lists elsewhere keep 1pt hairlines.

## Navigation

- The tab bar is the native Liquid Glass one (`RootView`): **Feed, Explore, Stack**, with a separate **+**
  beside it that opens Search to log a show. Never draw a custom bar. Each tab owns its `NavigationStack`.
- Stack is your profile and your shows in one place (Ranked first, then Shows). Activity is the bell in Feed.
- The bar is hidden on Event detail and Wristband detail (`.toolbarVisibility(.hidden, for: .tabBar)`).
- **Log** is a `.sheet` at `.large` detent.
- **Collected** is a `.fullScreenCover` in the show's colour. A tied score asks **Versus** first.
- Share is a `.fullScreenCover`.

## Materials

- `.ultraThinMaterial` on sticky bottom bars only, with content scrolling
  underneath.
- Sheets: solid Paper over the system dimmed background. No material.
- Never material on material.
- `accessibilityReduceTransparency` → use solid Paper instead of material.

## Fields and segmented controls

- Fields: `.wbFieldBox()`, a Fill capsule, 52pt minimum height. Search uses `WBSearchField`.
- Filters: `WBChip`; icon buttons: `WBCircleButton`; two or three views of one list: `WBSegmentedControl`.
- Segmented tracks: Fill track, capsule.
