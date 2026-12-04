# F-EXPLORE — Explore map (v6)

Map-first discovery of upcoming events near the user. Pattern follows AllTrails Explore. The map is **Apple Maps through SwiftUI `Map` (MapKit)**.

Visual reference: `design/v6/explore/*.dc.html`. Open them in a browser to see layout and spacing. The map in those files is an illustration. The real map tiles come from MapKit, so don't recreate the drawing.

| Reference file | State |
|---|---|
| `V6Explore.dc.html` | Default: map + sheet at medium height with search, filters and event cards |
| `V6ExploreEvent.dc.html` | A pin is selected: the pin grows with an orange ring, and the sheet shows event detail |
| `V6ExploreList.dc.html` | Sheet at full height, two type filters on, floating **Map** button |

Target: iOS 17+, SwiftUI, Supabase. Follow the existing v4 design tokens and components already in the codebase. Don't add new colours.

---

## 1. Screen anatomy

**Map layer (full bleed, edge to edge, behind everything)**
- `Map(position:selection:)` uses `.mapStyle(.standard(pointsOfInterest: .excludingAll))`, so venue pins aren't fighting Apple's POIs.
- `UserAnnotation()` shows the blue location dot.
- Each event is an `Annotation(anchor: .bottom)` drawn with a custom `EventPin` view, `.tag(event.id)`:
  - Unselected: 42pt photo circle with a 3pt white ring and shadow, a small triangle tail, and a white capsule label showing the **start time** ("8 PM").
  - Selected: 56pt circle with a 3pt **orange** ring (#E4410A), an orange tail, and an ink capsule label showing the **event name** in white. It draws above the other pins and animates with a spring (response 0.35, damping 1).
- Clusters: a white capsule with an ink count circle, e.g. "(11) events". Tapping one zooms in to fit its events (see §5).
- Controls sit top-right in Apple's standard group: `MapUserLocationButton()` and `MapCompass()`. Use `.mapControls { }`. If a design tweak needs custom placement, use `.mapScope` + scoped controls.
- Top-left: a 44pt circular back button (white at 94%, with shadow).
- Apple draws its own logo and "Legal" link. **Don't hide or cover them.** Keep the bottom-left corner of the visible map clear at every sheet height.

**Bottom sheet (always present)**
- Use the native sheet, kept open and non-dismissable:
  - `.presentationDetents([.height(96), .fraction(0.45), .large], selection: $detent)`
  - `.presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.45)))`
  - `.interactiveDismissDisabled()`
  - `.presentationDragIndicator(.visible)`
- The native sheet gives the Apple Maps feel for free (springs, rubber-banding). Don't hand-roll a sheet.
- **List mode** (nothing selected):
  1. Search field: 44pt high, fill #F4F4F7, radius 12, placeholder "Artists, venues, festivals", clear button when text is present. Matches name, venue or type.
  2. Filter chips in a horizontal scroll, 36pt high, radius 10:
     - `All` (sliders icon) clears the type filters.
     - `This week ▾` is a menu: Tonight / This week / This month / Any date. (Superseded by the #170 Progress entry: dates are now a button under the search bar that opens a calendar sheet.)
     - Type chips (multi-select): Concerts, Festivals, Club nights, Theatre, Sports.
     - Selected chips are ink with white text; the rest are #F4F4F7 with ink text.
  3. Header row: "N events in this area" (15/700) on the left, `Soonest ▾` sort menu on the right (Soonest / Closest / Most friends).
  4. Event cards, with 24pt between cards:
     - 200pt photo, radius 16.
     - Top-left badge "Friends going" (white, radius 10) when relevant.
     - Top-right: Save and Interested circular 36pt buttons.
     - Bottom-left: date chip "NOV 27" (ink at 60%).
     - Under the photo: name 18/800; "Venue · 1.2 km" 14/500 secondary; "● Concert · Fri, Nov 27 · 8 PM" 14/600; friend avatars (24pt, overlapping by 6pt) plus "Maya + 2 friends going"; price on the right.
  5. Empty state: "No events here yet" / "Try another filter, or zoom out on the map."
- **Detail mode** (an event is selected):
  - Title 28/800, subtitle "Concert · Rogers Place", 36pt close button.
  - Stats row in 4 columns with hairline dividers: DATE · DOORS · AWAY · TICKETS.
  - Two 50pt capsule buttons: **I'm going** (orange, check icon) and **Directions** (fill).
  - 220pt photo carousel with a "1 / 12" pager capsule.
  - 56pt rows: friends going › · venue + travel time › · price + "Get tickets" (orange text) · Add to calendar ›.
- **Floating Map button**: an ink capsule with a map icon, 48pt high, 40pt above the bottom. It shows only when the sheet is `.large` and nothing is selected. Tapping it sets the detent to `.fraction(0.45)`.

## 2. Interactions

| Action | Result |
|---|---|
| Tap pin | Select it. The sheet shows detail at `.fraction(0.45)`. The camera eases so the pin sits in the visible area above the sheet. |
| Tap card | Same as tapping its pin. |
| Close (×) or tap empty map | Deselect; back to list mode. |
| Pan / zoom map | `onMapCameraChange(frequency: .onEnd)` refetches for the visible region (debounce 300 ms). Keep the current results visible while loading; no flashing. |
| Filter / search change | Refilter the pins and list together; clear the selection. |
| Locate button | Recentre on the user (Apple's control). |
| Directions | Open Apple Maps: `MKMapItem(placemark:).openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])`. |
| I'm going | Optimistic RSVP `going`. The button becomes "Going ✓" with a light haptic. |
| Save / Interested | Optimistic toggles (`saved`, `interested`). |
| Get tickets | Open `ticket_url` in `SFSafariViewController`. |
| Add to calendar | `EKEventEditViewController`, prefilled (write-only access, iOS 17 key). |
| Friends going › | Push a list of friends attending. |

Haptics: `.selection` on pin select and on chip toggle.

## 3. Data

**Event (client model)**
```swift
struct ExploreEvent: Identifiable, Hashable {
  let id: UUID
  let name: String
  let category: EventCategory      // concert, festival, club, theatre, sports
  let venueName: String
  let coordinate: CLLocationCoordinate2D
  let startsAt: Date
  let doorsAt: Date?
  let endsAt: Date?
  let priceMinCents: Int?
  let priceLabel: String?          // "From $79", "Day pass $45", "Free"
  let ticketURL: URL?
  let photoURLs: [URL]
  let isNew: Bool
  let friendsGoing: [FriendLite]   // first 3 for avatars
  let friendsGoingCount: Int
  let friendsInterestedCount: Int
  var myStatus: RSVPStatus?        // going, interested, saved
}
```

**Supabase**
- Turn on PostGIS. `events.location geography(Point,4326)` with a GiST index.
- RPC `explore_events(min_lng, min_lat, max_lng, max_lat, categories text[], from_ts, to_ts, q text, sort text, lim int default 100)` returns events inside the box plus:
  - `friends_going` (json array of up to 3 friends, by follow graph)
  - `friends_going_count`, `friends_interested_count`
  - `distance_m` from the user's location (pass `user_lng`, `user_lat`, nullable)
  - the caller's `my_status`
- `event_rsvps(user_id, event_id, status)` with a unique key on (user_id, event_id). RLS: users write only their own rows; reads follow the existing friends-visibility rules.
- Seed data: 8 Edmonton events matching the reference files (Night Fever at Rogers Place, Juniper Static at The Starlite Room, Winter Light Fest at Borden Park, and so on).

## 4. Location and permissions

- When-in-use only. The onboarding primer (V5Location) already explains why.
- Denied or not determined: centre on the user's home city from their profile (Edmonton fallback), hide "AWAY" distances, and show a small "Turn on location" row at the top of the list that opens Settings.
- Info.plist: `NSLocationWhenInUseUsageDescription`, `NSCalendarsWriteOnlyAccessUsageDescription`.

## 5. Clustering

SwiftUI `Map` has no built-in annotation clustering. For v1, cluster on the client:
1. Project events to screen-space using the camera region and a grid cell of about 56pt.
2. Merge cells with 2 or more events into one cluster annotation.
3. Tap a cluster: `position = .rect(boundingMapRect of its events, padded)`.
4. Recompute on camera change (end).

Keep this behind a `ClusterEngine` protocol so you can swap in an `MKMapView` representable with `clusteringIdentifier` later if needed.

## 6. Accessibility

- Pins are buttons with labels like "Night Fever, Friday November 27, 8 PM, Rogers Place".
- Clusters are labelled like "11 events, double-tap to zoom".
- Chips expose `.isSelected` traits.
- Everything supports Dynamic Type up to AX3; card text wraps without truncating the name.
- Tap targets are at least 44pt (circular card buttons get 44pt hit areas).
- Reduce Motion: replace springs with a 0.2s fade and skip camera fly-tos (jump instead).
- Contrast: white on orange is used only at 16pt bold and up. Body text uses #C43507 for orange text.

## 7. Architecture

```
Features/Explore/
  ExploreView.swift            // Map + overlays + sheet host
  ExploreSheet.swift           // list/detail switch
  ExploreListView.swift, ExploreDetailView.swift
  EventPin.swift, ClusterPin.swift, EventCard.swift, FilterChips.swift
  ExploreViewModel.swift       // @Observable: region, filters, query, sort, selection, detent, results, loading
  ExploreRepository.swift      // Supabase RPC + RSVP mutations
  ClusterEngine.swift
```
- `ExploreViewModel` owns all state; views are dumb.
- Fetches are cancellable (`Task` per region, cancel the previous one).
- Results are cached per rounded region key for 60 s.

## 8. Acceptance criteria

- [x] The map shows Apple Maps with the user dot. Apple's logo and Legal stay visible at all three sheet heights.
- [x] Pins show the photo plus start time. The selected pin shows the orange ring plus the name.
- [x] The sheet has 3 heights. The map stays interactive at the small and medium heights.
- [x] Search, the date menu and multi-select type chips filter pins and list together. "All" clears the types.
- [x] Panning refetches for the visible region (debounced, cancellable, no flicker).
- [x] Tapping a pin or card opens detail. × or tapping the map returns to the list.
- [x] I'm going / Save / Interested are optimistic and roll back on error with a toast.
- [x] Directions opens Apple Maps; Get tickets opens Safari; Add to calendar works with write-only access.
- [x] Clusters appear when pins overlap and zoom in on tap.
- [x] The Map button appears only when the sheet is at full height in list mode.
- [x] Empty, loading (skeleton cards) and location-denied states are all implemented.
- [ ] VoiceOver, Dynamic Type AX3 and Reduce Motion pass a manual check.
- [x] Unit tests: filter/search logic, ClusterEngine grouping, view-model selection/detent transitions, repository decoding. Snapshot or preview for each reference state. (Previews only; snapshot tests deferred, see Progress.)
- [x] SwiftUI previews exist for the 3 reference states using seed data.

## 9. Suggested slices (one PR each)

1. **Data:** PostGIS migration, `event_rsvps`, `explore_events` RPC, seed, repository + decoding tests.
2. **Map:** ExploreView with Map, user location, EventPin, selection, camera-change refetch.
3. **Sheet list:** detents, search, chips, sort, cards, empty/loading states, Map button.
4. **Detail:** detail mode, stats row, actions (RSVP, Directions, tickets, calendar), optimistic updates.
5. **Polish:** clustering, location-denied state, accessibility, Reduce Motion, previews, tests.

---

## Progress

- **Slice 1, data (#153, PR #159, merged 2026-12-01).** Done: repository decoding tests (part of the "Unit tests" criterion in §8). Differences from §3: saves stay in `saved_events` (`isSaved` flag, not an RSVP status); friends are `FriendRef`; files live in `wristband/wristband/Explore/`; `ticket_url` is `source_url` for Ticketmaster/SeatGeek/seed rows. Deferred: Ticketmaster doors times (`doors_at` is seed-only); SeatGeek prices are stored for US venues only (no currency in their API). Hosted `db push` still to do (user).
- **Slice 2, map (#154).** Done: map with `EventPin` pins, selection, debounced cancellable refetch with a 60 s region cache. Explore is the tab root with the tab bar visible, with no cover or back button (user decision). The selection haptic is approved; new `pinLabel` type token. Deferred: clustering of same-venue pins to slice 5; manual checks for the location prompt, VoiceOver, Reduce Motion and the haptic.
- **Pins (user decision 2026-12-02):** unselected pins show no label (the §1 start-time capsule is dropped); a selected pin still shows its name. **Bottom panel (user decision 2026-12-02):** a custom panel that sits above the tab bar replaces the §1 native sheet, because Explore is a tab root and a native sheet would cover the tab bar.
- **Search and chips (user decision 2026-12-02):** a search field is pinned at the top of Explore at every panel height. (User decision 2026-12-02, #168; superseded by `design/v7/search/SEARCH_SPEC.md`, F-SEARCH slice 3: typing now opens the typeahead card and never filters the map) typing filtered the map in place (server `q`: name, artist, venue, type); the app-wide search entry is back on Feed. The panel has no search field. Type chips are Concerts, Festivals and Club nights; Theatre and Sports are dropped.
- **Slice 3, panel (#155, #145).** Done: custom three-height panel (peek / middle / full) above the tab bar, header row (count + sort) before the chips, full height covers the map completely (paper behind the search bar), Any date is the default window (ink chip when narrowed), rolling client-side date windows, Closest disabled without a location (falls back to Soonest), event cards with skeleton, empty and failed states, floating Map button at full height. The map's safe-area insets carry the search bar and the panel, so Apple's logo, Legal and the locate button stay visible at peek and middle. Save and Interested on cards show state only until slice 4. New tokens: four Explore type tokens, `Radius.chip`.
- **Slice 4, detail (#156).** Done: detail mode in the panel (title, stats row, I'm going, Directions, photo, venue / tickets / calendar rows, Friends going list), optimistic Going / Interested / Save with cache patching, rollback and toast. Decisions (user, 2026-12-02): orange "I'm going" per the reference, 50pt buttons, no calendar permission prompt (`EKEventEditViewController` needs none; plist key added), venue row opens the venue in Maps, panning the selected event out of the loaded area closes detail, pin tap centres the camera, one RSVP status per event, no Save / Interested in detail. New: `.wbExploreRow` type token, `Haptics.going()` (light impact). RSVP privacy unchanged (policy in `20261201120000_explore_data.sql`).
- **Slice 5, polish (#157).** Done: client-side grid clustering behind `ClusterEngine` (`GridClusterEngine`, 56pt cells anchored at the map-point origin, selected event never clustered), cluster capsules (`ClusterPin`, `.wbClusterCount` type token), tap to zoom with Reduce Motion jump, stacked clusters (same venue) open a venue list in the panel, "Turn on location" row when location is off or not determined (refreshes when the app becomes active), cluster and pin VoiceOver text (label "11 events", hints "Zooms in" / "Lists these events"; pin hint "Shows details"), cluster Dynamic Type capped at AX1, the three reference previews named (`V6Explore · default (middle)`, `V6ExploreEvent · selected`, `V6ExploreList · full, Concerts + Club nights`) plus location off, venue list and `ClusterPin` previews. Markers never overlap: after the grid pass, any markers whose screen footprints overlap merge into one cluster, and the stacked threshold is footprint-based (about 140 m across at the 400 m zoom) rather than one cell. #161 (panel jump when grabbed mid-spring) is implemented via an animatable presented-height reader but has not been hand-checked. All §8 boxes ticked except the manual VoiceOver / AX3 / Reduce Motion check. Deferred: snapshot tests (no snapshot dependency, previews stand in), the `MKMapView` clustering engine, the onboarding location step (#158), the photo carousel pager, the Ticketmaster doors time, hosted `db push` (user). Manual simulator checks (VoiceOver, AX3, Reduce Motion, #161 feel) still to be done by the user.
- **Top filters (user decision 2026-12-02, #170).** Departs from V6Explore's in-sheet chip row: the filters are two buttons under the pinned search bar, over the map. The date button ("Any date", "Today", "This weekend" or a day range) opens a calendar range sheet (tap a start and an end day, the same day twice for one day; shortcuts Any date, Today, This weekend). The type button ("Type: All" / chosen types) opens a multi-select menu. The rolling Tonight / This week / This month windows are gone. Days are local with an inclusive end, sent as `from_ts` = start-day midnight and `to_ts` = midnight after the end day (no migration). The panel keeps the count and sort header only. The row is part of the fixed-height top band, so the map never moves when a filter changes. Manual simulator checks (map stillness at default and AX3, menu staying open, haptics, VoiceOver) are pending.
- **Search suggestions (#171). Superseded by F-SEARCH slice 3 (#179): the dropdown is replaced by the suggest and typeahead cards; the full search ("Search “q”" or Return) still uses `explore_search` to find any past or far-away show, by user decision 2026-12-03.** While the search field is focused and holds 3+ characters (trigram indexes can't serve shorter terms), a dropdown hangs under the field with the top 5 upcoming events from anywhere (name, venue or artist; the active date and type filters apply), nearest to the user (or the map centre) first. Rows show a thumbnail, the name and "city · date" (the venue stands in without a city). A row tap closes the keyboard, flies the camera to the event, selects its pin and opens its detail at the middle height; the panel and pins still filter only the visible area. A term with no match shows one quiet "No events match" line; an error hides the dropdown. The dropdown is an overlay over the filter row, so the top band's height never changes. Data comes from a new RPC, `explore_search` (`20261202120000_explore_search.sql`), not an overload of `search_events`, which Feed search calls positionally. Hosted `db push` pending (user); until then the dropdown stays hidden (the call 404s). Manual simulator checks (map stillness at default and AX3, keyboard clearance at AX5, VoiceOver order and announcements) and the 200k-row `EXPLAIN ANALYZE` are pending.
- **Past events (user decision 2026-12-02, #173).** Explore shows upcoming events by default. (Superseded: past shows are found through `search_suggest` for ones you or people you follow logged, and any past show through the full search's `explore_search`.) The search dropdown also found past events (ranked after the upcoming ones, most recent first; a past row reads "Past · City · Nov 27, 2019"), and tapping one opens it on the map. The date filter allows past days (the calendar goes back to January 2000, month by month), and with a window the map, panel and counts show every event overlapping it; "Any date" stays upcoming-only. `explore_events` is redefined in `20261202120000_explore_search.sql` for this (no window: unchanged). A past show's detail has no I'm going, tickets or Add to calendar; past cards hide the Interested heart and the price. Hosted `db push` pending (user); a year jump in the calendar is a follow-up.
