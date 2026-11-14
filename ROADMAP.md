# Wristband v4 — Feature roadmap

This roadmap sequences the build from F0 (foundation) to F12 (states and polish).
F0–F8 is the MVP target. Each ticket in the Tickets section below is sized for one
`/dev` pass by one developer (schema → data → UI → tests where applicable), with the
earliest tickets prefactoring the later ones. Spec files live under
`design/v4/screens/`; the v4 design system is `.claude/skills/wristband-ui/`.

---

## F0 — Foundation

**Goal.** Give every later ticket a working Xcode project, the v4 design system in code
(tokens, type, `WristbandView`, button styles, floating tab shell), a hosted Supabase
project with the core schema and RLS, and CI that builds and tests the iOS app and
verifies Supabase migrations.

**Screens.** `screens/V4System.dc.html` (design system reference), `screens/V4Motion.dc.html`
(motion reference). No user-facing screens ship from F0 alone; a placeholder Feed /
Lineup / Profile shell renders so later tickets have somewhere to land.

**Data / Supabase.**
- `profiles` (id uuid PK = auth.users.id, username citext unique, display_name text,
  avatar_url text, city text, created_at timestamptz).
- `events` (id uuid PK, name text, venue_name text, venue_city text, starts_at
  timestamptz, year int generated, source text, source_id text, created_at
  timestamptz, unique(source, source_id)).
- `wristbands` (id uuid PK, user_id uuid references profiles, event_id uuid references
  events, score smallint check 0..10, note text, visibility text check in
  ('friends','everyone'), serial int generated per user_id, created_at timestamptz,
  unique(user_id, event_id)).
- `follows` (follower_id uuid references profiles, followee_id uuid, created_at,
  PK(follower, followee)).
- `saved_events` (user_id, event_id, created_at, PK(user, event)).
- RLS on every table (read: own rows + follower-visible; write: own rows only; events
  read-all, admin-write).
- Edge functions: none required for F0.
- External APIs: none for F0. (Ticketmaster + JamBase land in F2 / F11.)

**Acceptance criteria.**
1. `Shared/Design/{Colors,Typography,Spacing,Radius,Motion,Haptics}.swift` exist; views
   import them and no raw hex, point sizes or springs remain in non-token files.
2. Plus Jakarta Sans is bundled, registered in `Info.plist` `UIAppFonts`, and every
   type token uses `Font.custom(_:size:relativeTo:)` with tabular figures.
3. `Shared/Components/WristbandView.swift` renders `.row` / `.hero` × `.yours` /
   `.friend` / `.notLogged` with perforation notches cut in the page colour.
4. Button styles (Ink, Orange, Fill, Text, Pill) exist as `ButtonStyle`s; press scale
   0.97 at 100ms; disabled uses Fill + Secondary, never opacity.
5. App root renders the floating pill tab bar (Feed, Lineup, Profile) and the orange
   `+` button; `+` opens a stub sheet. Each tab owns a `NavigationStack`.
6. Hosted Supabase project is live; migrations are versioned in
   `supabase/migrations/`; every table ships with its RLS policies in the same
   migration.
7. GitHub Actions workflow runs `xcodebuild build + unit tests` on an iOS simulator
   and a `supabase db reset --local` check against the migrations folder; both jobs
   go green on main.

**Demo script.**
1. `git pull`, open `wristband.xcodeproj`, run on the iPhone 16 Pro simulator.
2. App launches to the floating tab shell; swipe between Feed, Lineup, Profile.
3. Tap `+`; a placeholder sheet appears and dismisses.
4. In Xcode preview canvas, toggle `.yours`, `.friend`, `.notLogged` on
   `WristbandView_Previews`; confirm perforation notches are page-coloured.
5. Toggle AX5 on a `WristbandView` preview; row grows, nothing truncates.
6. `gh workflow view ios.yml` shows last run green; `gh workflow view supabase.yml`
   shows last run green.

---

## F1 — Auth (Sign in with Apple only)

**Goal.** Let a new user sign in with Apple, pick a unique username, and reach the
authenticated app. Sign out is reachable from Profile. Email auth and intro slides
are deferred to F10 / F9.

**Screens.** `V4Splash.dc.html` (A00), `V4Welcome.dc.html` (A04 — Apple-only
variant), `V4Username.dc.html` (A09).

**Data / Supabase.**
- `profiles.username` with a case-insensitive unique index and a format check
  (`^[a-z0-9_.]{3,20}$`).
- Supabase Auth with Apple provider enabled; `handle_new_user` trigger creates the
  matching `profiles` row.
- RLS: `profiles` readable by anyone signed-in; writable only by `auth.uid() = id`.

**Acceptance criteria.**
1. A00 Splash matches `V4Splash.dc.html` (orange paper, three-ring mark,
   "wristband" wordmark in Bagel Fat One) and auto-routes to A04 on first run.
2. A04 renders only "Continue with Apple"; Google and email buttons are not shown.
3. Sign in with Apple creates a Supabase session; on first sign-in the user lands on
   A09; on return they land on the Feed.
