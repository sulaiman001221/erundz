# Erundz backend (Supabase)

Project: `Erundz_database` (ERUNDZ org). Everything here is applied through the
Supabase Management API using `SUPABASE_PROJECT_REF` and
`SUPABASE_ACCESS_TOKEN` from the repo-root `.env`.

```
migrations/   numbered SQL, applied in order
functions/    Edge Functions (Deno/TypeScript)
  _shared/      helpers used by all functions
  initialize-payment/   order id -> Paystack checkout URL
  verify-payment/       asks Paystack, then marks the order paid
  paystack-webhook/     Paystack -> us, the source of truth
config.toml   per-function settings for the Supabase CLI
manual/       one-off scripts, never run automatically
deploy-functions.js     deploys the functions (see below)
```

## Money

Everything is **integer cents** (`requests.budget_cents`, `orders.*_amount`,
`payments.amount_cents`); only the UI shows rands. Every request gets an order
from a database trigger, which fixes the split: the customer pays the quoted
price, 80% is the provider's and 20% (rounded half up) is Erundz's. The app can't
send or change an amount.

## Paystack (test mode)

1. In the Paystack dashboard (Test mode) copy the **public** and **secret** test
   keys into the repo-root `.env` as `PAYMENTS_PUBLIC_KEY` and
   `PAYMENTS_SECRET_KEY`.
2. Deploy and store the secret as a function secret (it never goes in the app):

   ```bash
   node supabase/deploy-functions.js
   ```

3. In Paystack: Settings -> API Keys & Webhooks -> **Test Webhook URL**:

   ```
   https://<project-ref>.supabase.co/functions/v1/paystack-webhook
   ```

   Paystack signs every webhook with your secret key
   (`x-paystack-signature`); the function rejects anything unsigned or wrongly
   signed. There's no separate webhook secret.

How a payment goes: the app asks `initialize-payment` for a checkout for an
**order id** -> the function reads the price from the database, records a
`payments` row, and returns Paystack's checkout URL -> the app shows it in a
WebView -> when it closes the app calls `verify-payment`, which asks Paystack
and, only if the charge succeeded for the right amount, marks the order paid.
Paystack's `charge.success` webhook does the same thing independently, so a
payment is never lost if the app closes early. Both go through the SQL function
`mark_payment_success`, which is idempotent and re-checks the amount against the
order.

Order payment states: `pending` -> `paid`. If a request is cancelled after
payment (or a payment lands on a cancelled order) the order becomes `refund_due`;
refunds are issued by hand in the Paystack dashboard for now. A second charge on
an already-paid order is left in `payments` (two `success` rows for one order)
for a manual refund.

## Functions run with `verify_jwt` off

The project signs JWTs with asymmetric keys, which the gateway check doesn't
support. `initialize-payment` and `verify-payment` check the caller's token with
Supabase Auth themselves; `paystack-webhook` is authenticated by Paystack's
signature.

## Deploying

`node supabase/deploy-functions.js [name ...]` uploads each function as one
file (its `index.ts` with `_shared/common.ts` inlined) and sets
`PAYSTACK_SECRET_KEY` when `PAYMENTS_SECRET_KEY` is in `.env`. With the Supabase
CLI, `supabase functions deploy` works directly from this folder.

## Google (Places and Maps)

Enable these in Google Cloud for the key in `GOOGLE_MAPS_API_KEY`, with billing
on: **Places API (New)** and **Maps SDK for Android**. Then restrict the key to
Android apps (package `com.erundz.erundz` plus the signing SHA-1) and to those
two APIs.

The key reaches the app two ways, both from gitignored local files: the Maps SDK
reads `MAPS_API_KEY` from `apps/customer_app/android/local.properties`, and the
Places lookup reads `GOOGLE_MAPS_API_KEY` from `apps/customer_app/dart_define.json`.
