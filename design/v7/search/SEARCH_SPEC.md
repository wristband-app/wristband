# F-SEARCH — Map search (v7)

Search on the Explore map. Rule one: **search never takes over the map.** It replaces the current overlay, which lists every past date as an identical "Daniel Caesar" row with a black square and covers the whole map.

Visual reference: `design/v7/search/*.dc.html`. Open them in a browser to see layout, spacing and behaviour; each one is interactive. The map and keyboard in those files are drawings. The real ones come from MapKit and iOS.

| Reference file | State |
|---|---|
| `V7SearchSuggest.dc.html` | Field focused, empty query: suggestion card under the search bar |
| `V7SearchType.dc.html` | Typing ("dan"): scope switch and up to 5 matches |
| `V7SearchResults.dc.html` | An artist was picked: map pins and a results sheet |

Builds on F-EXPLORE (`design/v6/explore/EXPLORE_SPEC.md`). Reuse its map, `EventPin`, sheet detents and view-model patterns. iOS 17+, SwiftUI, Supabase, v4 tokens only.

---

## 1. States

`enum SearchMode { idle, suggest, typing, results(artistID) }`. It lives in the Explore view model.

| From | Event | To |
|---|---|---|
| idle | Field focused | suggest |
| suggest | Text not empty | typing |
| typing | Text cleared | suggest |
| typing / suggest | Artist picked (row, suggestion, Return on an artist hit) | results |
| results | Field focused | typing (query kept) |
| any | Cancel | idle (query cleared, pins restored to Explore) |

The keyboard is shown in suggest and typing only. In results it's dismissed with `@FocusState = false`.

The tab bar (Feed, Explore, My Shows, Profile) is hidden while the keyboard is up and shown in idle and results.

## 2. Layout

**Search bar** (all states)
- 16pt from the sides, 48pt high, radius 14, white, soft shadow.
- Magnifier icon, `TextField("Artists, shows, venues")` at 17pt, and a grey circular clear button when there's text.
- Cancel (17/600, ink) appears to the right when the mode isn't idle.
- The map behind gets a light 35% land-coloured wash while focused. The map stays visible.