4. A09 enforces length 3–20, lowercase + digits + `._`, taken check against
   `profiles`; the CTA follows the disabled-fill style when invalid.
5. Profile shows a Sign out row that ends the session and returns to A00.
6. Matches `V4Welcome.dc.html` and `V4Username.dc.html` and passes the wristband-ui
   checklist.

**Demo script.**
1. Fresh install → Splash fades in → Welcome appears.
2. Tap Continue with Apple, run through Apple sheet in sim.
3. Type `jo` → helper shows "Use at least 3 characters" and CTA disabled.
4. Type `jordan` → "Available" in green; Continue activates.
5. Land on Feed. Go to Profile, tap Sign out. Land back on Splash.

---

## F2 — Events and search

**Goal.** Users can search for events by name/venue/artist, see recent nearby shows,
open an event, and request one that is missing. Ticketmaster/JamBase are modelled as
sources on `events` but import runs out of band (a seed script for MVP).

**Screens.** `V4SearchStart.dc.html` (B02), `V4Search.dc.html` (B03). Filters (B04) go to F11.

**Data / Supabase.**
- `events` as defined in F0, with full-text index on `name + venue_name`.
- `event_requests` (user_id, query text, created_at) with RLS (insert: self;
  select: admin only).
- Seed script loads ~30 sample events from Ticketmaster+JamBase JSON (checked into
  `supabase/seed/`), tagged with `source` and `source_id`.

**Acceptance criteria.**
1. Tapping `+` opens Search; B02 shows "Were you there?" with the last 7 days of
   nearby events using Paper date tile for unlogged, Band orange for logged.
2. Typing in B03 queries Supabase with full-text search; segmented tabs filter All /
   Shows / Tours / Festivals / People; empty state shows the "Nothing for …" copy
   and a Request CTA.
3. "Request this show" inserts an `event_requests` row and the toast confirms.
4. Matches `V4SearchStart.dc.html` and `V4Search.dc.html` and passes the wristband-ui
   checklist.
5. New tables (`event_requests`) have RLS policies in the same migration, verified
   by CI.

**Demo script.**
1. Feed → tap `+`.
2. B02 shows three recent nearby events; tap Log on one.
3. Back, type "night"; results stream in; tap Shows tab.
4. Clear text, type "velvet hors"; empty state with "Did you mean …?" appears.
5. Tap Request this show; toast confirms.

---

## F3 — Event detail

**Goal.** One screen per event showing the aggregate score, histogram, friends-who-
were-there and the sticky "I was there" orange CTA.

**Screens.** `V4Event.dc.html` (B08).

**Data / Supabase.**
- View `event_scores` (event_id, avg, count) refreshed on `wristbands` insert/update.
- RLS: readable by anyone signed in.

**Acceptance criteria.**
1. Hero header uses the Night radial-gradient placeholder from the spec until artist
   photos are licensed.
2. Score shows as Display type (big number) with a 11-bucket histogram beneath.
3. Friends-who-were-there uses Ink `.friend` row wristbands when they rated and the
   hairline + small row pattern when they haven't.
4. Sticky bottom bar is `.ultraThinMaterial` with one orange "I was there" button;
   Reduce Transparency flips to solid Paper.
5. Matches `V4Event.dc.html` and passes the wristband-ui checklist.

**Demo script.**
1. From Feed, tap a friend's wristband → event opens with a hero scale-up.
2. Scroll — Friends-who-were-there and Details appear; sticky bar stays visible.
3. Tap "I was there"; Log sheet comes up (handled by F4).

---

## F4 — Log and collect

**Goal.** Rate a show, write a note, decide visibility, hit Collect, watch the
wristband land. Offline-safe; swipe-to-delete with 5s Undo.

**Screens.** `V4Log.dc.html` (B09), `V4Reveal.dc.html` (B10). Gesture behaviour
reference: `V4LabSheet.dc.html`.

**Data / Supabase.**
- Insert into `wristbands` with unique(user_id, event_id); update when editing.
- `wristband_photos` (wristband_id, storage_path, order_index, created_at) with
  Supabase Storage bucket + RLS (own wristband only).
- Serial number generated per user via a sequence or `row_number() over user_id`.

**Acceptance criteria.**
1. Log is a `.sheet` at `.large` detent presented on the event; hero wristband
   reflects the slider live; Reveal returns to Profile on Done.
2. Rating slider fires `.selection` per step and is `accessibilityAdjustableAction`.
3. Collect button runs the arrival motion (spring 0.4/0.8), haptic `.success` on
   land; Reduce Motion replaces with a 0.2s cross-fade and keeps the haptic.
4. Offline save keeps the wristband locally and posts when online; Reveal shows
   "Saved on this phone. Will post when you're back online." in that case.
5. Swipe-to-delete on a wristband row shows Delete; commit fires `.warning`, toast
   appears with 5s Undo; Undo reverse-animates the row back.
