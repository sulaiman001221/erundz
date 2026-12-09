// DEV ONLY. POST { order_id, mark_paid?, preferred_busy? } -> 202 { status }
//
// Stands in for the provider app, which doesn't exist yet. For a PAID (or cash) order it
// plays a fake rider through the whole flow in about two minutes:
//   accepted -> drives to pickup -> picked_up -> on_the_way (pickup to
//   delivery, a position every 2 s) -> delivered -> completed.
// It writes to provider_locations and moves the order with advance_order, so
// the customer app sees exactly what a real provider would produce.
//
// There are two fake riders. match_provider picks one: the rider the customer
// rebooked if free, otherwise the other. `preferred_busy: true` pretends the
// rebooked rider can't take it, to test that fallback.
//
// Safety: it does nothing unless the SIMULATOR_ENABLED secret is "true", which
// is only ever set on the dev project. The caller must be the order's own
// customer. It uses the service role, but only on the server, never in the app.
// Delete this function (and the secret) before any release.
import {
  authedUser,
  corsHeaders,
  json,
  serviceClient,
  UUID_RE,
} from '../_shared/common.ts';
import { decodePolyline, ensureOrderRoute } from '../_shared/routes.ts';

declare const EdgeRuntime: { waitUntil(promise: Promise<unknown>): void };

const SIM_RIDERS = [
  { phone: '27999990001', name: 'Sipho' },
  { phone: '27999990002', name: 'Thabo' },
];
const TICK_MS = 2000;
const APPROACH_MS = 10_000;
const TRAVEL_MS = 88_000;
const APPROACH_METRES = 600;

type Point = { lat: number; lng: number };

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const lerp = (a: Point, b: Point, t: number): Point => ({
  lat: a.lat + (b.lat - a.lat) * t,
  lng: a.lng + (b.lng - a.lng) * t,
});
function bearing(a: Point, b: Point): number {
  const toRad = (d: number) => (d * Math.PI) / 180;
  const y = Math.sin(toRad(b.lng - a.lng)) * Math.cos(toRad(b.lat));
  const x = Math.cos(toRad(a.lat)) * Math.sin(toRad(b.lat)) -
    Math.sin(toRad(a.lat)) * Math.cos(toRad(b.lat)) * Math.cos(toRad(b.lng - a.lng));
  return ((Math.atan2(y, x) * 180) / Math.PI + 360) % 360;
}

/** The first stretch of a path, up to the given length. */
function firstStretch(path: Point[], metres: number): Point[] {
  const out = [path[0]];
  let left = metres;
  for (let i = 1; i < path.length; i++) {
    const a = path[i - 1], b = path[i];
    const length = 111_320 *
      Math.hypot(b.lat - a.lat, (b.lng - a.lng) * Math.cos((a.lat * Math.PI) / 180));
    if (length >= left) {
      out.push(lerp(a, b, left / length));
      break;
    }
    out.push(b);
    left -= length;
  }
  return out;
}

/** The fake riders are real provider-role users, so the foreign keys hold. */
async function ensureRider(
  db: ReturnType<typeof serviceClient>,
  rider: { phone: string; name: string },
): Promise<string> {
  const { data: existing } = await db
    .from('users')
    .select('id')
    .eq('phone_number', `+${rider.phone}`)
    .maybeSingle();
  let id = existing?.id as string | undefined;
  if (!id) {
    const { data, error } = await db.auth.admin.createUser({ phone: rider.phone, phone_confirm: true });
    if (error || !data.user) throw error ?? new Error('could not create simulated provider');
    id = data.user.id;
  }
  await db.from('users')
    .update({ role: 'provider', first_name: rider.name, last_name: '(simulated)' })
    .eq('id', id);
  return id;
}

