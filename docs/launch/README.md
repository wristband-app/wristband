# Launch checklist

What's built, and the steps that need a person with access (Supabase dashboard, the paid Apple
Developer account). Branch `feat/launch-essentials`.

## Current owner steps

These are the hosted steps the app cannot do from a client build:

1. Apply pending migrations with `npx supabase db push`, including `20261222120000_private_visibility.sql`, `20261222130000_nullable_score.sql`, and `20261222140000_likes_replies.sql`.
2. Deploy `harvest-events` and keep the harvest secrets in [events.md](events.md) set. Search still imports on demand when results are thin.
3. For simulator walkthroughs without Sign in with Apple, turn on Anonymous sign-ins in Supabase Auth. The Debug **Continue as guest** button uses that session when it is available.
4. Finish the Apple and push secrets listed below before a store build.

| # | Item | Built | Still needs |
|---|------|-------|-------------|
| 1 | Terms + Privacy Policy, linked in the app | Welcome links, Settings → About, pages in `wristband-app/wristband-web` | GitHub Pages turned on for wristband-web |
| 2 | Report + block + content filter (Guideline 1.2) | `blocks`, `reports`, `moderation.blocked_terms`; Friend profile ••• menu; Settings → Blocked accounts | Someone checking reports daily ([moderation.md](moderation.md)) |
| 3 | Real events | `import-events` (Ticketmaster upcoming + MusicBrainz past), called by Search when results are thin | Secrets + deploy (below) |
| 5 | Privacy manifest | `wristband/wristband/PrivacyInfo.xcprivacy` | App Store privacy answers to match ([app-store.md](app-store.md)) |
| 6 | Account deletion on the live server | Already merged (F10-05) | Apple secrets + deploy `delete-account` (below) |
| 7 | Settings | Notifications, Blocked accounts, Download my data, Terms / Privacy / Contact, version | — |
| 8 | Push notifications | `push_tokens`, `send-push`, app registration | APNs key + webhook ([push.md](push.md)) |
| 10 | Minimum age | Neutral birthday check (13+) on Welcome; Terms say 13+ | Age rating answers ([app-store.md](app-store.md)) |

## 1. Database

Five new migrations (`20261121130000` … `20261121150000`). From the repo root, after
`npx supabase login` and `npx supabase link --project-ref <project-ref>`:

```sh
npx supabase db push
```

`supabase/tests/rls_guard.sql` has probes for every new table and function.

## 2. Edge functions and secrets

```sh
npx supabase functions deploy import-events
npx supabase functions deploy send-push
npx supabase functions deploy delete-account
npx supabase functions deploy harvest-events
npx supabase functions deploy artist-photos   # needs MB_USER_AGENT and HARVEST_SECRET; scheduled by pg_cron
```

Secrets (Dashboard → Edge Functions → Secrets, or `npx supabase secrets set NAME=value`).
Never commit them.

| Secret | Used by | Value |
|--------|---------|-------|
| `TICKETMASTER_API_KEY` | import-events | Ticketmaster Developer → app → Consumer Key (the secret isn't needed) |
| `MB_USER_AGENT` | import-events, artist-photos | `Wristband/0.1.0 ( <contact email> )` — MusicBrainz requires a contact |
| `PUSH_WEBHOOK_SECRET` | send-push | Any long random string; also set on the webhook ([push.md](push.md)) |
| `APNS_KEY_ID`, `APNS_PRIVATE_KEY`, `APNS_TEAM_ID` | send-push | APNs auth key (.p8) from the Apple Developer account |
| `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_CLIENT_ID`, `APPLE_PRIVATE_KEY` | delete-account | Sign in with Apple key, to revoke Apple tokens on account deletion (App Store requirement) |

`SUPABASE_URL` and the service key are provided to functions automatically.

### Optional: keep a city's upcoming shows fresh

Search imports on demand. To also pre-load a city every morning, enable `pg_cron` and `pg_net`
(Dashboard → Database → Extensions) and run in the SQL editor, using a JWT key (Settings → API →
legacy `anon` key) because the function verifies JWTs:

```sql
select cron.schedule('import-edmonton', '0 9 * * *', $$
  select net.http_post(
    url := 'https://<project-ref>.supabase.co/functions/v1/import-events',
    headers := '{"Content-Type": "application/json", "Authorization": "Bearer <legacy anon key>"}'::jsonb,
    body := '{"city": "Edmonton", "countryCode": "CA"}'::jsonb);
$$);
```

Each city costs up to 2 Ticketmaster calls a day (limit 5,000/day).

## 3. Apple (whoever publishes)

- Capabilities on the `com.wristband.wristband` App ID: **Sign in with Apple** and **Push
  Notifications** (the entitlements file already asks for both).
- Keys: one **APNs** key and one **Sign in with Apple** key (both .p8) → the secrets above.
- App Store Connect: privacy answers, age rating, URLs and review notes in [app-store.md](app-store.md).

## Notes

- Free Apple IDs can't use Sign in with Apple or Push, so builds installed with a free account
  (xtool) open to the Welcome screen but can't sign in. Use the publisher's team to test those.
- The website's own tables (`waitlist`, `site_requests`, `page_events`) live in the same
  Supabase project, created from `wristband-web/supabase/website.sql`, not from these migrations.