6. Matches `V4Log.dc.html`, `V4Reveal.dc.html` and the V4Motion table; passes the
   wristband-ui checklist.

**Demo script.**
1. From Event, tap "I was there". Log sheet rises.
2. Drag the slider — number and wristband score update per step.
3. Type a note. Tap Collect.
4. Reveal shows the tilted hero on Night; haptic fires. Tap Done → Profile.
5. Swipe-delete the new wristband; tap Undo; it returns.

---

## F5 — Profile, wristbands, wristband detail

**Goal.** A user's own profile, their collection grouped by Year / Venue / Score,
stacks that expand, and one wristband detail screen.

**Screens.** `V4Profile.dc.html` (B13), `V4Ticket.dc.html` (B14).

**Data / Supabase.**
- Reads from `wristbands` joined to `events`; aggregate stats computed on-device
  from the fetched rows for MVP (no RPC required yet).

**Acceptance criteria.**
1. Profile shows avatar, display name, username+city, followers/following counts.
2. Four stat cells (shows / artists / avg / venues) grouped on a hairline band.
3. Group segmented control toggles Year / Venue / Score; collapsed groups show the
   stack composition; expanding fans items down with the Default spring.
4. Wristband detail shows hero wristband, three stat tiles (rank / everyone's avg /
   friends there), note, photos grid, "With" avatars, "See the event" row.
5. Matches `V4Profile.dc.html`, `V4Ticket.dc.html` and passes the wristband-ui
   checklist.

**Demo script.**
1. Open Profile. Confirm counts are right.
2. Toggle Year → Venue → Score; expand a stack with a tap.
3. Tap a wristband; detail opens with its hero and note.
4. Back; tap another; confirm interrupt mid-animation feels natural.

---

## F6 — Lineup

**Goal.** A ranked view of your wristbands, best night first, with a scope control.
Interactive deck prototype (`V4LabDeck.dc.html`) is deferred to F12.

**Screens.** `V4Lineup.dc.html` (B12).

**Data / Supabase.** Reads from `wristbands` for the current user.

**Acceptance criteria.**
1. Rank column (1, 2, 3 … with distinct type weight for top 3), 44pt DateTile, event
   name, score big-type on the trailing edge.
2. Scope segmented (All time / This year / Festivals only).
3. Rows separated with hairlines; tapping a row opens wristband detail.
4. Matches `V4Lineup.dc.html` and passes the wristband-ui checklist.

**Demo script.**
1. Open Lineup. Top row has your best score.
2. Change scope to Festivals only; list filters.
3. Tap row 1; Wristband detail opens.

---

## F7 — Social (follows, Feed, "I was there too", friend profile, Activity)

**Goal.** Follow people, see their wristbands in the Feed, jump into Log via
"I was there too", see a friend's profile, and get activity notifications.

**Screens.** `V4Home.dc.html` (B01), `V4Activity.dc.html` (B15), `V4Friend.dc.html`
(B16).

**Data / Supabase.**
- `follows` reads/writes with RLS (insert/delete self only; select all).
- `notifications` (user_id, kind, payload jsonb, read_at, created_at) + RLS;
  triggers on `follows`, `wristbands` to fan out "<name> was at your show" and
  "<name> started following you".
- Feed query: wristbands where `user_id in (select followee from follows where
  follower = me)` ordered by `created_at desc`, limit 50.

**Acceptance criteria.**
1. Feed shows weekly events carousel at the top, Friends/Everyone segmented, then
   feed cards: avatar+name+time, friend wristband (Ink), optional note, "I was there
   too" pill, like/comment counts (read-only for MVP).
2. "I was there too" opens the Log sheet pre-filled with that event.
3. Activity bell on Feed header shows an orange unread dot when there are unread
   notifications; tapping opens B15.
4. Friend profile shows "You were both there" when there are shared events.
5. Matches `V4Home.dc.html`, `V4Activity.dc.html`, `V4Friend.dc.html` and passes the
   wristband-ui checklist.
6. New tables have RLS in the same migration, verified by CI.

**Demo script.**
1. Open Feed. Scroll through friends' wristbands.
2. Tap "I was there too" on one; Log sheet opens with that event.
3. Tap the bell; Activity opens; tap Follow back on an entry.
4. From Feed, tap a friend's avatar; their profile opens with "You were both there".

---

## F8 — Share to story

**Goal.** From Reveal or Wristband detail, share a formatted image to the system
share sheet (Instagram/TikTok story-safe). Three layout options.

**Screens.** `V4Share.dc.html` (B11).

**Data / Supabase.** None beyond fetching the wristband. Image is rendered client-
side with `ImageRenderer`.

**Acceptance criteria.**
1. Share lives on Night; three layout picks (full event hero, stub-only, name-only);
   one orange primary "Share"; opens `ShareLink`.
2. Image renders at 1080×1920; wordmark + score are included.
3. Matches `V4Share.dc.html` and passes the wristband-ui checklist.

**Demo script.**
1. From Reveal, tap Share. Sheet opens on Night.
2. Tap each layout; preview updates.
3. Tap Share; system share sheet appears; save to Photos; confirm image is correct.

