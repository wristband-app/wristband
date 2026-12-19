# wristband

An iPhone app for logging the concerts you've been to: every show is a collectible wristband
you rate out of 10, share, and compare with friends.

- **App**: SwiftUI, iOS 26.4+ — `wristband/wristband.xcodeproj` (scheme `wristband`).
  Build and test commands are in [AGENTS.md](AGENTS.md).
- **Backend**: Supabase — schema and RLS in `supabase/migrations`, tests in
  `supabase/tests/rls_guard.sql`, edge functions in `supabase/functions`.
- **Events**: Ticketmaster, SeatGeek, setlist.fm and MusicBrainz, harvested city by city every
  minute — see [docs/launch/events.md](docs/launch/events.md).
- **Launch checklist** (secrets, push, moderation, App Store): [docs/launch](docs/launch/README.md).
- **Status and next steps**: [PROGRESS.md](PROGRESS.md) · [ROADMAP.md](ROADMAP.md).
- **Website**: [wristband-app/wristband-web](https://github.com/wristband-app/wristband-web).

Local config: copy `wristband/Config.example.xcconfig` to `Config.xcconfig` and fill in
`SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`.

## Rights and security

Wristband reserves all rights to its original code and designs. See [LICENSE](LICENSE)
for third-party notices. Use your own development project and keep credentials in
ignored local files. Never include API keys, user records or raw logs in public issues.
