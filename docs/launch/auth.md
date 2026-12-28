# Auth Providers Setup (Supabase Dashboard)

The iOS app supports **Sign in with Apple**, **Google** (via Supabase OAuth + `ASWebAuthenticationSession`), and **Email + password** (with 6-digit email verification and password reset).

## 1. Redirect URLs & OTP Length (Supabase Dashboard)

**Do not run `supabase config push` on the hosted project.** `supabase/config.toml` is for local
and CI use. The CLI fills anything it omits with local defaults, so a push turns off Sign in with
Apple and sets the site URL to `http://127.0.0.1:3000`.

- **Authentication → URL Configuration → Redirect URLs:**
  - `com.wristband.wristband://auth/callback`
  - `com.wristband.wristband://auth/reset-password`
- **Authentication → Providers → Email:** Confirm email on, OTP length 6

Both URLs match the `com.wristband.wristband` URL scheme registered in `wristband/Info.plist`.

## 2. Google Sign-In

1. In [Google Cloud Console](https://console.cloud.google.com/apis/credentials), create an **OAuth 2.0 Client ID** of type **Web application** (Supabase OAuth exchanges the code server-side).
2. Add your Supabase callback URL as an **Authorized redirect URI**:
   `https://huvtbvszdttoretofeje.supabase.co/auth/v1/callback`
3. Paste the **Client ID** and **Client Secret** into **Supabase Dashboard → Authentication → Providers → Google**.

4. Set `WelcomeView.isGoogleEnabled` to `true`. The button is hidden until then.

No third-party Google SDK is required in Xcode.

## 3. Email + Password Confirmation

- **Free tier (default SMTP):** Supabase's default confirmation email sends a link (`{{ .ConfirmationURL }}`). Tapping it redirects to `com.wristband.wristband://auth/callback`, signs the user in, and automatically advances out of `EmailVerifyView`.
- **Custom SMTP / Pro tier (6-digit OTP code in email):** Once custom SMTP is configured in Supabase, paste `supabase/templates/confirmation.html` (which includes `{{ .Token }}`) into **Authentication → Email Templates → Confirm signup**.