---

## F9 — Rest of onboarding (post-MVP)

**Goal.** After Apple sign-in and username, run the intro slides and the collect-
your-tastes steps. Every optional step skips.

**Screens.** A01 `V4Intro1`, A02 `V4Intro2`, A03 `V4Intro3`, A10 `V4Photo`,
A11 `V4Artists`, A12 `V4City`, A13 `V4Friends`, A14 `V4Notify`, A15 `V4Ready`.

**Data.** Writes `profiles.{display_name, avatar_url, city}` and
`favourite_artists` (user_id, artist_name) with RLS.

**Acceptance criteria.** Each step skips; progress bar shows step N of 6; A15 shows
three nearby events ready to log.

**Demo script.** Fresh install → sign in → username → walk through 6 slides →
Ready → log first show.

---

## F10 — Settings, account, delete (post-MVP)

**Goal.** Give users control: settings, edit profile, email + password (for the
later email-auth users), and account deletion with a true confirmation.

**Screens.** B17 `V4Settings`, B18 `V4EditProfile`, B19 `V4Account`, B20
`V4Delete`. Email/password auth screens A05–A08 live here.

**Acceptance criteria.** Delete runs a Supabase edge function that cascades the
user's rows and revokes the session.

**Demo script.** Settings → Edit profile → change name → save → Delete account →
type username to confirm → sign-in screen.

---

## F11 — Tours, festivals, artist page, filters, imports (post-MVP)

**Goal.** Fill in Discovery: an artist page with a bio and top shows, a tour page,
a festival schedule, a sort/filter sheet, and real Ticketmaster/JamBase imports.

**Screens.** B04 `V4Filters`, B05 `V4Artist`, B06 `V4Tour`, B07 `V4Festival`.

**Acceptance criteria.** Imports are per-user background jobs that create new
`events` and link `wristbands` where a user owns a matching ticket history.

**Demo script.** Search → "Night Fever" → Artist page → Tour → Event.

---

## F12 — States, accessibility pass, polish

**Goal.** Walk `V4States.dc.html` and close every gap: skeletons, offline banner,
Reduce Motion/Transparency, AX5 passes, inline errors, the interactive wristband
deck (`V4LabDeck.dc.html`).

**Screens.** `V4States.dc.html` plus a pass over every screen.

**Acceptance criteria.** Every screen has empty / loading / error / offline /
AX5 previews; the deck ships on Wristband detail; VoiceOver passes a scripted
walkthrough.

**Demo script.** Airplane mode → open Feed → cached feed shows with the banner →
re-connect → Retry → fresh data.

---

# Tickets

Rules: each ticket is a tracer-bullet vertical slice sized for one `/dev` pass. Every
new table ships with RLS policies in the same migration and is verified in CI.
UI tickets must match their spec file and pass the wristband-ui checklist.

## F0 — Foundation

### F0-01 design-tokens
- **Blocked by**: None
- **What to build**: As a developer, I can use `Color.wbOrange`, `Color.wbInk`,
  `Color.wbPaper`, `Color.wbFill`, `Color.wbHairline`, `Color.wbSecondary`,
  `Color.wbOrangeText`, `Color.wbDanger`, `Color.wbNight`, `Color.wbBandOrange` in
  any view, with values from the asset catalog supporting Any/Dark; I can also use
  `Spacing.{xxs,xs,sm,md,lg,xl,xxl}` and `Radius.{row,field,hero,poster,sheet}`.
- **Spec**: `screens/V4System.dc.html` (Colour roles + Layout + Radii panels).
- **Acceptance criteria**:
  - [ ] All colour tokens exist as named asset-catalog colour sets with Any value;
        Dark values for `wbPaper`, `wbFill`, `wbHairline` set per spec; TBD values
        open-questioned, not invented.
  - [ ] Spacing and radii exist as Swift `enum` namespaces with CGFloat statics.
  - [ ] No raw hex, point values or Color.orange remain in any file outside
        `Shared/Design/`.
  - [ ] Matches `V4System.dc.html` and passes the wristband-ui checklist.

### F0-02 typography-fonts
- **Blocked by**: F0-01
- **What to build**: As a developer, I can use `Font.wbDisplay`, `.wbLargeTitle`,
  `.wbTitle`, `.wbHeadline`, `.wbBody`, `.wbCaption`, `.wbOverline` anywhere and
  get Plus Jakarta Sans in the right weight, with Dynamic Type scaling and tabular
  figures.
- **Spec**: `screens/V4System.dc.html` (Type panel).
- **Acceptance criteria**:
  - [ ] Plus Jakarta Sans weights 500 / 600 / 700 / 800 are bundled and registered
        in `Info.plist` `UIAppFonts`. Bagel Fat One is bundled for the wordmark.
  - [ ] Each token uses `Font.custom(_:size:relativeTo:)` with the style listed in
        `tokens.md` and `.monospacedDigit()`.
  - [ ] An AX5 preview on a sample screen shows rows growing without truncation.
  - [ ] Matches `V4System.dc.html` and passes the wristband-ui checklist.

