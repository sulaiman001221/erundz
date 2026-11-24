# Erundz – Customer App

On-demand errand marketplace for Johannesburg. **Get It Done Your Way.**

Stage 3: Google Places address autocomplete and Paystack payments (test mode)
on top of the Stage 2 Supabase backend. No live tracking or notifications yet.

## Run

The app needs the Supabase URL and publishable key at build time:

```bash
cp dart_define.example.json dart_define.json   # then fill in (gitignored)
flutter pub get
flutter run --dart-define-from-file=dart_define.json
flutter test
```

`dart_define.json` (gitignored) holds the Supabase URL and **publishable** key,
the Google Maps key, and the dev-login flags. The Supabase secret key, the DB
password and the Paystack secret key never go in the app. The Paystack secret
lives only in Supabase function secrets. `android/local.properties` (also
gitignored) holds `MAPS_API_KEY` for the Maps SDK. See `../../supabase/README.md`
for the Google and Paystack setup.

## What's in Stage 2

- **Login:** South African mobile number -> 6-digit code. Signed-out users only
  see the login screen. Real SMS is the **last** stage; until then dev builds use
  a dev-only login where any number and any 6-digit code works (see below).
- **Home:** the four services, plus a promo card from the `promotions` table
  (hidden when none are live).
- **Send / Receive:** address fields suggest South African places as you type
  (Google Places API (New), debounced 300 ms). Picking one saves its address and
  coordinates; unpicked free text is refused unless Places is unreachable.
  Instructions turn it into a *Personal Convenience* request, otherwise
  *Instant Courier*.
- **Confirm & Pay:** saves the request (the database creates its order and the
  80/20 split), opens Paystack checkout in an in-app browser, then asks the
  server to verify. Success, cancel and failure all leave a clear state.
- **Confirmation:** payment status, live (it updates by itself when the webhook
  lands), a map of the route, and Pay again if it wasn't completed.
- **Activity:** the customer's requests with payment status (Paid / Unpaid /
  Refund due), a Pay button for unpaid ones, and cancel for pending ones, all live
  via Supabase Realtime. Styling is a placeholder until the Activity design lands.
- **Profile:** phone, name, email (edit name/email), log out.
- Shopper and Custom still show "coming soon".

## Dev login (until real SMS)

With `DEV_AUTH_BYPASS=true` and `DEV_AUTH_PASSWORD` set in `dart_define.json`,
any number and any 6-digit code signs in and no SMS is sent. Each number becomes
a real phone account (sign-in, or sign-up the first time), so the same number
always gets the same data. This is compiled out of release builds
(`Env.devAuthEnabled` is false when `kReleaseMode`).

## Before any TestFlight or Play release

**Remove the dev OTP bypass.** It's gated to debug/profile builds
(`!kReleaseMode`) and off unless `DEV_AUTH_*` is set, but it must be deleted, not
just disabled, before anything ships.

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
  data/                repository interfaces + Supabase/Google implementations
                       (auth, profile, request, promotion, payment, places)
  models/              user, request (form), errand_request (row), order, promotion
  providers/           auth, user, request, order, promotion, form, service(nav)
  screens/             auth_gate, login, app_shell, home, activity, profile,
                       edit_profile, send/receive/shopper/custom, confirmation
  widgets/             place_field, route_map_preview, request_tile, service_card,
                       budget_slider, bottom_nav, ...
  utils/               app_theme, constants, phone, error_text
```

## Brand

Black and white only. Soft off-white page (`#EAEAED`), charcoal service cards,
black buttons. Tune colours in `lib/utils/app_theme.dart` (`AppColors`).

## Later stages

Stage 4 provider app, live
tracking, notifications · Stage 5 testing and soft launch.

Secrets live in the repo-root `.env` (gitignored); see `.env.example`.
