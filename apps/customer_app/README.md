# Erundz – Customer App

On-demand errand marketplace for Johannesburg. **Get It Done Your Way.**

Stage 4: live order tracking with a simulated provider, on top of Stage 3
(Places autocomplete + Paystack test payments) and Stage 2 (Supabase + login).
There is no provider app or push notifications yet.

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
- **Home:** a full-screen Google map in colour with named places (centred on you
  if location is allowed, Cosmo City otherwise), the search bar floating on it,
  and a services sheet that drags between three heights (`widgets/home_sheet.dart`):
  all four services with a strip of map (where it starts), full screen, or one
  row that scrolls sideways. A slim promo row appears only when the `promotions`
  table has a live one.
- **Rider on the map:** while an order has a rider, the motorcycle follows the
  streets along the order's route line, and a card opens the order. Without a
  route (see "Road routes" in the backend README) it moves in a straight line.
- **Map markers** are drawn in code (`widgets/map_icons.dart`): a motorcycle seen
  from above that turns the way it travels, and pickup/delivery points.
- **Send / Receive:** address fields suggest South African places as you type
  (Google Places API (New), debounced 300 ms). Both addresses must be picked from
  the suggestions, because the price comes from the road distance between them.
  Instructions turn it into a *Personal Convenience* request, otherwise
  *Instant Courier*.
- **Automatic price:** a price card shows the amount, distance and rough time
  once both addresses are in. The server sets the price (see "Automatic pricing"
  in the backend README); the app only passes the quote's id. Shopper, which
  isn't live, still has its slider.
- **Confirm & Pay:** saves the request (the database creates its order and the
  80/20 split), opens Paystack checkout in an in-app browser, then asks the
  server to verify. Success, cancel and failure all leave a clear state.
- **Confirmation:** payment status, live (it updates by itself when the webhook
  lands), a map of the route, and Pay again if it wasn't completed.
- **Activity:** errands on the go are dark cards with a five-step progress bar,
  live status, Pay or Track live, and Cancel while still allowed. Finished ones
  hang on a dated timeline below, with the price, the rider and **Rebook**.
  Filter by All, Send or Receive. Everything updates over Supabase Realtime, with
  no refresh.
- **Order screen:** the map, who delivered it, date, price, pickup and drop-off
  with times, and the status timeline (from `order_events`). While it's running
  the rider's marker glides between updates, with an ETA that is straight-line
  distance over an assumed 30 km/h, always labelled "approx.". Subscriptions
  close with the screen. Offline shows "Reconnecting..." and the latest state is
  refetched when the connection returns (also retried automatically if a stream
  breaks).
- **Rebook:** same places and item. A sheet shows today's price and who will be
  asked first (the rider from last time); if they're on another job, someone else
  takes it and the order screen says so.
- **Profile:** a dark "errand pass" with the photo, name, join date and what has
  been delivered (errands, km, riders), a ring that fills as the profile is
  completed, and tiles for the pages below. Personal details and log out sit
  underneath.
  - **Saved places:** Home, Work and up to 10 in all. They appear under an empty
    address field on Send and Receive and fill it in one tap.
  - **Payments:** what has been paid, with refunds marked. No card details are
    held by Erundz.
  - **Help:** short answers about prices, cancelling, refunds and rebooking. Keep
    them in step with how the app behaves. There is no support contact yet.
  - **Safety:** South African emergency numbers (opens the dialler) and tips.
  - **Photo:** from the camera or gallery, shrunk to 640 px before upload.
- Shopper and Custom still show "coming soon".

## Dev login (until real SMS)

With `DEV_AUTH_BYPASS=true` and `DEV_AUTH_PASSWORD` set in `dart_define.json`,
any number and any 6-digit code signs in and no SMS is sent. Each number becomes
a real phone account (sign-in, or sign-up the first time), so the same number
always gets the same data. This is compiled out of release builds
(`Env.devAuthEnabled` is false when `kReleaseMode`).

## Dev tools (debug builds only)

- **Dev login:** any number + any code (see above).
- **Rider simulator:** the order screen has a "Simulate rider (dev)" button. It
  calls the `simulate-provider` Edge Function, which walks a fake rider through
  accepted, picked up, on the way, delivered and completed in about 2 minutes,
  writing `provider_locations` and `order_events` on the server (service role,
  never in the app). On an unpaid order the button also records a dev payment, so
  the whole flow works before Paystack is set up. The button sits behind
  `kDebugMode`, so it isn't in release builds, and the function refuses every call
  unless the server secret `SIMULATOR_ENABLED` is `true` (only the dev project).
  On a rebooked order, the "Pretend ... is busy" switch tests the hand-over to
  another rider.

## Before any TestFlight or Play release

**Remove dev simulator and OTP bypass before any release.** Both are gated to
debug builds, but they must be deleted, not just disabled: the
`simulate-provider` function (and its `SIMULATOR_ENABLED` secret) and the
`DevAuthRepository` / `DEV_AUTH_*` login.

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
                       (auth, profile, request, promotion, payment, places,
                       pricing, tracking, saved places, camera and dialler)
  models/              user, request (form), errand_request (row), order, rider,
                       promotion
  providers/           auth, user, request, order, pricing, promotion, form,
                       service(nav)
  screens/             auth_gate, login, app_shell, home, activity, profile,
                       edit_profile, send/receive/shopper/custom, confirmation
  widgets/             activity_cards, order_actions, price_card, route_ladder,
                       profile_pass, setup_card, sub_page,
                       place_field, service_card, bottom_nav, ...
  utils/               app_theme, constants, phone, error_text, dates
```

## Brand

Black and white only. Soft off-white page (`#EAEAED`), charcoal service cards,
black buttons. Tune colours in `lib/utils/app_theme.dart` (`AppColors`).

## Later stages

Stage 4 provider app, live
tracking, notifications · Stage 5 testing and soft launch.

Secrets live in the repo-root `.env` (gitignored); see `.env.example`.
