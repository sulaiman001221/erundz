# Erundz – Customer App (Stage 1 MVP)

On-demand errand marketplace for Johannesburg. **Get It Done Your Way.**

Stage 1 is UI, Riverpod state and form validation only. Everything is mock data;
there are no backend, payment, map or notification calls.

## Run

```bash
flutter pub get
flutter run
flutter test
```

## What's in Stage 1

- Home: service cards (Send, Receive, Shopper, Custom), weekly promo, recent orders
- Send / Receive forms: pickup, delivery, item, optional instructions, budget (R50–R150)
  - Instructions turn an order into *Personal Convenience*; without them it is *Instant Courier*
  - Receive pre-fills the delivery address with the customer's location
- Shopper form is collected, then shows a "coming soon" alert; Custom shows "coming soon"
- Confirmation screen; the new order is added to Recent orders (in memory only)
- Floating pill bottom nav (80% width). Activity and Profile are placeholders

## Structure

```
lib/
  main.dart
  models/      request, order, user
  providers/   service (nav + user), form (per-service draft), order
  screens/     app_shell, home, send/receive/shopper/custom forms, confirmation
  widgets/     service_card, location_input, budget_slider, bottom_nav,
               errand_form (shared), form_page, order_tile, coming_soon_dialog
  utils/       app_theme, mock_data
assets/        rider illustrations
```

## Brand

Primary `#B623FB`, inactive gray `#A0A0A0`.

## Later stages

Stage 2 Supabase + phone OTP + Google Maps · Stage 3 Paystack + backend orders ·
Stage 4 full Shopper/Custom · Stage 5 polish and store beta.

Secrets live in the repo-root `.env` (gitignored); see `.env.example`.