### F0-03 motion-haptics
- **Blocked by**: None
- **What to build**: `Motion.standard / .flick / .arrival / .reduced` and
  `Haptics.land()`, `.selection()`, `.sheetOpen()`, `.delete()` are usable from
  views, following the four allowed moments.
- **Spec**: `screens/V4Motion.dc.html`.
- **Acceptance criteria**:
  - [ ] Spring values match `motion.md`.
  - [ ] Haptics use `.sensoryFeedback(_:trigger:)` where possible.
  - [ ] `accessibilityReduceMotion` swaps springs for `Motion.reduced`.
  - [ ] Matches `V4Motion.dc.html` and passes the wristband-ui checklist.

### F0-04 wristband-view-datetile
- **Blocked by**: F0-01, F0-02
- **What to build**: `WristbandView(wristband:size:variant:)` renders row and hero
  for `.yours`, `.friend`, `.notLogged` with notches cut in the page colour; a
  standalone `DateTile(month:day:filled:)` for dense lists.
- **Spec**: `screens/V4System.dc.html` (The wristband panel).
- **Acceptance criteria**:
  - [ ] Anatomy matches: date stub, perforation, body, score ring, barcode (hero
        only), serial (hero only).
  - [ ] VoiceOver label is one combined element per the three variant templates
        from `components.md`; perforation, serial, barcode are hidden.
  - [ ] AX5 preview grows the row; nothing truncates.
  - [ ] `#Preview` covers all six size × variant combinations at default and AX5.
  - [ ] Matches `V4System.dc.html` and passes the wristband-ui checklist.

### F0-05 button-styles
- **Blocked by**: F0-01, F0-02, F0-03
- **What to build**: `ButtonStyle`s for Ink, Orange, Fill, Text (ink / orange) and
  Pill; a `StickyActionBar` wrapper that places a 54pt primary over
  `.ultraThinMaterial`.
- **Spec**: `screens/V4System.dc.html` (Controls panel).
- **Acceptance criteria**:
  - [ ] Press scale 0.97 at 100ms; disabled uses Fill + Secondary; no opacity used
        for disabled.
  - [ ] Reduce Motion drops the press scale.
  - [ ] Primary buttons are 54pt tall and bottom-anchored; pills 36pt with a 44pt
        hit area.
  - [ ] Matches `V4System.dc.html` and passes the wristband-ui checklist.

### F0-06 app-shell-tabs
- **Blocked by**: F0-01, F0-02, F0-05
- **What to build**: App root replaces the template Hello World with a floating
  pill tab bar (Feed, Lineup, Profile) plus the orange `+` circle; each tab owns a
  `NavigationStack` with a placeholder screen; `+` opens a stub sheet.
- **Spec**: `screens/V4Home.dc.html` (tab bar), `screens/V4States.dc.html` (tab bar
  on empty state).
- **Acceptance criteria**:
  - [ ] Tab bar sits on `.ultraThinMaterial` 64pt tall, 32pt radius, 16pt side inset.
  - [ ] The `+` has `.accessibilityLabel("Search events")`.
  - [ ] Reduce Transparency swaps material for solid Paper.
  - [ ] Matches `V4Home.dc.html` and passes the wristband-ui checklist.

### F0-07 supabase-schema
- **Blocked by**: None (can run in parallel with F0-01..06)
- **What to build**: Supabase migrations create `profiles`, `events`, `wristbands`,
  `follows`, `saved_events` with the fields listed in F0 above and the RLS
  policies for each. Seed script loads 10 sample events.
- **Spec**: N/A (data-only ticket).
- **Acceptance criteria**:
  - [ ] Every table has RLS policies in the same migration.
  - [ ] `profiles.username` is `citext` and uniquely indexed; format check enforced.
  - [ ] `wristbands` enforces unique(user_id, event_id) and `score` in 0..10.
  - [ ] Migrations run clean against a fresh database in CI (verified by
        `supabase db reset`).

### F0-08 supabase-client
- **Blocked by**: F0-07, user approval of `supabase-swift`
- **What to build**: `SupabaseClient.shared` reads URL + anon key from an
  untracked `.xcconfig` → bundle Info keys → environment, with a `@MainActor`
  `AuthStore: @Observable` that exposes current user and sign out.
- **Spec**: N/A (plumbing).
- **Acceptance criteria**:
  - [ ] No secrets in git; `.xcconfig` and `.env*` are gitignored.
  - [ ] A minimal unit test fetches the first event row with the anon key.
  - [ ] No Supabase code lives in a view; only in `@Observable` stores.

### F0-09 ci-workflow
- **Blocked by**: F0-07
- **What to build**: Two GitHub Actions workflows: `ios.yml` (macos-latest, Xcode
  26.4, xcodebuild build + `-only-testing:wristbandTests`) and `supabase.yml`
  (ubuntu-latest, supabase CLI, `supabase db reset` against the migrations and
  seed).
