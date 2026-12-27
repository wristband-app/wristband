# Auth Providers Setup (Supabase Dashboard)

The iOS app supports **Sign in with Apple**, **Google** (via Supabase OAuth + `ASWebAuthenticationSession`), and **Email + password** (with 6-digit email verification and password reset).

## 1. Redirect URLs & OTP Length (configured via Supabase CLI)

Configured in `supabase/config.toml` and pushed with `supabase config push`:

- `auth.additional_redirect_urls`:
  - `com.wristband.wristband://auth/callback`
  - `com.wristband.wristband://auth/reset-password`
- `auth.email.otp_length = 6`

Both URLs match the `com.wristband.wristband` URL scheme registered in `wristband/Info.plist`.

## 2. Google Sign-In

1. In [Google Cloud Console](https://console.cloud.google.com/apis/credentials), create an **OAuth 2.0 Client ID** of type **Web application** (Supabase OAuth exchanges the code server-side).
2. Add your Supabase callback URL as an **Authorized redirect URI**:
   `https://huvtbvszdttoretofeje.supabase.co/auth/v1/callback`
3. Add `[auth.external.google]` to `supabase/config.toml` (using `env(...)` for the secret) and push with `supabase config push`, or paste the **Client ID** and **Client Secret** into **Supabase Dashboard → Authentication → Providers → Google**.

No third-party Google SDK is required in Xcode.

## 3. Email + Password Confirmation

- **Free tier (default SMTP):** Supabase's default confirmation email sends a link (`{{ .ConfirmationURL }}`). Tapping it redirects to `com.wristband.wristband://auth/callback`, signs the user in, and automatically advances out of `EmailVerifyView`.
- **Custom SMTP / Pro tier (6-digit OTP code in email):** Once custom SMTP is configured in Supabase, uncomment/add `[auth.email.template.confirmation]` pointing to `./supabase/templates/confirmation.html` (which includes `{{ .Token }}`) and run `supabase config push`.
