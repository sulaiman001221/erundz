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
  order-route/          order id -> the road route from pickup to delivery
  simulate-provider/    DEV ONLY: a fake rider for testing live tracking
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

## Live order tracking

```
paid -> accepted -> picked_up -> on_the_way -> delivered -> completed
```

- `orders.status` holds the rider part (`pending` until a provider accepts);
  "paid" is `payment_status`. Every step also lands in **`order_events`**
  (`paid` is written by `mark_payment_success`, `cancelled` by `cancel_request`),
  which is what the timeline shows.
- **`provider_locations`**: the provider's latest position, one row per provider
  per order (lat, lng, heading, updated_at).
- **`advance_order(order_id, status, provider_id)`** is the only way an order
  moves forward. It's strictly in sequence, needs a paid and uncancelled order,
  can't be undone, and is idempotent. Only the server (service role) can call
  it; the provider app will, later.
- Realtime is on for `orders`, `requests`, `order_events` and
  `provider_locations`. Row-level security means a customer sees the timeline and
  rider position of their own orders only, and nobody can write either table
  through the API.

### Road routes

The route line (and the rider following the streets) comes from Google's
**Routes API**, called only on the server and saved on the order
(`orders.route_polyline`), so each order is looked up once. To switch it on:

1. In Google Cloud enable **Routes API**.
2. Create a **second** API key, restricted to the Routes API only, with no
   application restriction (it is used by the server, not by a phone).
3. Put it in the repo-root `.env` as `GOOGLE_ROUTES_API_KEY` and run
   `node supabase/deploy-functions.js`, which stores it as a function secret.

It never goes in the app. Without it there is no route line and the rider moves
in a straight line.

### The simulator (dev only)

`simulate-provider` stands in for the provider app. It's switched off unless the
function secret `SIMULATOR_ENABLED` is `true`, which you set with:

```bash
node supabase/deploy-functions.js --simulator
```

Never do that on a production project, and delete the function before launch.
The caller must be the order's own customer. For a paid order it plays a rider
through the whole flow in about two minutes (a position every 2 s); calling it
again while it runs does nothing, and calling it on a stalled order resumes it.
`{"order_id": "...", "mark_paid": true}` first records a dev payment, for use
before Paystack is set up.

## Keeping the project awake

Free projects are paused after about a week without activity; a paused project's
address stops resolving, so the app can't connect. A daily GitHub Actions job
(`.github/workflows/keep-supabase-awake.yml`) calls the `keep_alive()` function.
It uses the repository secrets `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`
(the publishable key only). If the job fails, GitHub emails the repo owner; if
the project is paused, restore it from the Supabase dashboard. Remove the job
once the project is on a paid plan.

## Functions run with `verify_jwt` off

The project signs JWTs with asymmetric keys, which the gateway check doesn't
support. `initialize-payment`, `verify-payment`, `order-route` and
`simulate-provider` check the caller's token with Supabase Auth themselves; `paystack-webhook` is authenticated by Paystack's
signature.

## Deploying

`node supabase/deploy-functions.js [name ...]` uploads each function as one
file (its `index.ts` with the `_shared` files it imports inlined), and sets the
`PAYSTACK_SECRET_KEY` and `GOOGLE_ROUTES_API_KEY` secrets when `.env` has them. With the Supabase
CLI, `supabase functions deploy` works directly from this folder.

## Google (Places and Maps)

Enable these in Google Cloud for the key in `GOOGLE_MAPS_API_KEY`, with billing
on: **Places API (New)** and **Maps SDK for Android**. Then restrict the key to
Android apps (package `com.erundz.erundz` plus the signing SHA-1) and to those
two APIs.

The key reaches the app two ways, both from gitignored local files: the Maps SDK
reads `MAPS_API_KEY` from `apps/customer_app/android/local.properties`, and the
Places lookup reads `GOOGLE_MAPS_API_KEY` from `apps/customer_app/dart_define.json`.