- **Spec**: N/A.
- **Acceptance criteria**:
  - [ ] Both workflows go green on `main`.
  - [ ] `ios.yml` detects an available simulator using the snippet from `CLAUDE.md`.
  - [ ] `supabase.yml` fails if any new table lacks an RLS policy (check via a SQL
        guard in the test migration).

## F1 — Auth

### F1-01 splash-screen
- **Blocked by**: F0-02, F0-06
- **What to build**: A00 Splash shows a full-bleed Orange paper with the three-ring
  mark and the Bagel Fat One wordmark at the bottom; routes to Welcome (if no
  session) or Feed (if signed in) after the launch image finishes.
- **Spec**: `screens/V4Splash.dc.html`.
- **Acceptance criteria**:
  - [ ] No additional controls; the whole screen is tappable in the mock but the
        real screen auto-advances.
  - [ ] Matches `V4Splash.dc.html` and passes the wristband-ui checklist.

### F1-02 welcome-apple-only
- **Blocked by**: F1-01, F0-05
- **What to build**: A04 shows the tilted hero wristband, the "Start your
  collection." headline, and a single "Continue with Apple" ink-filled button.
  Google and email are omitted per the MVP decision.
- **Spec**: `screens/V4Welcome.dc.html` (Apple-only variant).
- **Acceptance criteria**:
  - [ ] Matches `V4Welcome.dc.html` for layout, type and copy; Google and email
        buttons are not rendered.
  - [ ] Terms/Privacy line is present.
  - [ ] Passes the wristband-ui checklist.

### F1-03 apple-signin-wiring
- **Blocked by**: F1-02, F0-08
- **What to build**: Tapping Continue with Apple opens the Apple sheet, creates a
  Supabase session from the Apple identity token, and lands the user on A09
  Username (first time) or the Feed (returning).
- **Spec**: `screens/V4Welcome.dc.html` plus Apple docs.
- **Acceptance criteria**:
  - [ ] A `handle_new_user` trigger creates the `profiles` row.
  - [ ] Returning users skip A09 and land on Feed.
  - [ ] Cancel from Apple sheet returns the user to A04 with no error toast.

### F1-04 username
- **Blocked by**: F1-03, F0-04
- **What to build**: A09 enforces the 3–20 lowercase + digits + `._` rule, debounced
  taken-check against `profiles.username`, inline helper text and the disabled-fill
  style when invalid.
- **Spec**: `screens/V4Username.dc.html`.
- **Acceptance criteria**:
  - [ ] Error colour is only paired with error text (never colour alone).
  - [ ] Available suggestions appear when taken; tapping one replaces the field.
  - [ ] Continue saves username and transitions to Feed with the Default spring.
  - [ ] Matches `V4Username.dc.html` and passes the wristband-ui checklist.

### F1-05 sign-out
- **Blocked by**: F1-03, F0-06
- **What to build**: Profile header has a settings glyph that opens an interim
  sheet with a single Sign out row (full Settings ships in F10). Sign out clears
  the Supabase session and returns to Splash.
- **Spec**: `screens/V4Profile.dc.html` (settings icon top-right).
- **Acceptance criteria**:
  - [ ] Sign out flows do not crash if the network is down.
  - [ ] Passes the wristband-ui checklist.

## F2 — Events and search

### F2-01 event-seed-and-model
- **Blocked by**: F0-07
- **What to build**: An `Event` Swift model, an `EventsStore: @Observable` that
  reads from Supabase, and a seed file of ~30 events that CI loads.
- **Spec**: N/A (data).
- **Acceptance criteria**:
  - [ ] Full-text search works on `name` + `venue_name` via a Postgres `tsvector`
        column.
  - [ ] Unit tests cover decoding and the search query.

### F2-02 search-start
- **Blocked by**: F2-01, F0-06
- **What to build**: Tapping `+` opens B02: "Were you there?" list of the last 7
  days of events in the user's city (Band orange DateTile if they already logged,
  Fill DateTile otherwise), Recent searches below, Browse chips, Can't find row.
- **Spec**: `screens/V4SearchStart.dc.html`.
- **Acceptance criteria**:
  - [ ] Recent searches persist across launches (UserDefaults).
  - [ ] Matches `V4SearchStart.dc.html` and passes the wristband-ui checklist.

### F2-03 search-results
- **Blocked by**: F2-02
- **What to build**: B03 search results with the live text field (ink-outlined
  Fill), segmented tabs (All / Shows / Tours / Festivals / People), result rows,
  and the empty "Nothing for X" state.
- **Spec**: `screens/V4Search.dc.html`.
- **Acceptance criteria**:
  - [ ] Debounced server query (250ms).
  - [ ] Tour / Festival / People rows exist as empty-state stubs for later features
        (People uses placeholder data in F2, real follows from F7).
  - [ ] Matches `V4Search.dc.html` and passes the wristband-ui checklist.

