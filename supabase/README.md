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
  quote/                pickup + delivery -> the price of that trip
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

## Automatic pricing

```
price = base + km x (per_km + fuel per km x empty running)
        at least the minimum, rounded up to a whole rand
```

The numbers are the single row of **`pricing_rules`**. Change them in the
Supabase Table Editor; new quotes use them at once, and orders already placed
keep their price.

| Column | Now | Meaning |
| --- | --- | --- |
| `base_cents` | 2000 | charged on every trip |
| `per_km_cents` | 575 | rider's time and wear per km, fuel not included |
| `fuel_cents_per_litre` | 2672 | petrol; update when it changes each month |
| `litres_per_100km` | 3.00 | a delivery motorcycle |
| `empty_km_factor` | 1.60 | fuel for riding to the pickup and back |
| `minimum_cents` | 4000 | cheapest trip |
| `convenience_cents` | 1500 | added when there are special instructions |

There is no distance limit: riders will turn down trips they can't manage.

That gives about R40 for 1 km, R56 for 5 km, R91 for 10 km and R161 for 20 km.
These are launch estimates, not tested against real riders.

The app asks the `quote` function for a price, which measures the road distance
(Routes API, or the straight line x 1.4 if that fails), saves a row in `quotes`
valid for 30 minutes and returns its id. The request carries `quote_id`; a
database trigger checks the quote is this customer's, unexpired and for these
coordinates, and takes the amount from it. A request without a quote is refused,
so Send and Receive need both addresses picked from the suggestions. Customers
can't read `pricing_rules` or `quotes`, and are limited to 40 new quotes an hour.

## Rebooking

`rebook_request(request_id)` copies a finished or cancelled request of the
caller's: same places and item, at **today's** price for the same distance
(`rebook_price` shows it first). It remembers the rider who did it in
`requests.preferred_provider_id`. Calling it twice before paying returns the same
copy.

`match_provider(order_id)` (server only) picks the preferred rider if they're not
on another job, otherwise another free one. The simulator uses it now; the
provider app will need online/offline and an offer with a timeout. `my_riders()`
gives a customer the first name and picture of riders on their own orders,
nothing else.

## Saved places and profile photos

- `saved_places`: a customer's own named addresses (10 at most, one per name).
  Row-level security hides them from everyone else.
- Photos live in the public **`avatars`** storage bucket (images up to 2 MB).
  Anyone who has a photo's address can view it, so riders can be shown it, but a
  customer can only add or remove files in the folder named after their own id,
  and `users.profile_picture_url` only accepts a file from that folder.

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

**Cash:** a request may carry `payment_method = 'cash'` (chosen at insert,
never changed afterwards). Its order needs no payment before it starts: the
timeline begins with a `placed` event, `advance_order` accepts it while
`payment_status` is still `pending`, and the order becomes `paid` when it is
delivered (the rider has the cash). `initialize-payment` refuses cash orders.
`rebook_request(id, method)` repeats an errand paid either way.

Order payment states: `pending` -> `paid`. If a request is cancelled after
payment (or a payment lands on a cancelled order) the order becomes `refund_due`;
refunds are issued by hand in the Paystack dashboard for now. A second charge on
an already-paid order is left in `payments` (two `success` rows for one order)
for a manual refund.

## Live order tracking

```
paid -> accepted -> picked_up -> on_the_way -> delivered -> completed
```

A cash order starts at `placed` instead of `paid` (see Cash above).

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
before Paystack is set up. Cash orders need no payment, so it serves them
straight away. In debug builds the customer app calls it automatically (cash
right after the request, card once paid), so nobody taps "start" in dev. There are two fake riders, Sipho and Thabo;
`"preferred_busy": true` pretends the rider asked for on a rebooking is taken.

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
support. `initialize-payment`, `verify-payment`, `order-route`, `quote` and
`simulate-provider` check the caller's token with Supabase Auth themselves;
`paystack-webhook` is authenticated by Paystack's signature.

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
