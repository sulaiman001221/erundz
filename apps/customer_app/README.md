# Erundz – Customer App

On-demand errand marketplace for Johannesburg. **Get It Done Your Way.**

Stage 2: real Supabase backend with phone-OTP login. No payments, maps,
tracking or notifications yet (Stages 3-4).

## Run

The app needs the Supabase URL and publishable key at build time:

```bash
cp dart_define.example.json dart_define.json   # then fill in (gitignored)
flutter pub get
flutter run --dart-define-from-file=dart_define.json
flutter test
```

Both values come from the Supabase dashboard (Project Settings -> API Keys) and
the repo-root `.env`. Only the **publishable** key ever goes in the app; the
secret key and DB password stay server-side.

## What's in Stage 2

- **Login:** South African mobile number -> 6-digit code. Signed-out users only
  see the login screen. Real SMS is the **last** stage; until then dev builds use
  a dev-only login where any number and any 6-digit code works (see below).
- **Home:** the four services, plus a promo card from the `promotions` table
  (hidden when none are live).
- **Send / Receive:** the form inserts a row into `requests`. Instructions turn
  it into a *Personal Convenience* request, otherwise *Instant Courier*.
- **Confirmation:** shows the request reference; "Pay R..." is present but
  disabled until Paystack (Stage 3).
- **Activity:** the customer's requests, live via Supabase Realtime, with cancel
  for pending ones. Styling is a placeholder until the Activity design lands.
- **Profile:** phone, name, email (edit name/email), log out.
- Shopper and Custom still show "coming soon".

## Dev login (until real SMS)

With `DEV_AUTH_BYPASS=true` and `DEV_AUTH_PASSWORD` set in `dart_define.json`,
any number and any 6-digit code signs in and no SMS is sent. Each number becomes
a real phone account (sign-in, or sign-up the first time), so the same number
always gets the same data. This is compiled out of release builds
(`Env.devAuthEnabled` is false when `kReleaseMode`).

## Before launch (auth stage)

1. Set up the SMS provider in Supabase (Twilio) and test a real OTP.
2. In Supabase Auth, turn **phone autoconfirm** (`sms_autoconfirm`) **off**.
   While it's on, anyone can create an account for any number without proving
   they own it.
3. Delete `DevAuthRepository` and `DEV_AUTH_*` (`env.dart`, `auth_provider.dart`,
   `login_screen.dart`, `dart_define*.json`, `.env`).
4. Delete any accounts created during testing.

## Backend

`supabase/migrations/` (repo root) holds the schema: `users`, `requests`,
`orders`, `reviews`, `shop_items`, `promotions`, all with row-level security.
Customers can only read their own rows, can't set status/provider/role, and
can't touch `orders` (the server creates those when a provider accepts).
Cancelling goes through the `cancel_request` function.

## Structure

```
lib/
  main.dart            Supabase init + app
  config/              build-time env
  data/                repository interfaces + Supabase implementations
  models/              user, request (form), errand_request (row), order, promotion
  providers/           auth, user, request, order, promotion, form, service(nav)
  screens/             auth_gate, login, app_shell, home, activity, profile,
                       edit_profile, send/receive/shopper/custom, confirmation
  widgets/             service_card, request_tile, budget_slider, bottom_nav, ...
  utils/               app_theme, constants, phone, error_text
```

## Brand

Black and white only. Soft off-white page (`#EAEAED`), charcoal service cards,
black buttons. Tune colours in `lib/utils/app_theme.dart` (`AppColors`).

## Later stages

Stage 3 Paystack + Google Maps (Routes API) · Stage 4 provider app, live
tracking, notifications · Stage 5 testing and soft launch.

Secrets live in the repo-root `.env` (gitignored); see `.env.example`.
