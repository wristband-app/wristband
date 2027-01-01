# Progress

## Resume (2027-01-01)

### Explore and search hierarchy

Owner feedback, branch `feat/explore-search-hierarchy`, on top of #278. Search opens on Artists, and the picker
is Artists / Shows / All; venues are found under All. Suggestions and matches share one card and one row
style. "daniel caesar edmonton" lists the artist, then their Edmonton shows under them. Explore cards lead with
the artist, then the place, without the "matches your interest" line. The date sits in a strip under the photo,
and a show without a photo gets its pattern and a microphone.

Artist results start on the artist and are grouped: within 300 km of your city, your country, then
international. Rows are titled by city, with "Artist - Tour" or "Artist at Festival" under it. Tour and festival
names need `20270101120000_artist_shows_billing.sql` on the hosted project (owner `db push`); until then
the row names the artist only.

### "Who were you with?" invites

Branch `feat/went-with-invites`, on top of the search branch. Saving someone under "Who were you with?" sends
them an Activity row and a push. They show under "With" once they accept or collect the show; "Not me" takes them
off. A private wristband invites nobody and answers nothing. Still visible only to the wristband's owner.
Needs `20270101130000_went_with_invites.sql` (owner `db push`) before the app, and `send-push` redeployed.

"Invite a friend" on the log sheet shares a message with people who aren't on the app. It carries no link and
joining doesn't confirm them: that needs an App Store page or a domain with universal links.

## Resume (2026-12-27, redesign)

### v8 redesign