/** DEV: records a payment as if Paystack had confirmed it. */
async function markPaidForDev(db: ReturnType<typeof serviceClient>, orderId: string, cents: number) {
  const reference = `ERZ-SIM-${Date.now().toString(36)}`;
  const { error } = await db.from('payments').insert({
    order_id: orderId,
    reference,
    amount_cents: cents,
    currency: 'ZAR',
  });
  if (error) throw error;
  const { data, error: rpcError } = await db.rpc('mark_payment_success', {
    p_reference: reference,
    p_amount_cents: cents,
    p_currency: 'ZAR',
    p_transaction_id: 'simulated',
  });
  if (rpcError) throw rpcError;
  return data as string;
}

async function play(
  db: ReturnType<typeof serviceClient>,
  orderId: string,
  providerId: string,
  pickup: Point,
  delivery: Point,
  from: string,
  start: Point | null,
) {
  const put = (p: Point, heading: number) =>
    db.from('provider_locations').upsert(
      { order_id: orderId, provider_id: providerId, lat: p.lat, lng: p.lng, heading },
      { onConflict: 'order_id,provider_id' },
    );
  const advance = async (status: string) => {
    const { data, error } = await db.rpc('advance_order', {
      p_order_id: orderId,
      p_status: status,
      p_provider_id: providerId,
    });
    if (error) throw error;
    console.log('advance', orderId, status, data);
  };
  // Drives along a path (a road route when we have one), by distance.
  async function drive(path: Point[], ms: number) {
    const legs = path.slice(1).map((p, i) => Math.hypot(p.lat - path[i].lat, p.lng - path[i].lng));
    const total = legs.reduce((sum, l) => sum + l, 0);
    const at = (t: number) => {
      let left = t * total;
      for (let i = 0; i < legs.length; i++) {
        if (left <= legs[i] || i === legs.length - 1) {
          const share = legs[i] === 0 ? 1 : Math.min(1, left / legs[i]);
          return { point: lerp(path[i], path[i + 1], share), heading: bearing(path[i], path[i + 1]) };
        }
        left -= legs[i];
      }
      return { point: path[path.length - 1], heading: 0 };
    };
    const began = Date.now();
    while (true) {
      const t = Math.min(1, (Date.now() - began) / ms);
      const here = at(t);
      await put(here.point, here.heading);
      if (t >= 1) return;
      await sleep(TICK_MS);
    }
  }

  const polyline = await ensureOrderRoute(db, orderId, pickup, delivery);
  const road = polyline ? decodePolyline(polyline) : [];
  const route = road.length > 1 ? road : [pickup, delivery];
  let here = start ?? { lat: pickup.lat + 0.004, lng: pickup.lng + 0.004 };

  if (from === 'accepted') {
    // The fake rider sets off a short way down the order's own road and comes
    // back to the pickup, so it follows streets (a made-up starting point can be
    // a long detour away by road).
    const approach = !start && road.length > 1
      ? firstStretch(road, APPROACH_METRES).reverse()
      : [here, pickup];
    await drive(approach, APPROACH_MS);
    here = pickup;
    await advance('picked_up');
    await sleep(2000);
    from = 'picked_up';
  }
  if (from === 'picked_up') {
    await advance('on_the_way');
    from = 'on_the_way';
    here = route[0];
  }
  if (from === 'on_the_way') {
    // Resuming mid-trip: carry on from the closest point of the route, taking
    // the remaining share of the time (at least 10 s).
    let nearest = 0;
    const gap = (p: Point) => Math.hypot(p.lat - here.lat, p.lng - here.lng);
    route.forEach((p, i) => {
      if (gap(p) < gap(route[nearest])) nearest = i;
    });
    const rest = [here, ...route.slice(Math.min(nearest + 1, route.length - 1))];
    const share = (route.length - nearest) / route.length;
    await drive(rest, Math.max(10_000, TRAVEL_MS * Math.min(1, share)));
    await advance('delivered');
    await sleep(4000);
    from = 'delivered';
  }
  if (from === 'delivered') await advance('completed');
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  if (Deno.env.get('SIMULATOR_ENABLED') !== 'true') return json({ error: 'disabled' }, 403);

  try {
    const db = serviceClient();
    const user = await authedUser(req, db);
    if (!user) return json({ error: 'unauthorized' }, 401);

    const body = await req.json().catch(() => null);
    const orderId = body?.order_id;
    if (typeof orderId !== 'string' || !UUID_RE.test(orderId)) return json({ error: 'invalid_order_id' }, 400);

    const { data: order } = await db
      .from('orders')
      .select('id, customer_id, customer_amount, payment_status, status, request_id, provider_id, payment_method')
      .eq('id', orderId)
      .maybeSingle();
    if (!order || order.customer_id !== user.id) return json({ error: 'not_found' }, 404);
    if (order.status === 'cancelled') return json({ error: 'order_cancelled' }, 409);

    // Check the route BEFORE any dev payment: an order the simulator can't drive
    // must be left exactly as it was.
    const { data: request } = await db
      .from('requests')
      .select('pickup_lat, pickup_lng, delivery_lat, delivery_lng, preferred_provider_id')
      .eq('id', order.request_id)
      .single();
    if (
      request?.pickup_lat == null || request?.pickup_lng == null ||
      request?.delivery_lat == null || request?.delivery_lng == null
    ) {
      return json({ error: 'no_coordinates' }, 422);
    }
    const pickup = { lat: request.pickup_lat, lng: request.pickup_lng };
    const delivery = { lat: request.delivery_lat, lng: request.delivery_lng };

    // A cash order is paid on delivery, so it can start straight away.
    if (order.payment_method !== 'cash' && order.payment_status !== 'paid') {
      if (body?.mark_paid !== true || order.payment_status !== 'pending') {
        return json({ error: 'unpaid' }, 409);
      }
      await markPaidForDev(db, order.id, Number(order.customer_amount));
    }

    const { data: current } = await db
      .from('orders').select('status').eq('id', order.id).single();
    const status = current!.status as string;
    if (status === 'completed') return json({ status: 'done' });

    const riders: string[] = [];
    for (const rider of SIM_RIDERS) riders.push(await ensureRider(db, rider));
    let providerId = order.provider_id as string | null;
    let start: Point | null = null;

    if (status === 'pending') {
      const { data: match, error: matchError } = await db.rpc('match_provider', {
        p_order_id: order.id,
        p_skip: body?.preferred_busy === true ? request.preferred_provider_id : null,
      });
      if (matchError) throw matchError;
      // Dev only: with every fake rider tied up, still use one.
      providerId = (match as string | null) ??
        riders.find((id) => id !== request.preferred_provider_id) ?? riders[0];

      // Claiming the order happens here, before we reply, so two quick taps
      // can't start two riders: the second one finds it already accepted.
      const { data: result } = await db.rpc('advance_order', {
        p_order_id: order.id,
        p_status: 'accepted',
        p_provider_id: providerId,
      });
      if (result !== 'ok') return json({ status: 'already_running' });
    } else {
      const { data: loc } = await db
        .from('provider_locations')
        .select('lat, lng, updated_at')
        .eq('order_id', order.id)
        .eq('provider_id', providerId)
        .maybeSingle();
      if (loc && status !== 'delivered' && Date.now() - new Date(loc.updated_at).getTime() < 8000) {
        return json({ status: 'already_running' });
      }
      if (loc) start = { lat: loc.lat, lng: loc.lng };
    }

    const from = status === 'pending' ? 'accepted' : status;
    EdgeRuntime.waitUntil(
      play(db, order.id, providerId!, pickup, delivery, from, start).catch((e) =>
        console.error('simulation failed', order.id, e)
      ),
    );
    return json({ status: status === 'pending' ? 'started' : 'resumed' }, 202);
  } catch (e) {
    console.error('simulate-provider error', e);
    return json({ error: 'server_error' }, 500);
  }
});