**Suggest card**
- 12pt from the sides, 114pt from the top, radius 20, at most 420pt tall; scrolls inside if taller. *(Implemented: 560pt / 85% at accessibility text sizes so rows aren't cut to one hit; #189.)*
- Quick chips in a horizontal scroll, 36pt high, fill #F4F4F7: Tonight, This weekend, Festivals, Club nights, Free. Tapping one applies that filter to Explore and goes back to idle.
- **SUGGESTED ARTISTS** (13/700 secondary caps), with "From your wristbands" on the right.
  - A horizontal scroll of 64pt photo circles, the name (13/700, one line) and a reason (11/600 secondary): "Maya loves", "Like Dijon", "Near you", "On tour".
  - An orange `LIVE` capsule sits on the photo when the artist has upcoming dates.
- **RECENT**, with a Clear button (orange text). Up to 3 rows, 44pt: clock icon, the query, and an up-left arrow that puts the query back in the field.

**Typing card** (same frame as the suggest card)
- Segmented switch: All / Artists / Shows / Venues. It's a 3pt inset group on #F4F4F7; the selected segment is white with a shadow.
- Up to 5 rows, 60pt each:
  - Thumbnail: artist = 44pt photo circle; show = 44pt date tile (month in orange caps, day 16/800); venue = 44pt rounded square with a pin icon.
  - Title 16/500 with the **matched part in 800 weight**.
  - Meta 13/500 secondary: "Artist · R&B · Toronto", "Rogers Place · Past show", "Venue · Arena · Downtown Edmonton".
- The last row is "Search “dan”". It runs the full search; if nothing matches, it shows an empty state.

**Results**
- Map:
  - Pins for the artist's shows inside the visible region. Use the selected `EventPin` style with the artist's photo, an orange ring and an ink label such as "Aug 13 · You were there".
  - A floating capsule under the search bar: "N more dates outside this area". Tap it to zoom out and fit all dates (`.rect` around them).
- Sheet: the same native-sheet setup as Explore, detents `.height(120)`, `.fraction(0.5)` and `.large`.
  1. **Artist header:**
     - 56pt photo and name (20/800).
     - "Artist · 5 shows in 2026 · on tour / not touring".
     - A **Follow** capsule (ink when not following, fill #F4F4F7 when Following).
     - Tapping the header opens the artist page (V4Artist).
  2. **Filters:**
     - Segmented `All / Upcoming N / Past N`.
     - `Near me` toggle chip (ink when on): within 300 km of the user or their home city.
     - Year menu (`2026 ▾`).
  3. A count label ("5 SHOWS", "2 SHOWS NEAR YOU") and a `Newest ▾` sort menu (Newest / Oldest / Closest).
  4. **One row per date**, 76pt, with hairline separators:
     - Date stub tile, 48×56, radius 10, hairline border, month 11/800 orange caps, day 20/800.
     - **City** (16/700), "Venue · Weekday" (14/500 secondary), and friends who were there (13/600 orange text) when there are any.
     - Trailing: if you logged it, a 40pt score ring (orange ring, score 14/800 in #C43507). If not, an "I was there" capsule (+ icon) that opens Log prefilled with this show.
     - Tapping the row opens the event (V4Event).
  5. Empty states:
     - Upcoming with none: "No upcoming dates yet", with the body "Follow {artist} and we will tell you when they announce a show near {city}." and a **Notify me** button (the same as Follow).
     - Near me with none: "Nothing near you" / "Turn off Near me to see every date."

## 3. Data (Supabase)

- `search_suggest(q text, lim int default 5)` returns mixed rows `{kind: artist|show|venue, id, title, meta, image_url, starts_at, venue_name, city}`.
  - Ranks by prefix match, then trigram similarity (`pg_trgm` GIN index on lower(name)), then popularity.
  - Shows are limited to past shows the user or friends logged, plus upcoming shows within 300 km.
- `suggested_artists(lim int default 10)` returns `{artist, reason, on_tour}`. Reason priority:
  1. Similar to an artist you logged ("Like Dijon")
  2. A friend's top artist ("Maya loves")
  3. Upcoming show near you ("Near you")
  4. "On tour"
- `artist_shows(artist_id, year int, when text, near boolean, sort text)` returns the show rows with `my_score`, `friends_there` (a short string or an array of up to 2), `distance_m`, `lat`, `lng`.
- Recent searches are stored on the device (`@AppStorage`, the last 10, de-duplicated). They aren't synced.
- Debounce typing by 200 ms and cancel the in-flight request on each keystroke.
- Follow writes `artist_follows(user_id, artist_id)` optimistically. Following also turns on push for new dates near the user's home city.

## 4. Behaviour details

- When an artist is picked, put their name in the field, dismiss the keyboard, set the sheet to `.fraction(0.5)`, and move the camera to fit the shows in the current region. If there are none, keep the camera where it is and show the "more dates" capsule.
- The segment counts and the label update immediately as filters change. The pins follow the same filters.
- Save the query to Recent when results open, not on every keystroke.
- Haptics: `.selection` when a segment or chip changes.

## 5. Accessibility

- The search field label is "Search artists, shows, venues".
- Each result row reads as one element, e.g. "Edmonton, Rogers Place, Thursday August 13, you rated 9.2".
- Segmented controls use `Picker(.segmented)` semantics, or carry `.isSelected` traits.
- Dynamic Type up to AX3: suggestion names wrap to 2 lines; rows grow in height; the date tile scales with `@ScaledMetric`.
- Tap targets are at least 44pt; the clear button gets a 44pt hit area.
- Reduce Motion: no camera fly-to; jump instead.

## 6. Architecture

```
Features/Explore/Search/
  SearchBar.swift
  SearchSuggestCard.swift      // chips, suggested artists, recents
  SearchTypeaheadCard.swift    // scope picker + hit rows
  ArtistResultsSheet.swift     // header, filters, show rows, empty states
  ShowRow.swift, DateStubTile.swift, ScoreRing.swift (reuse if present)
  SearchViewModel.swift        // @Observable: mode, query, scope, hits, artist, filters, recents
  SearchRepository.swift       // RPCs + follow mutation
  RecentSearchStore.swift
```
`SearchViewModel` is owned by `ExploreViewModel`. Explore's pins swap to search pins in results mode and come back on Cancel.

## 7. Acceptance criteria

- [x] Focusing the field shows the suggestion card. The map stays visible below the card (the card is never full screen). (Free chip: separate ticket #184.)
- [x] Suggested artists show the reason and LIVE badge. Tapping one opens their results. ("Like Dijon" dropped: there's no similar-artist data. The LIVE badge stops growing at `.large`, so it never covers the monogram.)
- [x] Recents save on results, can be cleared, and tapping one refills the field.
- [x] Typing shows at most 5 matches with the match bolded. The scope switch filters them. Return on an artist hit opens results. (Ranking is server-side in `search_suggest`; cleanups in #185.)
- [x] Results dismiss the keyboard and show pins plus the sheet. The "N more dates outside this area" capsule zooms out to fit. (Results use the Explore custom panel, not a native sheet (user decision 2026-12-02). Tapping the artist header to open V4Artist is deferred: no artist page exists yet.)
- [x] One row per date with the city first. No duplicate rows. (Two shows on the same day, early and late, are one row.)
- [x] Score ring for logged shows; "I was there" opens Log prefilled. (Scores are whole numbers, so the reference's 9.2 shows as 9.)
- [x] All / Upcoming / Past, Near me, year and sort all work together. The counts are correct. (Artists with 500+ dates fetch per year and have no All years option.)
- [x] Both empty states are implemented. Notify me follows the artist. (Push alerts for new dates are a follow-up. Until then the copy doesn't promise alerts, and Notify me follows the artist.)
- [x] Cancel from any state returns to the plain Explore map with its pins.
- [x] Debounced, cancellable requests; no flicker between keystrokes.
- [ ] VoiceOver, Dynamic Type AX3 and Reduce Motion are checked by hand. (Slice 5 simulator checks done: AX3 screenshots, and Reduce Motion makes the camera jump in about 20-60 ms against about 1.1 s without it. VoiceOver + Reduce Motion on device: pending user check (U1/U2). VoiceOver labels are covered by unit tests.)
- [x] Tests: typeahead ranking, highlight splitting, state transitions (§1 table), filter combinations, recents store. (Ranking tests are SQL in `supabase/tests/rls_guard.sql`, plus client passthrough.)
- [x] SwiftUI previews exist for the 3 reference states with seed data (Daniel Caesar's 5 dates in August 2026: Vancouver ×2, Calgary, Edmonton (logged, 9.2), Toronto). (Seed: Daniel Caesar's 5 August 2026 dates, Edmonton logged with 9. Built by `SearchFixtures` and checked by `SearchReferenceStatesTests`.)

## 8. Suggested slices (one PR each)

1. **Data:** `pg_trgm`, `search_suggest`, `suggested_artists`, `artist_shows`, `artist_follows`, seed data, repository + tests.
2. **Search bar + modes:** focus handling, Cancel, map wash, the tab bar hiding.
3. **Suggest + typeahead cards:** chips, suggested artists, recents store, scope switch, highlighted rows.
4. **Results:** pins, the out-of-area capsule, the artist sheet, filters, rows, empty states, Follow / Notify me.
5. **Polish:** accessibility, Reduce Motion, previews, tests, ticking §7.