### F2-04 request-this-show
- **Blocked by**: F2-03, F0-07
- **What to build**: The Request CTA inserts into `event_requests` with RLS
  (`insert: self; select: admin`). A toast confirms.
- **Spec**: `screens/V4States.dc.html` ("Search: no results" tile).
- **Acceptance criteria**:
  - [ ] `event_requests` table + RLS ship in the same migration, verified in CI.
  - [ ] Passes the wristband-ui checklist.

## F3 — Event detail

### F3-01 event-detail
- **Blocked by**: F2-01, F0-04, F0-05
- **What to build**: B08 Event with the Night radial-gradient hero, Back/Save/Share
  circle buttons, score + histogram, Friends-who-were-there list, Details rows,
  sticky "I was there" orange bar on ultraThinMaterial.
- **Spec**: `screens/V4Event.dc.html`.
- **Acceptance criteria**:
  - [ ] The hero header scales up from the row it came from (shared matched
        geometry effect) with the Default spring; back dismisses the inverse.
  - [ ] Saved state toggles the bookmark icon; count updates optimistically.
  - [ ] Matches `V4Event.dc.html` and passes the wristband-ui checklist.

## F4 — Log and collect

### F4-01 log-sheet
- **Blocked by**: F3-01, F0-03, F0-04
- **What to build**: B09 Log as a `.large`-detent sheet: hero wristband preview that
  updates with the slider live, "Your rating" + word + big number, note textarea,
  photos placeholder, visibility row, bottom orange "Collect wristband".
- **Spec**: `screens/V4Log.dc.html`, `screens/V4LabSheet.dc.html` (gesture ref).
- **Acceptance criteria**:
  - [ ] Slider is adjustable via VoiceOver (`accessibilityAdjustableAction`) and
        announces "X out of 10".
  - [ ] Rating step haptic fires per step (`.selection`).
  - [ ] Sheet drag matches the V4Motion "Log sheet" row.
  - [ ] Matches `V4Log.dc.html` and passes the wristband-ui checklist.

### F4-02 log-persist
- **Blocked by**: F4-01, F0-07, F0-08
- **What to build**: Collect inserts a row in `wristbands` (idempotent per user +
  event); on failure the write is kept in a local queue (SwiftData) and shown as
  "Will post when you're back online." on Reveal.
- **Spec**: `screens/V4States.dc.html` ("Action failed: saving a wristband" tile),
  V4Motion row "Collect the wristband".
- **Acceptance criteria**:
  - [ ] The local queue flushes when connectivity returns.
  - [ ] Edit on an existing wristband updates the same row (no duplicates).

### F4-03 collected-reveal
- **Blocked by**: F4-02, F0-03
- **What to build**: B10 Reveal on Night: wordmark at top, "Collected." headline,
  the collected hero tilted -5° with drop-shadow and an orange glow behind,
  "Your #N show of M" shortcut (optional on first iteration if Lineup not ready),
  Share CTA, Done.
- **Spec**: `screens/V4Reveal.dc.html`, V4Motion "Collect the wristband".
- **Acceptance criteria**:
  - [ ] Haptic `.success` fires on the frame the wristband lands (not on API
        return).
  - [ ] Reduce Motion replaces flight with a 0.2s cross-fade; haptic still fires.
  - [ ] Done returns to Profile and the new wristband appears in its collection.
  - [ ] Matches `V4Reveal.dc.html` and passes the wristband-ui checklist.

### F4-04 wristband-remove-undo
- **Blocked by**: F4-02
- **What to build**: Swipe-left on a wristband row reveals Delete; full-swipe or
  tap commits; a 5s toast shows Undo; `.warning` haptic on commit.
- **Spec**: `screens/V4States.dc.html` ("Success with undo" tile), V4Motion "Remove
  a wristband".
- **Acceptance criteria**:
  - [ ] Undo reverse-animates the row to its original position.
  - [ ] Failed deletes restore the row and show a toast.

## F5 — Profile and wristbands

### F5-01 profile-screen
- **Blocked by**: F4-02, F0-04, F0-05, F0-06
- **What to build**: B13 Profile with avatar, name, handle + city, followers /
  following counts, stat band (shows / artists / avg / venues), Your taste cards,
  Ticketmaster import row (stubbed), grouped wristbands (Year / Venue / Score)
  with stacks that expand.
- **Spec**: `screens/V4Profile.dc.html`.
- **Acceptance criteria**:
  - [ ] Group segmented control animates open with the Default spring; tapping a
        stack fans items down 40ms apart.
  - [ ] Stats are correct against the current user's wristbands.
  - [ ] Matches `V4Profile.dc.html` and passes the wristband-ui checklist.

