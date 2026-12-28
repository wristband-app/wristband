# App Store Connect

Answers that match the app as built. Keep them in sync with `PrivacyInfo.xcprivacy` and the
Privacy Policy.

## URLs

| Field | Value |
|-------|-------|
| Privacy Policy URL | https://wristband-app.github.io/wristband-web/privacy.html |
| Support URL | https://wristband-app.github.io/wristband-web/#contact |
| Marketing URL | https://wristband-app.github.io/wristband-web/ |
| License agreement | Apple's standard EULA, plus our Terms (https://wristband-app.github.io/wristband-web/terms.html), which users accept on the Welcome screen |

## App Privacy ("nutrition label")

**Data used to track you:** none. **Data not linked to you:** none.

**Data linked to you** — all for *App Functionality* only:

| Category | Type | What it is |
|----------|------|------------|
| Contact Info | Email Address | From Sign in with Apple (may be a relay address) or email sign-up |
| Contact Info | Name | Display name |
| Identifiers | User ID | Account ID / username |
| User Content | Photos or Videos | Profile photo |
| User Content | Other User Content | Wristbands, scores, notes, follows, reports, replies, shows people add |
| Location | Coarse Location | The city the user picks, and with permission the phone's location rounded to about 1 km, for shows nearby |

## Age rating

- User-generated content and messaging between users: **Yes** (profiles, notes, follows) —
  with reporting, blocking and filtering in place.
- No violence, sexual content, gambling, alcohol / drugs, horror, medical content or
  unrestricted web access.
- Expected result: **13+**, matching the Terms and the in-app age check.

## Review notes (paste into "Notes" for App Review)

> Wristband is a concert diary. People sign in with Apple or with email and a password.
> Test account: <email> / <password> (create it before submitting, and log a few shows with it).
> Location is optional. It centres the map and is rounded to about 1 km before it leaves the phone.
> Safety (Guideline 1.2): open any person's profile (Feed → a friend's card, or Search →
> People) and tap ••• in the top right to **Report** or **Block**. Blocked accounts are listed
> in Profile → Settings → Blocked accounts. To report a reply, open the replies on a Feed post and
> tap ••• next to it. Usernames, display names, notes and replies are filtered
> server-side, and reports are reviewed within 24 hours.
> Account deletion: Profile → Settings → Delete account (also revokes Sign in with Apple).
> Data export: Profile → Settings → Download my data.
> New accounts must confirm they are 13+ before signing in.

## Before submitting

- [ ] Migrations pushed and functions deployed ([README.md](README.md))
- [ ] Apple secrets set (delete-account revoke, APNs)
- [ ] GitHub Pages on for wristband-web (the Terms / Privacy links resolve)
- [ ] Someone assigned to check reports daily ([moderation.md](moderation.md))
