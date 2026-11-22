# Push notifications

Every new Activity row (someone followed you, was at your show, logged their first wristband)
becomes an iPhone notification with the same sentence as the Activity screen.

```
notifications INSERT ──Database Webhook──▶ send-push ──▶ APNs ──▶ phone
                                              │
                         push_tokens (saved by the app via register_push_token)
```

## App side (done)

- The Notify onboarding step (or Settings → Notifications) asks permission, then the app
  registers with APNs (`PushRegistrar.swift`).
- The token is saved for the signed-in account (`register_push_token`) and removed on sign-out.
- Debug builds use the sandbox APNs environment; TestFlight / App Store builds use production.
- `wristband.entitlements` has `aps-environment`. The App ID needs the **Push Notifications**
  capability (automatic signing turns it on).

## Server side (to do once)

1. **APNs key**: Apple Developer → Certificates, IDs & Profiles → Keys → **+** → Apple Push
   Notifications service. Download the .p8 (only once) and note the Key ID and Team ID.
2. **Secrets** (Edge Functions → Secrets): `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_PRIVATE_KEY`
   (the whole .p8 text, including the BEGIN/END lines), and `PUSH_WEBHOOK_SECRET` (a long random
   string). Optional `APNS_BUNDLE_ID` if it isn't `com.wristband.wristband`.
3. **Deploy**: `npx supabase functions deploy send-push` (JWT verification is off for this
   function in `config.toml`; the webhook secret is the check).
4. **Webhook**: Database → Webhooks → **Create a new hook**
   - Table `public.notifications`, event **Insert**
   - Type: HTTP Request, POST, URL `https://huvtbvszdttoretofeje.supabase.co/functions/v1/send-push`
   - HTTP header: `x-webhook-secret: <PUSH_WEBHOOK_SECRET>`

## Behaviour

- No push between people who have blocked each other.
- Tokens Apple reports as dead (410 / BadDeviceToken / Unregistered) are deleted.
- Missing APNs secrets make the function a no-op (logged), never an error for the database.

## Checking it

Edge Functions → send-push → Logs shows one line per notification:
`{"fn":"send-push","ok":true,"kind":"follow","devices":1,"sent":1}`.