### F5-02 wristband-detail
- **Blocked by**: F5-01, F3-01
- **What to build**: B14 Wristband detail with hero wristband, three stat cells
  (your rank / everyone's average / friends there), note, Photos grid, With
  avatars, "See the event" link row, sticky Edit + Share bar.
- **Spec**: `screens/V4Ticket.dc.html`.
- **Acceptance criteria**:
  - [ ] Edit opens Log pre-filled with the current rating and note.
  - [ ] Matches `V4Ticket.dc.html` and passes the wristband-ui checklist.

## F6 — Lineup

### F6-01 lineup-screen
- **Blocked by**: F5-01
- **What to build**: B12 Lineup: title "Lineup", summary caption, scope segmented
  (All time / This year / Festivals), ranked rows with number, DateTile, event
  name + venue + year, big-type score.
- **Spec**: `screens/V4Lineup.dc.html`.
- **Acceptance criteria**:
  - [ ] Ties sort by date descending.
  - [ ] Matches `V4Lineup.dc.html` and passes the wristband-ui checklist.

## F7 — Social

### F7-01 follows
- **Blocked by**: F0-07, F0-08
- **What to build**: `follows` reads/writes, a `Follow` button that toggles between
  Follow / Following / Follow back, a `FriendsStore: @Observable`.
- **Spec**: `screens/V4Friend.dc.html`, `screens/V4Activity.dc.html`.
- **Acceptance criteria**:
  - [ ] Follow / unfollow is optimistic with rollback on failure.
  - [ ] `follows` RLS: insert/delete self, select all.

### F7-02 feed
- **Blocked by**: F7-01, F0-04, F0-06
- **What to build**: B01 Feed: wordmark + Activity bell with unread dot, search
  bar entry, "This week in Edmonton" carousel, Friends/Everyone segmented, feed
  cards (avatar + name + time, ink wristband row, optional note, "I was there
  too" pill, like+comment counts).
- **Spec**: `screens/V4Home.dc.html`.
- **Acceptance criteria**:
  - [ ] Pull-to-refresh reloads the feed.
  - [ ] Empty state matches `V4States.dc.html` "New account: nothing collected".
  - [ ] Matches `V4Home.dc.html` and passes the wristband-ui checklist.

### F7-03 i-was-there-too
- **Blocked by**: F7-02, F4-01
- **What to build**: Tapping "I was there too" on a feed card opens the Log sheet
  pre-filled with that event.
- **Spec**: `screens/V4Home.dc.html` (feed card action row).
- **Acceptance criteria**:
  - [ ] If the user already has a wristband for that event, it opens Edit instead.

### F7-04 activity
- **Blocked by**: F7-01, F0-07
- **What to build**: B15 Activity: list of notifications (started following you,
  was at your show, friend logged their first wristband), Follow-back pill.
  Notifications are inserted by Supabase triggers on `follows` and `wristbands`.
- **Spec**: `screens/V4Activity.dc.html`, `screens/V4States.dc.html` ("Permission
  denied: notifications").
- **Acceptance criteria**:
  - [ ] Unread dot on the Feed bell clears when Activity is opened.
  - [ ] `notifications` ships RLS in the same migration.
  - [ ] Matches `V4Activity.dc.html` and passes the wristband-ui checklist.

### F7-05 friend-profile
- **Blocked by**: F7-01, F5-01
- **What to build**: B16 Friend: avatar, name + city + "follows you" tag, Following
  + Share buttons, stat band with "in common" highlighted orange, "You were both
  there" section, "<name>'s wristbands" ink wristband grid.
- **Spec**: `screens/V4Friend.dc.html`.
- **Acceptance criteria**:
  - [ ] "In common" uses the computed overlap of event_ids.
  - [ ] Matches `V4Friend.dc.html` and passes the wristband-ui checklist.

## F8 — Share to story

### F8-01 share-to-story
- **Blocked by**: F4-03, F5-02
- **What to build**: B11 Share on Night: three layout options rendered live via
  `ImageRenderer`, one orange "Share" button opening the system `ShareLink`.
- **Spec**: `screens/V4Share.dc.html`.
- **Acceptance criteria**:
  - [ ] Rendered image is 1080×1920 and includes the wordmark + score.
  - [ ] Matches `V4Share.dc.html` and passes the wristband-ui checklist.

---

## F9–F12 ticket titles (listing only)

### F9 Onboarding
- F9-01 intro-slides
- F9-02 photo-and-name
- F9-03 favourite-artists
- F9-04 city
- F9-05 find-friends
- F9-06 notifications-opt-in
- F9-07 ready-first-wristband

### F10 Settings and account
- F10-01 settings-screen
- F10-02 edit-profile
- F10-03 email-password-auth
- F10-04 account-email-password
- F10-05 delete-account

### F11 Discovery extras
- F11-01 filters-and-sort
- F11-02 artist-page
- F11-03 tour-page
- F11-04 festival-schedule
- F11-05 ticketmaster-oauth-import
- F11-06 jambase-import

### F12 States and polish
- F12-01 skeleton-loaders-pass
- F12-02 offline-banner-and-queue
- F12-03 reduce-motion-pass
- F12-04 reduce-transparency-pass
- F12-05 ax5-dynamic-type-pass
- F12-06 inline-error-states-pass
- F12-07 wristband-deck-prototype (V4LabDeck)
- F12-08 dark-appearance-tokens