Every screen follows `design/v8/` (approved 2026-12-27). Each show has a colour and pattern picked
from its event ID. My Shows and Profile are one **Stack** tab, opening on Ranked. The tab bar is the
native Liquid Glass one with a separate + (`TabRole.prominent` on the iOS 27 SDK, search role on 26),
not the custom bar drawn in v8. This replaces the older decisions on having no + (#144), the four tabs, orange
bands for your own shows and Plus Jakarta Sans titles (now Bricolage Grotesque, OFL).

New: year recap, side-by-side stacks on friend profiles, share stickers, the feed grouped by show with
"Were you there?", a tie-breaker for equal scores, and "Who were you with?" (visible only to you).
Onboarding is six steps: username, photo, artists, city, people, first shows. The intro slides, the
location step and the notification step are gone; location is asked on the city step and
notifications after collecting.

All migrations through `20261227120000_ties_companions.sql` are on the hosted project (pushed
2026-12-27). 1.0 (2) is on TestFlight for the Internal group; Xcode sets the build number at upload.

After the first phone test: the stack on Collected is centred, content loads show pulsing skeletons
(`Shared/Components/Skeleton.swift`; spinners only for an action in progress), and Explore cards,
search hits and the artist banner show the artist's photo again.

### Photo-first feed posts

Feed posts follow "A. Strapped on" in the [Feed post redesign](https://claude.ai/artifact/UQoozNijDgLsEVZJ9ikRhY)
canvas (approved 2026-12-27), which replaces the feed card in `design/v8/Main.dc.html`. Photos are always
cropped to 4:5, because their size isn't stored and the feed would jump as they load. Branch
`feat/feed-photo-posts` builds on `feat/skeletons-photos-centering` (#267).

### Add your show

"Can't find your show?" now adds the show instead of sending a request (`20261228130000_add_show.sql`,
`Search/AddShowSheet.swift`). It also sits under results, as v8 draws it. App Store reviews of Momento,
Gigvault and Concert Archives complain about exactly this gap. `add_show()` returns the show we already
have when the artist, date and venue or city match. Added shows are found by search but never suggested.
Hosted `db push` is an owner step, and until it runs Add shows "We couldn't add your show."

### Feed query speed

`20261228120000_discover_feed_speed.sql` adds `wristbands_created_idx` and rewrites `discover_feed` to
read the newest visible community posts first. The old version block-checked every wristband per page.
On in-memory Postgres 17 with synthetic data, 40,000 wristbands went from 237 ms to 5 ms and 10,000 from
62 ms to 4 ms, with identical rows over 8 pages. No Swift changes. Hosted `db push` is an owner step.

### Launch audit fixes (2026-12-28)

Branch `fix/launch-audit`. App and server changes ship together: run the hosted `db push`
(`20261228160000_launch_safety.sql`) and deploy `import-events` and `send-push` **before** the build
that uses them, or like and reply counts stay empty.

- A failed or slow (8 s) profile read opens the app instead of the username screen, which could
  replace an existing name.
- "Friends who went" was failing for everyone: `wristband_companions` gave `wristbands` a second link
  to `profiles`, so embeds must name `wristbands_user_id_fkey`.
- Replies use the note filter (`hidden`), can be reported, blocked or deleted, and are rate-limited.
- Clients can no longer set `created_at` on a wristband. Notes, cities and requests have length limits.
- With no signal the log sheet still opens; such a draft never blanks an existing wristband
  (`LogDraft.keepsExistingValues`). A log the server refuses stays queued and the user is told.
- Feed photos are cached on disk for two weeks and removed at sign-out. Smaller feed versions are not
  done: Supabase image resizing needs a paid plan.
- The location sent is rounded to 0.01 degrees, so the "coarse location" privacy answer is right.
- The Google button is hidden (`WelcomeView.isGoogleEnabled`) until the provider is on.

Owner steps: GitHub Pages for `wristband-web` (private repo, Terms and Privacy links return 404),
custom SMTP plus the code template, the Supabase plan, and a reviewer test account.

## Resume (2026-12-27)

### Sign-in options and TestFlight prep

Google (Supabase OAuth) and email + password sign-in with verification and reset, account
settings, profile connections, and the Explore and onboarding polish on
`feat/auth-sign-in-options`. Merged `main` through #261 and kept the Debug guest path beside the
new buttons. The app icon is `favicon.svg` rendered square at 1024 with no alpha. Info.plist
declares no non-exempt encryption.

Debug and Release builds, all 1,361 unit tests and the launch test passed. Real Google and email
sign-in have not been tried on a device.

Owner steps still open: the redirect URLs in the dashboard, and the Google provider, which is off on
the hosted project ([auth.md](docs/launch/auth.md)). Never run `supabase config push`: it would turn
off Sign in with Apple.

## Resume (2026-12-22)

### Latest feature branch

Guest walkthrough, Only me visibility, unrated logs (`score` nullable, ratings stay 0–10), likes and one-level replies, and the launch owner steps. Hosted `db push` and Anonymous sign-ins are still owner steps.

## Resume (2026-12-19)

### Discover #146

Read other people’s visible logs in reverse chronological order under wristband RLS.
The viewer’s own posts stay in My Shows because the social cards offer “I was there too”.
The search button moved into the toolbar so the feed starts directly below it.
The old feed stopped at 50 posts. Load more now pages by 50, breaking timestamp ties by
wristband ID. PR #216 review found that deleting an earlier row could shift the next
page past an unseen post. Each request now starts strictly after the previous page’s
last timestamp and ID in descending order. Keep the raw Postgres timestamp to preserve
microseconds. A refresh replaces the list and invalidates any older pending page.
The existing tests for blocks and visibility remain in force. New probes cover a viewer
with no follows and two authors at the same show. Photos and artist posts belong to #130.

Debug and Release builds and 34 targeted tests passed. The initial full run hit
the onboarding race in #214. With #215 applied, all 1,296 tests passed. The cursor fix passed both builds,
36 focused tests and all 1,298 tests. After syncing main through #256, Debug and Release passed.
The sole failure in 1,299 tests was #210, the same live EventsRecentLiveTests
statement timeout (57014) recorded on main dcb7807. Verify visibility probes in CI.

Synced #216 with main at 2194c18 and preserved the feed changes. Debug and Release builds and all 1,320 unit tests passed. CI will run the database visibility probes.

### Explore #205

Choose artwork only from the filtered cluster. Prefer followed artists, then
friends going, then friends interested. Keep the existing date and ID order for
ties. Genre and global popularity are absent from the Explore payload. Refresh
follows on map appearance and after leaving artist results, never on each pan.
Keep successful preferences during transient errors and clear them on viewer change.

Debug, Release and 141 targeted tests passed. The full run had one failure among
1,309 tests, the live recent-events timeout (#210), previously reproduced on main.
GitHub billing blocked #216, #217 and #218. Keep CI gates in place. No deployment.

If both sizes of the featured artwork fail, try one distinct URL from the
next ranked show in the filtered cluster. This limits extra downloads while
panning. Keep the total until a photo loads. The build and new ranking test
passed. Of 1,310 tests, only #210 failed (same SQL 57014 timeout as main).

Synced #220 with main after #224 and #232 landed. Preserved the follow refresh
and venue-source checks in ExploreViewModel and both regression tests. Debug,
Release and all 1,319 tests passed. The live recent-events query took 0.132 s.

### Explore #175

Tap the month heading to pick a year and then a month. The menu and arrows share the same limits, January 2000 through twelve months ahead. Browsing changes only the displayed month, so a range can start before the jump and finish afterwards. Debug build and all 1,309 tests passed, including both new calendar boundary tests. Visual verification remains outstanding.

Synced #225 with main at 2194c18 and preserved the month and year picker changes. Debug and Release builds and all 1,330 unit tests passed.

### Explore #204

- Use the earliest show with a photo in the current filtered cluster. The existing start-time and ID order keeps the image stable across input order changes. Show the remaining count beside the photo and the total while loading or on failure.
- Keep the existing tap behavior. Zoom when pins can separate and list shows when they share a location. VoiceOver announces the full count and action.
- Keep the authentication checkout untouched. Use a separate shipping checkout and exclude the package resolver’s automatic lockfile change from commits.

Debug and Release builds and 139 targeted Explore tests passed. The full suite had one failure in 1,306 tests. Clean main at 3f6bef5 reproduced the same single failure in 1,305 tests. The live recent-events query timed out with Postgres 57014 (#210). Keep that test enabled and track the database problem separately. The map has not been checked visually on a signed-in device.

### Artist results #203

Load the full photo, thumbnail and attribution together from the authenticated artist
row. Retain the monogram on failure and reject uncredited Wikimedia URLs. Scroll the
expanded header with dates so large text can move out of the way. Keep the collapsed
panel compact with the artist name and drag handle.

Debug and Release passed after adding the preview’s UIKit import. All 58 targeted
tests passed. The only failure across 1,309 tests was the live query timeout #210,
also seen on clean main dcb7807. AX5 and credited photo previews are available.
Signed-in visual checks remain outstanding.

Review #217 found that the collapsed panel cut off long artist names. At accessibility
sizes the full name wraps and scrolls below the drag handle. Tapping it expands
the results. Added a long-name AX5 preview. Debug, Release, 31 focused tests and
all 1,309 tests passed after this change. Visual verification remains outstanding.

After #226 merged, retained independent photo and genre loading and placed the
credited header above the genre labels and dates. Both AX5 previews remain.
Debug, Release and all 1,321 tests passed. No signed-in visual check.

After #229 merged, kept photo and similar-show requests independent and retained
the long-name and recommendations AX5 previews. Debug, Release and all 1,333
unit tests passed. Signed-in visual verification remains outstanding.

### My Shows festival scope #221

Read the category only on profile event embeds. Festivals includes explicit
festival tags even after score edits. No title matching or inference for missing
and unknown categories. The shared Event projection remains unchanged for search
and other RPCs. Debug build passed. The full run reused those binaries. ProfileReader,
Lineup model and LineupViewModel passed. The only failure in 1,309 tests was
the live recent-events timeout #210, also reproduced on main.

### Next decisions

- #202 now uses the other size of the same photo once on download failure. This keeps the artist credit and the cluster count correct. If both fail, retain the existing poster or count. PR #212 supplies missing concert artwork at read time after the owner applies the migration. Hosted coverage remains unmeasured.
- #202 verification passed Debug, Release, 82 targeted tests and the final 1,307-test suite. The initial full run hit #210 and Release caught a preview referencing a Debug-only fixture. Guarding that preview fixed Release. The live query remains intermittent.
- Discover stays the public feed (#146, #129, #130). Include everyone’s public logs and enforce visibility and blocks. Explore stays the map. Review My Shows against the approved designs before changing it.
- Neon reported a quota reset around 11:08 UTC. Continue independent work until then.

### My Shows #219

Keep score ranking as the default. Search the selected scope locally by show,
artist or venue. Most recent uses the date of the show, with rank breaking ties.
Search and sorting keep the original scope ranks and summary so clearing a
query restores the same context. Reuse the Explore search field, retain the
V4Lineup rows and stack the sort menu below the title when space runs out.
Festival category support is tracked separately in #221. Debug and Release passed,
as did all 24 Lineup tests. The only failure in the full 1,310-test run was the
live recent-events timeout (#210), previously reproduced on main. No signed-in
visual verification yet.

## Resume (2026-12-06)

F0–F8 MVP, F9 onboarding, F10 settings and account work, Explore, and F-SEARCH
have merged. Recent additions include the Free search filter (#191), accessibility
polish (#192), and artist photos (#193–#194).

Repository cleanup #199 merged in #200. See `ROADMAP.md` for feature definitions
and `REVISIT.md` for recorded follow-ups.

## 2026-12-19 · Recent events timeout #210

The Swift SDK emits DESC NULLS LAST by default. The existing descending
events_starts_at_idx uses NULLS FIRST. Request that ordering in Search and
the two descending onboarding reads. starts_at is NOT NULL, so this preserves
the displayed order. Date bounds, limits, RLS and timeouts are unchanged.

Compared EXPLAIN (ANALYZE, BUFFERS) on a temporary in-memory PGlite PostgreSQL
18.3 table of 188,000 synthetic events with the same non-null date and index.
For a 730-day window with LIMIT 3, NULLS LAST scanned the table and sent
105,120 matching rows to a top-N sort. NULLS FIRST read three index entries.
Both returned the same three IDs. This demonstrates the plan difference
locally. The project targets PostgreSQL 17 and no hosted plan was collected.

Clean main dcb7807 previously timed out after 3.137 seconds. The configured
live test passed in 0.136 seconds in this run. Debug build and all 1,307
tests passed on the same binaries. No retries or hosted changes.

## Historical implementation notes

### Launch essentials (2026-11-21, branch `feat/launch-essentials`, built on Windows)

Built without a Mac: Swift compile-checked with xtool (iOS 27.2 SDK) in WSL, SQL replayed on
Postgres 16 with a Supabase shim + `rls_guard.sql`, edge functions type-checked and tested with
Deno. **Not yet run:** `xcodebuild test` / simulator previews — do that on the Mac before merging.
- Report / block / content filter (Guideline 1.2), Settings (notifications, blocked accounts,
  Download my data, Terms / Privacy / Contact), Welcome legal links + 13+ birthday check,
  push (APNs registration, `push_tokens`, `send-push`), real events (`import-events`:
  Ticketmaster + MusicBrainz, called when Search is thin), `PrivacyInfo.xcprivacy`.
- Hosted steps (db push, function deploys, secrets, webhook, Apple keys, App Store answers):
  `docs/launch/README.md`. Moderation runbook: `docs/launch/moderation.md`.

### Loop queue completed 2026-11-21 (#103–#117)

At completion, #98 (Apple secrets), the v0.F9 tag and open items in REVISIT.md awaited the user. All hosted pushes were confirmed on 2026-11-21.

NL-1 native tab bar merged (#103). Build in this order, one PR each, `[skip ci]` head commit, merge on local wristbandTests + reviewer APPROVED (user said: build every apparent issue and keep looping). Tick each item when merged.
- [x] Q1 Fix sweep (one PR): Release build (DEBUG-only fixtures in #Previews), disable "I was there" while the wristband check loads/fails, double-push guard on Search `openEvent`.
- [x] Q2 `WristbandView` AX5 date stub fix (once, in the shared component).
- [x] Q3 NL-2 native `.searchable` in the search/log sheet (spec: `.pipeline/native-liquid-glass-navigation/spec.md`).
- [x] Q4 NL-3 native toolbars / back buttons + swipe-back (may split 3a/3b).
- [x] Q5 F9-03 favourite-artists (#91; migration PR first, hosted push is the user's).
- [ ] Q6 F9-04 city (#92) [x merged]. Q7 F9-05 find-friends (#93) [x merged]. Q8 F9-06 notifications-opt-in (#94) [x merged]. Q9 F9-07 ready-first-wristband (#95) [x merged].
- [x] Q10 Polish batch (one PR): artist disc glow `endRadiusFraction`; City check disc `@ScaledMetric`; `Color.white` → token in City/Artists; Ready `whenLabel` cached formatter; failed city-filtered carousel falls back to unfiltered; Artists search typed during load re-runs.
- [x] Q11 Share from Event detail (wire the disabled Share) and Friend profile, reusing F8 Share.
- [x] Q12 (already fixed in #86; tests exist) Offline reload guard: coming back to Feed/Profile/Friend while offline must not swap loaded content for the error screen (`.task` re-runs `load()`; guard so a failed refresh keeps loaded content), plus any other screen with the same pattern.
- [x] Q13 (trimmed) Cleanup batch: status bar dark-on-Night on Share and Reveal; stale "no shadow" comment in `ShareCanvasView`; raw 56/6 sizes in `ShareView`; `WBSegmentedControl` and `WBPillButtonStyle` at AX5.
- Skip: #98 (needs the user's Apple secrets). Then follow-ups from REVISIT.md (F7-06 people search, Share from Event/Friend, offline reload guard).

### Earlier F4–F10 handoff snapshots

**F7-01 follows merged (#74), F7-02 feed merged (#75), F7-03 merged (#76), F7-04a notifications migration merged (#77; hosted push done). F7-04b Activity merged (#78), F7-05 friend profile merged (#79). **F7 done.** F8-01 share-to-story merged (#80). **F8 done: all MVP tickets (F0–F8) closed.** Fixes #81–#84 merged (#85, #86, #87). F10-05a delete account merged (#96 SQL, #97 app; closes #88; hosted push + M1–M6 checks are the user's). F9-01 intro slides merged (#99, closes #89). F9-02 photo and name merged (#100 SQL, #101 step, closes #90 via the 02c PR). Next: F9-03 favourite-artists (#91); F10-05b Apple revoke needs the user's Apple secrets. Loop stopped: F9–F12 are post-MVP and have no GitHub issues yet (user's call). Tags `v0.F5`–`v0.F8` are the user's call. User said keep going (pushes/merges OK). `v0.F5`/`v0.F6` tags still the user's call.** The user said keep developing while away (2026-11-20); F5 demo/preview checks and the `v0.F5` tag (at c8fc130) still wait on them. If usage runs out, wait for the reset and continue without prompting.

Merged since the F4 checkpoint (all CI green, reviewer APPROVED):
- #66 Log pills open the Log sheet; search bar lower. #67 search-as-you-type (`search_events`, pushed). #68 score hidden below 3 ratings (pushed). #70 search "logged" = only your wristbands.
- F5-01 Profile #69 (closes #26). F4-04 swipe-to-remove + undo #71 (closes #25). F5-02 wristband detail #72 (closes #27).
- Tags pushed: v0.F2, v0.F3, v0.F4.

**Next (after the user's go):** F6-01 lineup (#28). Follow-ups queued in REVISIT.md: sticky bar hairline / Edit contrast, WristbandView hero at AX5, segmented-control tokens.

**Disk:** ~4 GB free (needs clearing; see REVISIT). Runs stayed above a 2 GB floor; nothing deleted.

**Done (all merged to main, CI green):**
- F0 (`v0.F0`)
- F1 Auth #47–#53 (`v0.F1` tagged 2026-11-16)
- F2 Events and search #54, #55, #57, #58
- F3 Event detail #59 (F3-01a) and #60 (F3-01b), which closed #21
- Hosted DB is up to date: the user pushed all migrations, including `event_requests` and `event_score`, on 2026-11-17

**F4-01 log-sheet (#22):** merged (#62).
**F4-02 log-persist (#23):** reviewer APPROVED (pass 2), 439/439 unit tests; PR open.

**Next ticket:** F4-03 collected-reveal (#24), branch `feat/f4-collected-reveal`. `EventDetailViewModel.lastOutcome` (`.posted`/`.queued`) is the hook; it replaces the interim Collect toast. Also pending: a small `fix:` PR for the Release build (`return` in `UsernameView` #Previews).

**Waiting on the user:** `v0.F2` and `v0.F3` tags plus demos, the default-decision reviews in REVISIT.md, and Terms/Privacy URLs.

**Autonomy mode (confirmed 2026-11-17 on resume):** merge on reviewer APPROVED + green CI without waiting for the screenshot check; screenshots and defaults go to REVISIT.md. Stop at the F4 checkpoint.

**CI budget: RETIRED 2026-11-22 by the user** (every PR runs full CI again and merges wait for green; minutes now bill to the org; see the CLAUDE.md CI rules). Historical: **CI budget (decided 2026-11-20 by the user):** Actions minutes are at 90% (macOS runners bill 10x on this private repo). Until the monthly reset: batch fixes into fewer PRs and skip iOS CI by putting `[skip ci]` in the PR head commit message; merge on local `wristbandTests` + reviewer APPROVED. The Linux `supabase` job is cheap and may still run when `supabase/` changes. Remove this note after the reset. **Repo moved 2026-11-20 to the `wristband-app` org (`wristband-app/wristband`); Actions minutes now bill to the org — check its plan before relying on CI again.**

**Working notes (proven this session):**
- **Screenshots:** a temporary Swift Testing test hosts the view in `UIWindow(windowScene:)` via `UIHostingController`, sleeps ~1s, then captures with `UIGraphicsImageRenderer` + `window.drawHierarchy(afterScreenUpdates: true)`. Use a window of 402×874 (1400–1600 tall for AX5) and write PNGs to `.pipeline/<feature>/screenshots/`. Delete the test afterwards. `ImageRenderer` drops ScrollViews and NavigationStacks.
- **`rls_guard.sql` probes:** create users with `insert into auth.users (id, aud, role, email)`, and `handle_new_user` makes the profiles. Impersonate with `set local role authenticated` + `perform set_config('request.jwt.claims', format(...), true)`. Never use `SET ... TO <expression>` or `session_replication_role`. Clean up on both the normal and the exception path.
- **Aggregates across other users' rows** (wristbands RLS) use a SECURITY DEFINER function with a pinned `search_path`, revoke from public, and grant to authenticated (see `event_score`).
- **Disk:** the Mac's disk fills up (it hit ENOSPC on 2026-11-17). Check `df -h /` before builds, and ask the user before deleting DerivedData.
- **Graph:** refresh with a code-only incremental update after merges (`graphify-out/`, gitignored). Changed docs stay unstamped, so a later semantic update picks them up.

- **2026-11-15 — Hosted schema + events read (user):** migrations reach the hosted project
  via the Supabase CLI run through `npx` after the user runs `npx supabase login` and
  `npx supabase link` themselves (`supabase db push`, with explicit confirmation before
  each push). Signed-out (anon) users may read `events` — added as a new migration in
  F0-08 — so the F0-08 live test fetches the first event with the publishable key.

## Codex handoff and workflow (2026-11-14)

- **Existing work:** modified Xcode project + `TokenCatalogView.swift` + this document;
  untracked supplemental plist, `Typography.swift`, font/licence directory and
  `TypographyTests.swift`. No application/test files were changed during the handoff.
- **Completed:** F0-01 implementation exists (10 colours, spacing/radii, light lock,
  scratch catalog); its tests were rerun successfully. Its recorded historical review
  remains historical, including UUID IDs/comments-only colour file/light-lock-test
  follow-ups. **Partial:** F0-02 is implemented and automatically verified, with visual
  and review gates still open. **Not started:** F0-03 onward; no Supabase or CI code.
- **Actual toolchain:** Xcode 26.4.1 (17E202), iPhone 16 Pro simulator, runtime reports
  iOS 26.4.1. Swift compiler is version 6, but all targets specify Swift 5 language mode;
  app default actor isolation is MainActor. Do not silently migrate language mode.
- **Codex instructions:** root `AGENTS.md` reuses project rules and directly references
  existing `.claude/skills/` sources. No duplicated skills, package installs or changes
  to `CLAUDE.md`/Claude settings were needed. Read `AGENTS.md` on either runtime when
  reconciling these notes.
- **Compatibility:** wristband-ui and SwiftUI expert text/references are reusable;
  build/design checklists are reusable with command/exit-status adaptations.
  `dev` and agent role text require explicit orchestration, not Claude slash dispatch,
  frontmatter or Opus/Sonnet routing. No inherited running agents are assumed. This
  handoff used one session with sequential Xcode operations; no concurrent writers.
- **Plugins/hooks:** Claude enables Matt Pocock skills (installed 1.3.1) and Ponytail
  (5.3.3). They are not loaded in this Codex session. Ponytail declares SessionStart,
  SubagentStart and UserPromptSubmit hooks; project disables its subagent matching.
  No project custom commands/hooks directory or MCP configuration was found; relevant
  user config has no configured MCP servers. Codex has shell/Xcode and GitHub connector
  tools available; remote access was not needed or verified. No secrets were printed.
- **Adaptations:** preserve xcodebuild exit codes/full logs rather than the inherited
  grep/head pipelines; review untracked and working-tree files as well as commit diffs;
  use `design/v4/screens/` rather than obsolete empty reference/TBD documents. Some
  SwiftUI skill references advertise later APIs or absent files; consult installed SDK
  before using them. No plugin collection is required to finish F0-02.
- **Build environment:** sandbox prevented CoreSimulator access (not an app failure);
  build/tests succeeded with escalation. Build log `/tmp/wristband-codex-build.log`,
  unit log `/tmp/wristband-codex-tests.log`, result bundle
  `/tmp/wristband-codex-handoff-unit.xcresult`, DerivedData
  `/tmp/wristband-codex-handoff`. These are temporary, not durable repo artifacts.
- **Verification limits:** expected AppIntents metadata warning; no dependency on
  AppIntents. Release/device builds and CI were not run. `.pipeline` reports are ignored;
  this tracked document is the durable resume point.

## Ticket → GitHub issue

F0-01 #3 · F0-02 #4 · F0-03 #5 · F0-04 #6 · F0-05 #7 · F0-06 #8 · F0-07 #9 · F0-08 #10 ·
F0-09 #11 · F1-01 #12 · F1-02 #13 · F1-03 #14 · F1-04 #15 · F1-05 #16 · F2-01 #17 ·
F2-02 #18 · F2-03 #19 · F2-04 #20 · F3-01 #21 · F4-01 #22 · F4-02 #23 · F4-03 #24 ·
F4-04 #25 · F5-01 #26 · F5-02 #27 · F6-01 #28 · F7-01 #29 · F7-02 #30 · F7-03 #31 ·
F7-04 #32 · F7-05 #33 · F8-01 #34

## Done

- **F0-08 supabase-client** (#10), 2026-11-15. supabase-swift 2.55.6 (exact, Package.resolved
  committed). `SupabaseConfig` resolver (Info → env; empty/`$(…)`/hostless treated as missing),
  `SupabaseClientProvider.shared: SupabaseClient?` (nil without config → app still launches),
  `@MainActor @Observable AuthStore` (current user, signOut, loading/error; inert without client)
  injected at the app root. Committed `Config.example.xcconfig` (`#include? "Config.xcconfig"`)
  is the app target's base config; Info.plist substitutes the two keys. Migration
  `20261115120600_events_anon_read` lets signed-out users read events. Hosted project: all 7
  migrations + seed pushed by the user (CLI via npx). Tests: 153 pass incl. live fetch; no-config
  run passes with the live test skipped. Reviewer APPROVED (pass 2). Minor: `authTask` keeps
  `nonisolated(unsafe)` + one warning (Swift 5 mode), revisit F12.
- **F0-07 supabase-schema** (#9), 2026-11-15. Six migrations: init (citext, pg_trgm),
  profiles (nullable citext username, unique, `^[a-z0-9_.]{3,20}$`; `handle_new_user`
  trigger left to F1), events (generated UTC `year`, unique(source, source_id), starts_at
  + trigram name indexes; read-only to clients), follows (no self-follow), wristbands
  (score 0..10, visibility friends|everyone, unique(user,event) + unique(user,serial),
  per-user serial via security-invoker trigger + advisory lock, clients may UPDATE only
  score/note/visibility; friends = viewer follows owner), saved_events (owner only).
  All policies `to authenticated` with `(select auth.uid())`. Seed: 10 fictional events
  2025–2027, idempotent. Verified 24/24 on a throwaway local PG 17.11 cluster with a
  Supabase shim; CI `supabase db reset` runs once rebased onto main. Reviewer APPROVED.
  Deleting a wristband leaves a serial gap; `wristbands.event_id` is ON DELETE RESTRICT.
- **F0-09 ci-workflow** (#11), 2026-11-15 (reordered before F0-07). `ios.yml`
  (macos-26, Xcode 26.4 via DEVELOPER_DIR, simulator detection filtered to iOS ≥ 26.4 with
  iPhone preference, CODE_SIGNING_ALLOWED=NO; PRs to main touching `wristband/**` +
  dispatch) and `supabase.yml` (ubuntu, CLI 2.84.2, `db reset --local`, psql RLS guard
  `supabase/tests/rls_guard.sql`; PRs touching `supabase/**` + dispatch); concurrency
  cancel-in-progress. Supabase skeleton (config.toml PG17, empty migrations/seed).
  Reviewer APPROVED (pass 2). Not yet run on GitHub: first run when the branch is rebased
  onto main. Open: CLAUDE.md simulator snippet has the same <26.4 bug (user's call);
  mark both checks required on main after first green.
- **F0-06 app-shell-tabs** (#8), 2026-11-15. `RootView` with three always-mounted
  `NavigationStack`s (hidden ones not hit-testable / accessibility-hidden),
  `FloatingTabBar` (.ultraThinMaterial 64pt/32 radius/16 inset, ring + drop shadow,
  Reduce Transparency → Paper + hairline), orange 64pt `SearchButton` ("Search events",
  sheetOpen haptic on open only), placeholder Feed/Lineup/Profile/Search. New tokens
  `tabLabelSelected`/`tabLabel` (11 ExtraBold/SemiBold), colour `wbTabInactive` #5C5C68.
  Deleted ContentView, TokenCatalogView, MotionCatalogView, Color+Tokens.swift and the
  catalog WBType helpers. Build + 145/145 unit executions. Reviewer APPROVED (pass 2).
  Minors: AX5 test is render-only; redundant `.isButton` traits; FloatingTabBar previews
  have no content under the material. Checkpoint: `+` label "Search events" vs HTML
  "Log a show".
- **F0-05 button-styles** (#7), 2026-11-15. `ButtonStyle`s Ink/Orange/Fill (54pt),
  Text ink/orange, Pill (36pt, 44pt hit area); press 0.97 / 100ms easeOut, Reduce Motion
  → opacity 0.7 at same duration; disabled = Fill + Secondary. `StickyActionBar`
  (`.ultraThinMaterial`, Reduce Transparency → Paper + hairline, `\.wbReduceTransparency`
  preview override). New tokens `buttonLabel` 17 Bold, `pillLabel` 14 Bold (22 cases).
  Build + 128/128 unit invocations; live canvas confirmed by user. Reviewer APPROVED.
  Minors: disabled text button shows a tight capsule (user accepted); long full-width
  labels at AX5 have no side inset.
- **F0-04 wristband-view-datetile** (#6), 2026-11-15. `Wristband` model, `WristbandView`
  (row/hero sizes, yours/friend/notLogged variants, dashed perforation, notches via
  `pageColor`, VoiceOver label), `DateTile`. Ten new `WBType` tokens matching
  V4System exactly (20 cases). Build + 100/100 unit invocations on iPhone 17 Pro
  iOS 26.4; live canvas (default + AX5, DateTile) confirmed by user after the
  score-ring padding fix. Reviewer APPROVED (pass 3). Follow-ups for F0 checkpoint:
  stub/VoiceOver locale; `pageColor` param vs environment on dark screens;
  component-named tokens may collapse later; VoiceOver sweep on simulator.
- **F0-03 motion-haptics** (#5), 2026-11-15. `Motion` springs (standard/flick/arrival/
  reduced) + `.wbAnimation`, `Haptics` (4 moments via `.sensoryFeedback`),
  `MotionCatalogView` scratch demo. Build + 63/63 unit tests; live canvas confirmed by
  user. Reviewer APPROVED. Follow-ups: F0-05 press feedback must not go through
  `.wbAnimation`; two duplicate RM tests; device haptic feel at F0 checkpoint;
  confirm the HTML's two extra haptics (save event, card snap) stay out.
- **F0-02 typography-fonts** (#4), 2026-11-15. Plus Jakarta Sans + Bagel Fat One
  bundled (OFL), `WBType`/`.wbType()` tokens with Dynamic Type, adaptive catalog.
  Build + 35/35 unit executions pass; AX5 checked on simulator; live canvas confirmed
  by user. Reviewer APPROVED. Follow-ups: `DEVELOPMENT_TEAM` in project.pbxproj
  (revisit before F0-09 CI); move catalog-only `WBType` helpers out at F0-06.
  Committed locally on `feat/f0-typography-fonts`, not pushed.
- **F0-01 design-tokens** (#3), 2026-11-14. 10 asset-catalog colours (`Color.wbOrange`
  etc. come from Xcode's generated asset symbols, not a hand-written extension),
  `Spacing`, `Radius`, `TokenCatalogView`, app locked to light. 27/27 unit tests pass;
  light lock verified on the simulator in Dark Appearance. Reviewer APPROVED with
  minor follow-ups: delete or rename the comments-only `Color+Tokens.swift`; use
  `swiftName` instead of `UUID()` ids in `TokenCatalogView`; add a test for the
  light lock. `wbBandOrange` = `#E8470E` (V4System draws bands in `#E4410A`): ask the
  user at the F0 checkpoint.

## Decisions (fixed)

- **2026-11-16 — REVISIT answers (user approved every recommendation):**
  - Approved screens: F1-02 Welcome, F1-05 Sign-out sheet and F2-02 Search Start (default + AX5).
  - Danger red: `wbDanger #B02C08` is for destructive actions (V4Delete's `#C4320A` button becomes `wbDanger` in F10). `wbInputError #C4320A` is for field errors only.
  - The wordmark is Bagel Fat One (skill + `.wbWordmark()`). Lockups' Plus Jakarta Sans version is superseded.
  - No city filter on "Were you there?" until F9 adds the city (A12). Hosted DB keeps its 10 seed events; the extra 20 are local/CI only.
  - Search: `english` stemming, newest first, limit 50. Username: no reserved-name blocklist; suggestions, "Checking…", no back button, no success haptic and 200ms autofocus all stay.
  - Sign-in errors are one inline line and cancel is silent; the lingering-error glitch is accepted for now. No back chevron on Welcome; hero sample date is Jan 1. `.wbIntroBody` and `.wbBody` coexist. The empty score ring is hidden when there's no score.
  - Tokens `wbInputError #C4320A` and `wbAvailable #0B6B50` are kept. No 13pt Bold token: the Can't-find heading and Request stay SemiBold.
  - B02 copy ("No shows near you this week." / "We couldn't load recent shows."), the orange Log pill on every row, and inert Log/Browse/Request all stay.
  - There are no Terms/Privacy URLs yet, so the Welcome line stays plain text.
- **2026-11-16 — Supabase Auth (user):** Apple provider configured and enabled (verified
  via `/auth/v1/settings`). Email provider stays enabled for now (default); the app only
  shows Apple until F10.
- **2026-11-15 — F0 checkpoint (user):**
  - Band orange becomes the design colour `#E4410A`, replacing `#E8470E`. Ink on the band is 4.43:1, which the user accepts as a design exception.
  - Keep F3-01, F5-02 and F8-01 in full. The one-week scope cuts are dropped ("develop whatever we need").
  - Haptics were felt on a device and are good.
  - Update the CLAUDE.md simulator snippet to iOS ≥ 26.4.
  - Tag `v0.F0` after the checkpoint fixes merge.
- **2026-11-15 — Event data is owned by a collaborator (user):** another person will
  later build the real event imports (external APIs and database ingestion). Our side
  keeps `events` import-friendly (`source`, `source_id`, unique(source, source_id), no
  client writes) and does not build Ticketmaster/JamBase import code unless asked.
  Seeded events (`source = 'seed'`) are dev-only; delete them before real data lands.
- **2026-11-15 — F0 checkpoint answers (user):** wristband serial is **per user**
  (each user's collection counts from 0001); visibility values are **friends +
  everyone** (everyone = visible to non-followers on the profile; no public discover
  feed in MVP); **F0-09 CI goes before F0-07** so migrations are verified by
  `supabase db reset` in CI from the start; the `+` keeps the accessibility label
  **"Search events"**. Resolves open questions 15 and 16.
- **2026-11-15 — CI cost (user):** repo is private; `ios.yml` runs only on PRs to `main`
  that touch `wristband/**` (plus manual dispatch). `supabase.yml` on ubuntu runs on PRs
  touching `supabase/**`. F0-09 goes first with an empty migrations folder + RLS guard;
  F0-07 then adds the tables and is verified by it.
- **2026-11-15 — Push after every ticket (user decision, replaces the batch's "no
  pushes" clause):** once a ticket's gates pass (build + tests, reviewer APPROVED, user
  preview check), commit, push its branch and open a PR stacked on the previous
  ticket's branch (`Closes #N`). The user reviews and squash-merges bottom-up; after each
  squash the orchestrator rebases the next branch onto `main` before it merges. Superseded 2026-11-16: the agent
  also squash-merges once CI is green (see CLAUDE.md Git Workflow); tags stay with the user.
- **2026-11-14 — Unattended Foundation UI batch approved:** finish F0-02,
  then F0-03 through F0-06 sequentially using the existing pipeline/skills. Local
  conventional commits after completed ticket gates and stacked feature branches
  are authorized. No pushes, PRs, merges, tags or publishing. Preserve existing
  work; stop before F0-07 for schema decisions, and stop earlier at any unmet
  required gate. F0/F4/F8 user review checkpoints remain.
- **2026-11-14 — Reduce Motion pressed feedback resolved:** use 70% pressed
  opacity instead of scale, following HTML. Disabled state continues to use Fill
  + Secondary, never opacity. Resolves old open question 11.
- **2026-11-14 — Supabase client details supplied:** hosted project reference
  and its default publishable key were provided by the user.
  Keep key only in ignored local configuration; no secret/service-role key needed.
  Live connection and RLS verification remain F0-08 work.

- **2026-11-14 — F0-02 user confirmations during Codex handoff:** `.wbType()` stays
  typography-only; callers choose foreground colour and uppercase. The visible font
  licences screen is deferred to F10/F12 while OFL files ship in the app now.

- **2026-11-14 — Tracker: GitHub Issues** in `wristband-app/wristband`. Planner
  drafts tickets; user publishes them after approval.
- **2026-11-14 — MVP auth is Sign in with Apple only.** F1 ships A00 Splash, A04
  Welcome (Apple button only, no Google / email), A09 Username, and sign out. Email
  auth screens A05–A08 move to F10. Intro slides A01–A03 move to F9.
- **2026-11-14 — Supabase migrations are verified in GitHub Actions CI** using the
  Supabase CLI, not locally. No Docker on the dev machine. A hosted Supabase
  project holds dev data; keys live only in an untracked `.xcconfig` or
  environment, never in git.
- **2026-11-14 — Every table ships RLS policies in the same migration that
  creates it.** CI fails the migration job if an RLS policy is missing.
- **2026-11-14 — New third-party dependencies need user approval.** Any proposed
  dependency is listed under Open questions first.
- **2026-11-14 — Feature order is fixed**: F0 Foundation · F1 Auth · F2 Events
  and search · F3 Event detail · F4 Log and collect · F5 Profile, wristbands,
  wristband detail · F6 Lineup · F7 Social · F8 Share to story · F9 Rest of
  onboarding · F10 Settings, account, delete · F11 Tours, festivals, artist page,
  filters, imports · F12 States, accessibility pass, polish. MVP = F0–F8.
- **2026-11-14 — Collectible is always called a wristband**, never "ticket",
  "stub", "badge" or "card" in UI, code, identifiers or comments. "Ticket" is
  reserved for a real Ticketmaster order. The file `V4Ticket.dc.html` is the
  Wristband detail screen; filename is historical.

- **2026-11-14 — Roadmap and the 32 MVP tickets approved by the user** as written in
  `ROADMAP.md`. F2-01 already uses a hand-seeded events table. **Open, ask at the F0
  checkpoint:** three tickets still contain work the proposed scope cuts would remove:
  F3-01 (matched-geometry hero), F5-02 (photos grid), F8-01 (three Share layouts).
- **2026-11-14 — `supabase-swift` approved by the user** for F0-08 onward.
- **2026-11-14 — The HTML spec wins over the wristband-ui skill** on any value
  difference (user confirmed): floating pill tab bar + separate orange `+`; white label
  on the orange button (accepted 4.15:1 exception); missing tokens get added (SemiBold
  600, `.wbRowTitle`, `.wbHeroDay`, `.wbMeta`, avatar pastels); Ticketmaster blue only
  on the import row. The skill has been updated to match. Resolves conflicts 1, 2, 5–8, 10.
- **2026-11-14 — MVP is light mode only** (user confirmed); dark values are chosen in
  F12. Resolves conflict 3.
- **2026-11-14 — Until F0-09 (CI) merges, PRs may be squash-merged when the local
  simulator build + `wristbandTests` pass and the reviewer approves** (user confirmed).
  From F0-09 onward, GitHub Actions must be green too.

## Build loop (Phase 2)

For each ticket, one at a time, first unblocked ticket in roadmap order:
1. `git checkout main && git pull`, then `git checkout -b feat/<feature>-<short-ticket-name>`.
2. Plan, implement, test, and review the ticket.
3. Gates before a PR: xcodebuild build + `wristbandTests` on a simulator; previews
   compile; Supabase migrations pass with RLS on every new table; acceptance criteria
   met; reviewer APPROVED.
4. Small conventional commits, push, `gh pr create` linking the issue (`Closes #N`) with
   what changed and simulator screenshot(s) next to the spec file name.
5. Squash-merge only per the merge decision above; delete the branch; pull main. If main
   moved, rebase and re-run checks first.
6. Update this file and close the issue.
7. Last ticket of a feature: run its demo script and tag `v0.F<n>`. Stop for the user
   after F0, F4 and F8. Before tagging, run `scripts/xc.sh release` locally (CI also runs a Release build on every iOS PR).

Stop and ask the user when a check fails 3 times on one ticket, the spec is ambiguous, a
secret is missing, a destructive DB change or new dependency is needed, or a decision is
the user's.

## Open questions

Each item below needs the user to make a call before the ticket that depends on it
can be spec'd or merged.

**Reconciliation at handoff:** the fixed decisions above already resolve
`supabase-swift` approval and numbered conflicts **1, 2, 3, 5, 6, 7, 8, 10** below.
Their older question text is retained for context, not renewed approval requests.
Resolved additionally this session: **11** (pressed Reduce Motion feedback).
Still open: **4, 9, 12–20**, scope cuts (especially F3-01/F5-02/F8-01), credentials and
CI runner/cost choices. Reveal's callout is already optional for the first iteration
in ROADMAP F4-03; its final treatment is not decided. CI runner claims below are old,
unverified assumptions, not current availability facts. Band-orange mismatch is a
separate F0 checkpoint question. None blocks current F0-02 verification.

### Proposed dependencies (user approval required)

- **supabase-swift** — already approved (see fixed decisions); no approval blocker.
- **AuthenticationServices** (Apple framework) for Sign in with Apple. No approval
  needed — it is Apple's own SDK.

### API keys and credentials needed

- **Supabase URL + default publishable key supplied.** Saved only in ignored
  `wristband/Config.xcconfig`; F0-08 must wire bundle lookup and verify the live
  client connection. Do not request or use service-role keys in the app.
- **Apple developer setup for Sign in with Apple**: an App ID with the Sign in
  with Apple capability, a Service ID with return URLs pointing at the Supabase
  callback, a Key with Sign in with Apple enabled, and the resulting `*.p8` added
  to Supabase Auth → Providers → Apple. Needed before F1-03.
- **Ticketmaster Developer API key** (Consumer Key / OAuth). Not needed for F2
  MVP (manual seed), but blocks F11 real import.
- **JamBase API key / contact.** Not needed for F2 MVP; blocks F11 import.

### Spec-vs-skill conflicts (the HTML spec disagrees with `.claude/skills/wristband-ui/`)

1. **Tab bar shape.** `components.md` says "`TabView` with three tabs". Every
   relevant screen (`V4Home`, `V4Profile`, `V4Lineup`, `V4States`) shows a
   **floating pill** (64pt tall, 32pt radius, 16pt side inset, on `.ultraThinMaterial`)
   with the orange `+` as a sibling floating circle. These render differently.
   Which is the source of truth for F0-06?
2. **Orange button label colour.** `V4System.dc.html` and the whole screen set
   show the Orange filled button with a **white** label (e.g. "I was there").
   `accessibility.md` flags white-on-`#E4410A` as 4.15:1 and ink as 4.43:1, both
   under 4.5:1 for 16pt Bold. The skill marks this as an open item and says not
   to pick one silently. The spec has already picked white. Confirm or change?
3. **Dark tokens.** `tokens.md` lists `wbOrange`, `wbBandOrange`, `wbInk`,
   `wbSecondary`, `wbOrangeText`, `wbDanger` as TBD for Dark. Secondary `#6E6E7A`
   on Night is 3.83:1, Orange text `#C43507` on Night is 3.54:1 — both fail. Does
   F12 pick lighter dark values, or does F0-01 flag them with a runtime warning
   and keep light-only for MVP?
4. **"Secondary" contrast claim.** `V4System` says 4.9:1 on paper; `accessibility.md`
   says 5.03:1. Which is authoritative in docs?
5. **Hero wristband day digit size.** The spec sets the hero day to 30pt. The
   skill says "Title or Display for hero" — Title is 20, Display is 44, neither
   matches. Add a new token or pick one?
6. **Plus Jakarta Sans weight 600.** The spec uses 600 for metadata, counts, and
   wristband venue subtitles. The type table in `tokens.md` only lists weights
   500 / 700 / 800. Should 600 be added to the table, or should these elements
   fold into Medium (500) or Bold (700)?
7. **Row wristband name tracking.** The spec uses 14/0.3 on row wristbands; the
   closest token (`.wbHeadline`) is 16/0 and a Dynamic Type `.headline`-relative.
   Add a `.wbRowTitle` token or re-map?
8. **Ticketmaster blue `#026CDF` on Profile.** The Profile import row uses the
   Ticketmaster brand blue. The skill says the palette is white, ink and one
   orange. Is this one allowed exception, or does the brand row re-skin?
9. **Reveal glow + "#N show of M" callout.** The Reveal shortcut requires Lineup
   ranking. Ship Reveal without the callout until F6 is in, or re-order?
10. **Avatar backgrounds.** The spec uses soft pastels per initials
    (`#FFE3D6` / `#E3E8FF` / `#DDF5EC` / `#F3E3FF`). The skill palette does not
    include them. Add avatar palette tokens or hash initials to one of the
    existing colours?
11. **Reduce-motion active state.** The HTML spec fallback uses `opacity: 0.7`
    on pressed under Reduce Motion; the skill says never use opacity for
    disabled. For press, is `opacity: 0.7` OK or should Reduce Motion drop the
    press feedback entirely (what `motion.md` says)?

### Spec ambiguities

12. **`V4Delete.dc.html` has the wrong heading** — it reads "Email and
    password" (copied from `V4Account.dc.html`). What is the correct Delete
    account heading?
13. **`V4EditProfile.dc.html`** is minimal (no large title in the usual place).
    Can you confirm the headline and fields?
14. **Ticketmaster import on Profile.** The HTML shows an idle / found / done
    three-state button but no real flow. For MVP F2, is "Coming soon" enough?
15. **Wristband serial number.** Hero shows "NO. 0024". Is this per-user
    (increments per collect for that user) or global? If per-user, confirm the
    display starts at 0001 for a new account.
16. **Visibility `.friends` vs `.everyone`.** How does "Everyone" surface in
    Feed for non-followers? Is there a public discover view?
17. **Request-this-show follow-through.** The tile says "we'll add it from our
    sources, usually within a day" — is that a manual review by an admin, or an
    automatic enqueue to the next Ticketmaster fetch?
18. **Photos on a wristband.** The Log sheet supports up to 6 photos. Do they
    upload on Collect (blocking) or lazily after?
19. **Wristband colour options** (`BandColour.dc.html`) — orange-only for MVP
    per the README, confirm this is final.
20. **Edge-swipe back.** The V4Motion table expects back-swipe to drag the hero
    header back into its originating row at 1:1. `NavigationStack` ships with
    system back-swipe; do you want the custom matched-geometry treatment in
    MVP F3, or is the standard pop enough?

### CI and runner questions

- **macOS GitHub-hosted runner cost on a private repo** — `macos-latest` is
  billed at 10× the Linux rate. Is the repo public, or do we have a billing
  allowance? If costs are a worry, we can run the iOS job only on PRs touching
  `wristband/**` paths and skip on docs-only commits.
- **Xcode 26.4 availability on hosted runners.** `macos-15` runners include
  Xcode 16 as of mid-2025; 26.4 may need manual install via `xcode-select` +
  `xcodes` CLI. Confirm which runner image and `DEVELOPER_DIR` to use, or self-
  hosted on the dev Mac.

### Scope: realistic in one week?

F0–F8 across two developers in one week is tight. If we want a demo at end of
week, these cuts stay inside the goal but trade polish for shipping:

- **F2 "real" Ticketmaster + JamBase imports** — defer to F11. For MVP, Search
  queries Supabase against a hand-seeded events table.
- **F6 Lineup** — ship as a flat ranked list; defer the interactive `V4LabDeck`
  prototype to F12.
- **F7 feed counts** — show likes / comments as read-only numbers only; writing
  them lands later.
- **F8 Share-to-story** — ship with one layout (full event hero), defer the 3-up
  picker to F11.
- **F4 photos on wristbands** — defer the picker + upload to F11; Collect
  without photos works end-to-end.
- **F3 matched-geometry hero** — ship with a standard push; defer custom
  transitions to F12.

If the user wants true 1-week coverage, I recommend the above six cuts; the
remaining tickets fit a reasonable two-developer pace.

## Blockers

None for F0-05/F0-06. Simulator is now iPhone 17 Pro (iOS 26.4). Supabase client details were supplied and saved locally; runtime/RLS
verification remains F0-08. Schema serial/visibility decisions before F0-07 and
Apple developer setup before F1-03 remain unresolved.

## 2026-12-19 · Explore venue accuracy #176

The setlist.fm importer accepts announced and past shows. Both use city coordinates.
Check the selected event’s source with the existing event reader because Explore
rows omit it. This adds one lookup on detail open. Suppress both Maps entry points
and venue distance for city-only pins. Offer retry if the source cannot be read.
No hosted migration is needed.

The historical-only draft hit the known live timeout #210. The final version passed
Debug, Release and all 1,308 tests, including source selection and lookup failure.
No signed-in visual check yet.

## 2026-12-19 · Explore photo coverage (#202)

The map and search queries now resolve missing concert artwork when an exact artist
match gains a photo after import. Keep the image, thumbnail and credit together.
Skip festivals and preserve existing event imagery. This avoids rewriting stored
events and works for previously imported shows once the owner applies the migration.

The artist-photo Deno suite passed locally. The Supabase CI job runs the SQL probes.
See docs/launch/events.md for a same-sample comparison by source. Hosted coverage
is unmeasured. Follow up on failed image downloads in the client.

## 2026-12-19 · Event detail artist follows (#129)

Use the artist name on the event, never the show title. Hide the row for missing
or blank names. Look up the artist by name key and check the signed-in viewer’s
favourite artists separately from loading scores and log prefill. A failed lookup
offers Retry. Follow uses the existing case-insensitive follow_artist RPC and
rolls back on failure. The row moves the action under long names when needed.

The event detail tests cover missing names, reload, unfollow, retry and rollback.
The existing Supabase guard checks case-insensitive RPC writes. Debug and Release
passed along with 16 targeted tests and the final 1,310-test suite. The first full
run hit #210. Marked the two decoded rows nonisolated to clear a concurrency warning.

GitHub declined to start both Supabase jobs for #216 due to account billing or
spending limits. Keep the merge gates in place and resume after billing recovers.
No hosted settings were changed.

### #218 review · artist results after a follow

A confirmed follow or unfollow in Event detail now updates the originating artist
results by artist ID. The existing date refresh on Back does not return follow
state. The regression test checks the next tap unfollows, a different artist
cannot change the header, and failed writes never propagate.

## 2026-12-19 · Event detail photos #253

Keep the V4Event gradient while artwork loads or when no candidate works.
Fetch the event by ID so Discover and search can share the same header
without expanding their list payloads. Try each HTTPS URL once. Only look
up an exact artist name after both event sizes fail and the show is a
concert or has no category. Ignore uncredited Wikimedia copies and link
the current Commons attribution below the image. Use a dark wash behind
the title at all text sizes. No hosted changes.

Debug and all three cover tests passed. The only failure in 1,314 tests
was the live SQL timeout #210, reproduced on main dcb7807. No retry.
Signed-in device verification remains open, including the AX5 layout.
Release build passed.

After #218 landed, kept EventCover.load beside the artist-follow callback.
Synced through #235 and #252. Debug and Release compiled. The only failure
in 1,315 tests was the same #210 live query timeout (57014).

## 2026-12-19 · Artist onboarding test #214

Discover verification saw a search-count failure when typing during the initial
artist load. The same test passed on main dcb7807. Two task yields did not guarantee
the order. The fake store now triggers input inside load and checks that search
waits for completion. Production code is unchanged. Debug build, 14 targeted tests
and all 1,306 tests passed. Recheck Discover against this change.

## 2026-12-19 · Optional location permission #158

Adapt the notification layout for a location step between Friends and
Notifications. See docs/design/references/V5Location.md. Persist the new
step by name so existing users resume their saved step. A request asks only
for when-in-use permission. Not now leaves the choice open. Explore waits
for a tap before requesting access and offers Settings after denial. Keep the
saved city and Edmonton fallback. Show the user dot and locate control only
with permission.

The first build hit a SwiftUI type-check failure on an optional callback.
Passing the panel's existing model directly fixed it. Debug and launch smoke
passed. Onboarding and Explore suites passed. Of 1,308 tests only the live
recent-events timeout #210 failed, also recorded on main dcb7807. No retry.
The actual system permission dialog was not exercised manually.
Release build passed.

## 2026-12-19 · Publication review

Keep the repository private until the owner reviews historical email exposure.
Replace personal contact details in design examples and use project placeholders
in launch docs. Existing commits and PRs retain their original metadata.
Reserve rights to original work and preserve third-party notices. No permission
to relicense third-party assets is assumed.

Gitleaks 8.30.1 found no confirmed credentials in the Git history or available
GitHub logs and discussions. Some failed or cancelled runs had no accessible log.
Read-only production inspection found RLS on all public tables. Search quotas
are best effort under concurrency and database errors. Verify a strict atomic
limit before relying on it for cost control. No production changes were made.

## 2026-12-19 · Profile #234

Keep Log a show available in the leading toolbar once a collection exists.
Reuse the existing search sheet, dismissal refresh and pending-removal handling.
The empty profile keeps its original button. Scale the Year/Venue/Score control
from the design width and move it under the title when the row runs out of room.
Keep the stacked accessibility layout. Added a compact XXXL preview.

Debug and Release builds passed. Profile suites passed. The only failure in
1,307 tests was EventsRecentLiveTests (57014), also recorded on clean main
dcb7807. The separate #232 fix is pending. No retry. Signed-in layout and
VoiceOver interaction still need device verification.

## 2026-12-19 · Local database checks while CI is blocked

The SQL probes for #226, #227 and #231 passed against their migrations on
in-memory PGlite 18.3 with synthetic users, simulated auth.uid(), the project
visibility policies and selected supporting migrations. This checked genre
refreshes, mixed feed pagination and visibility, and viewer-specific Explore
picks. It did not exercise hosted data, Storage, PostGIS or the complete
Supabase migration chain. Keep the GitHub Actions gates in place.

## 2026-12-19 · Strict search limit

Preserve the existing allowance of 30 uncached searches per user per UTC day.
Reserve each attempt with a conditional upsert in a service-role-only RPC
before contacting providers. Reject exhausted budgets with 429 and unavailable
budgets with 503. Keep cached results free. Deploy the database migration first.
The previously inspected production handler differs from main, so reconcile it
before publishing the function. No hosted changes made.

All 42 import tests passed. Local PGlite passed the new privilege and boundary
probe and admitted 30 of 50 requests on one connection. This does not simulate
multiple database sessions. Full Supabase verification remains with CI.

## 2026-12-19 · My Shows review #219

Put Log a show beside local search so people can open event search after their
first log. Show all time clears the query and scope together when a filter
has no shows. Left-align the load error with the other states. Keep Festivals
because #221 supplies actual festival data. Keep deletion in detail for now.

Debug build and both Lineup suites passed. The full run on those binaries had
one failure in 1,310 tests, the live recent-events timeout (#210). No retry.
The earlier Release gate covered the preview changes. This follow-up changes
only the existing view body. Signed-in visual verification remains outstanding.

## 2026-12-19 · My Shows search #249

Build on #222. Match each search term anywhere in the show, artist, tour,
venue, city or displayed year. Require all four digits for the year so
"2" can still find a festival's second day. Preserve the selected scope,
score ranks and sort. Give My Shows a local prompt and VoiceOver label
while keeping the existing defaults in Explore.

Debug compiled. Both Lineup suites passed, including the time zone boundary
and repeated show tests. The only failure in 1,312 tests was #210, the same
SQL 57014 timeout recorded on main dcb7807. No retry. The overlapping files
combine cleanly with #223 in a three-way text merge. No combined build or
signed-in device check yet.

After #222 merged, verified the Swift diff against main matches the original
#250 patch exactly. Debug, Release and both Lineup suites passed. The sole
failure in 1,317 tests was the known #210 live query timeout (57014).

## 2026-12-19 · Provider artwork recovery #202

The event mapper cut artwork URLs at 500 characters even though the database
accepts 1,000. Preserve the complete URL or skip the candidate. SeatGeek now
keeps the primary performer's standard image as a fallback when it differs
from the large photo. Do not borrow a supporting act's image.

Compared ed9405e and this mapper using identical synthetic regression inputs.
Ticketmaster returned the intended full URL on 0 of 5 cases before and 5 of 5
after. SeatGeek returned it on 2 of 4 before and 3 of 4 after, with one
distinct thumbnail instead of zero. The fourth had no valid primary photo.
These counts measure URL selection only. No downloads, hosted coverage
measurement or deployment. See docs/launch/events.md for refresh steps.
All 52 import and harvest tests passed. No Xcode work for this edge change.

## 2026-12-19 · Nearby artist recommendations #207

Build on #226 and use its normalized artist genres. Show up to three different
artists under the dates, with the next local concert for each and a shared
genre explaining the match. Rank by overlapping genre count, then catalog
appearances and show date. This follows the search popularity convention.
Use the same 300 km radius as artist search. Only pass device coordinates
with permission. The database falls back to the viewer's profile city.
No area, matches or available RPC means the existing dates stand alone.

Debug and Release builds passed. Both new tests passed, including opening the actual
recommended event. The full run reused Debug binaries and had one failure in
1,311 tests. EventsRecentLiveTests timed out with 57014 as on clean main
dcb7807 (#210). No retry. SQL probes for ranking, city fallback and exclusions
await CI. AX5 layout awaits visual verification. No hosted changes.

After #226 merged, used its original head to reconcile #229 with main.
Verified the same additions and deletions, including the location permission
check. Debug, Release and all 1,320 tests passed. Fresh CI covers PostGIS.
## 2026-12-19 · Artist genres #206

Show up to three wrapping genre labels above the artist's dates. Fetch them
independently so missing metadata or a failed request leaves the shows usable.
Store the full normalized set on artists for nearby recommendations (#207).
Only a unique Wikidata match with a MusicBrainz ID qualifies, even when a
namesake would win the photo ranking. Use the same lookup for the photo batch
and ten more artists per run so existing photos don't prevent genre enrichment.

Apply the migration before updating artist-photos. No hosted changes made.
The SQL probe covers access, repeat saves and removal of stale tags. It needs
Supabase CI because this machine has no local PostgreSQL setup.

Debug and Release builds and 20 Deno tests passed. The full run on the same Debug binaries
reported one failure in 1,309 tests. Both genre tests passed. EventsRecentLiveTests
hit PostgreSQL 57014 again, matching the saved clean main dcb7807 log (#210).
No retry. Added an AX5 preview. Device layout still needs visual verification.

Synced #226 through #237. The artist genre, search budget and private preference
probes passed together in PGlite with simulated auth. Kept each probe intact
and placed artist genres before the budget check to avoid another end-of-file
conflict. App and edge function code are unchanged.

## 2026-12-19 · Explore picks #208

Build on #226. A separate authenticated query accepts only upcoming concert
IDs from the current map results. This keeps personalized reasons out of the
map cache and leaves the existing artwork and cluster queries intact.
Rank onboarding picks and follows first (both use favourite_artists), then
artists from the viewer's own shows rated at least 6/10, then shared genres.
The score cutoff avoids treating a low rating as an endorsement. Keep the
input order for ties. Return up to five matches and exclude logged events.

For you and More in this area use the same live cards without duplicate IDs.
Explicit sorting disables promotion. Show picks first restores it. Skip venue
stacks, signed-out sessions and missing results. Stale responses cannot supply
reasons for another viewer or another set of concerts. The regular list stays
available if the RPC is missing or fails.

Debug, Release and the recommendation suite passed. The full run reused Debug
binaries and had one failure in 1,312 tests, the live #210 timeout also seen
on clean main dcb7807. No retry. Supabase CI needs to run the ranking and
privacy probes. Signed-in visual verification remains open. No hosted changes.

## 2026-12-19 · Explore picks review #231

The panel previously used the shared Supabase client even when the map used
a stub. ExploreViewModel now owns the request and result, using the injected
ExploreRepository. A generation check ignores superseded responses. The panel
only starts the task and renders matching results. Preview repositories serve
empty picks locally.

Debug and Release passed. The new test verified the injected calls, account changes,
failure fallback and sign-out. The only failure in 1,313 tests was #210
(Postgres 57014). This branch does not include the separate fix in #232.
No retry.

Sync with #226 preserved the app code and SQL probes. The search budget, genre
and Explore picks probes passed together in PGlite with a local auth shim.
## 2026-12-19 · Map image audit and festival attribution #202

Read-only sample of 300 catalogue events found 129 decodable stored thumbnails,
eight Wikimedia rows needing credit verification and 163 without image URLs.
Another 18 had decodable same-name Ticketmaster candidates. See docs/launch/events.md
for the provider breakdown and limits. This does not establish deployed coverage.

Both mappers could assign a single act's portrait and title to a festival.
Keep the festival title and allow event artwork only. Existing stored images
are untouched. All 53 import and harvest tests passed. No deployment or Xcode.

Synced #233 with main through #256. Kept the artwork audit and search limit
instructions together in the launch guide. All 57 import and harvest tests
passed with the new search budget and artwork handling combined.

## 2026-12-19 · Event genres for Discover #238

Import music genre and subgenre labels from Ticketmaster through the shared
search and harvest mapper. Match the lowercase, 64-character labels used by
#236. Ignore placeholders. Keep prior labels when a refresh has none. When a
Ticketmaster show matches an existing event, save its labels on that event.

Existing shows acquire labels when imported again. Historical shows outside
the harvest window still need a separate backfill. No hosted changes.
All 51 import and harvest tests passed. A local PGlite probe with the events
table and simulated later columns passed insert, refresh and merge checks.
Full Supabase CI is required before merge.

After syncing #239 with #233 and #237, all 58 import and harvest tests passed.
The search budget, preference isolation and event genre probes passed together
in PGlite with simulated auth and selected schema columns.

## 2026-12-19 · Discover story photos #245

For #147 use one circle per show and its first public concert photo as the
cover. Match the caller's selected genre labels against #239. No choices or
matches means no row above the feed. Use the show's start time to keep old
concerts out even when someone logs them today. Limit the row to 12 shows
from the past week and each album to four photos, matching the existing
photo strip. Prefer newer logs and preserve photo order within each log.

Use the viewer's session, wristband visibility and block policies. Even a
viewer's own friends-only photos are excluded. The local PGlite probe passed
with simulated auth and the photo read policies, including five photos
competing for four slots. Full Supabase CI remains required. No deployment.
The client still needs the row, viewer and event navigation.

After #239 merged, retained the import tests from main and verified the only
backend changes in #246 are the stories migration and its probe. Story privacy,
genre preferences, event ingestion and search budget probes passed together
in PGlite with simulated authentication and selected schema columns.

## 2026-12-19 · Music genres in Settings #240

Use the Settings account section for private Discover interests. Start with
15 music labels and include saved choices outside that list, so a person can
remove or reselect them. Save one change per tap. Keep the previous value if
a write fails. Allow an empty set. The store binds requests to the account
that opened the screen. The auth checkout remains separate.

Requires #237 on the database before rollout. No hosted changes or signed-in
device test. Onboarding and the stories viewer are separate parts of #147.
Debug build and both preference tests passed. The only failure in 1,309 tests
was #210 (SQL 57014), also recorded on main dcb7807. No retry.
Release build passed with the preview excluded.

After syncing #241 through #246, the Settings patch was unchanged. Debug,
Release and GenrePreferencesTests passed. Only the #210 live query timed
out (57014) among 1,317 tests.

## 2026-12-19 · Optional onboarding genres #242

Offer the same picker as Settings (#241) from the artist step. Keep the
existing progress count, Skip and three-artist minimum. The sheet keeps the
artist draft in place. Save genres independently on tap, even if the user
later skips artists. Hide the entry without an onboarding account and bind
the store to that account. Allow closing after load failure. Wait for writes
before dismissing so errors stay visible. No hosted deployment. Requires #237.

Debug compiled. The artist and genre suites passed on the same binaries.
The only failure in 1,309 tests was #210, the recent-events SQL timeout
also recorded on main dcb7807. No retry. Signed-in device checks remain open.
Release compiled with the offline previews excluded.

Synced #243 with #241 at 2131439. Debug, Release, artist onboarding and
genre preference tests passed. Only the known live recent-events query
timed out in 1,317 tests (#210, SQL 57014).

After #241 merged, verified that the Swift changes relative to main match
the original onboarding patch. Debug, Release and all 1,320 tests passed.
Signed-in device verification remains open.

## 2026-12-19 · Discover genre preferences #236

For #147 store each explicitly selected genre separately from artist follows.
Use lowercase labels up to 64 characters to match #206. Removing the last
choice leaves no rows. For the picker, add and remove individual choices
under the signed-in session. Keep them off public profiles.

The migration and preference probe passed locally in PGlite with simulated
auth claims. Full Supabase CI remains required. No hosted changes. The genre
picker, event classifications and stories viewer remain separate work.

Synced #237 through #233. The search budget and genre privacy probes passed
together in PGlite with simulated auth. No hosted changes.

## 2026-12-19 · Mixed Discover feed #130

Build on #216. The existing favourite_artists table already records onboarding
picks and follows. #218 adds the show-page follow action independently. Keep
Explore as the map. Discover includes everyone’s visible community logs except
the viewer's own collection, plus one card per followed show with a visible
public log. A person's log stays distinct from the artist summary.

Order by the latest qualifying log, ID and post type. Compute the summary
before applying the cursor so it cannot recur for each older log. Use the
existing event_score minimum of three ratings. Only public photos appear on
artist cards. Community photos use the parent wristband's visibility and the
existing authenticated loader. Limit each strip to four photos. When the RPC
is absent, keep the #216 community query with photos until the owner applies
the migration. Other errors use the normal retry state.

The SQL probes cover visibility, blocks, notes, ratings and tied cursor values.
They require Supabase CI. No hosted deployment. AX5 previews cover both cards.
Signed-in device verification is outstanding. Debug and Release builds passed. All
feed suites passed. The full run on those binaries had one failure in 1,299
tests, the same live recent-events timeout as clean main dcb7807 (#210).

Sync with #216 at 3df7b8d preserved both SQL probes. The mixed feed and search
budget checks passed together in PGlite with a local auth shim. Full Supabase
CI remains outstanding. Debug and Release passed. The only failure among 1,300
tests was #210 (57014 on the live recent-events query).

Synced with #216 at 5f9946f. Retained the genre import and mixed-feed SQL
probes separately. Debug, Release and all 1,321 unit tests passed. The combined
Supabase checks remain pending in CI.

After #216 landed on main, verified all six conflicting Swift files on main
matched the previous feed base. Preserved the mixed feed patch and SQL probes.
Debug, Release and all 1,323 unit tests passed against 3ef61dc.

## 2026-12-19 · Discover stories #147

Build on the mixed feed (#227). Read the current viewer's genre preferences
(#237) and use the public story query (#246). Skip the query for empty choices.
Keep this work independent of the feed request and ignore late responses from
older refreshes. Hide the row on failure, leaving the community feed intact.
Use the authenticated photo loader. Each circle opens a single show album.
Use manual paging without autoplay or seen tracking. Open event detail after
the cover dismisses. See docs/design/references/discover-stories.md.

Debug and all feed suites passed. Of 1,300 tests, only #210 failed with the
SQL 57014 timeout reproduced on main dcb7807. No retry. Verify on a signed-in
device after the owner applies the prerequisites. No hosted changes.
Release compiled with previews excluded.

PR #248 review moved the two-point photo ring to StrokeWidth.storyRing
in Shared/Design. The build and feed suites passed. Only the known #210
timeout failed in 1,300 tests. GitHub billing prevented the original CI run.

Synced #248 with #227 at 2ca0c5d. Only progress notes conflicted. Debug and
Release passed. The sole failure among 1,301 tests was #210 (SQL 57014).
Repository visibility is now public at the owner's request.

Synced #248 with #227 at 5934f12. Kept both progress entries and verified
the story viewer patch was unchanged. Debug and Release builds and all 1,322
unit tests passed. Signed-in visual verification remains outstanding.
