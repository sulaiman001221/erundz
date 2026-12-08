// POST { pickup: {lat, lng}, delivery: {lat, lng} }
//   -> { quote_id, price_cents, convenience_cents, distance_m, duration_s }
//
// Prices a trip for the signed-in customer from the road distance, using the
// rules in `pricing_rules`. The app sends the quote id with its request and the
// database takes the price from the quote, never from the app.
import {
  authedUser,
  corsHeaders,
  json,
  serviceClient,
} from '../_shared/common.ts';
import { computeRoute, type LatLng } from '../_shared/routes.ts';

/** Each lookup costs us a Google call, so one customer can't make endless ones. */
const PER_HOUR = 40;

function point(value: unknown): LatLng | null {
  const p = value as { lat?: unknown; lng?: unknown } | null;
  if (typeof p?.lat !== 'number' || typeof p?.lng !== 'number') return null;
  if (!(Math.abs(p.lat) <= 90 && Math.abs(p.lng) <= 180)) return null;
  // To about a metre, matching what is stored and compared.
  return { lat: Math.round(p.lat * 1e6) / 1e6, lng: Math.round(p.lng * 1e6) / 1e6 };
}

/** If Google can't be asked: the straight line plus the usual detour. */
function estimate(a: LatLng, b: LatLng) {
  const rad = (d: number) => (d * Math.PI) / 180;
  const h = Math.sin(rad(b.lat - a.lat) / 2) ** 2 +
    Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(rad(b.lng - a.lng) / 2) ** 2;
  const metres = Math.round(2 * 6_371_000 * Math.asin(Math.sqrt(h)) * 1.4);
  return { polyline: null, distanceM: metres, durationS: Math.round(metres / 7) };
}

const reply = (q: Record<string, unknown>) =>
  json({
    quote_id: q.id,
    price_cents: q.price_cents,
    convenience_cents: q.convenience_cents,
    distance_m: q.distance_m,
    duration_s: q.duration_s,
  });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);

  try {
    const db = serviceClient();
    const user = await authedUser(req, db);
    if (!user) return json({ error: 'unauthorized' }, 401);

    const body = await req.json().catch(() => null);
    const pickup = point(body?.pickup);
    const delivery = point(body?.delivery);
    if (!pickup || !delivery) return json({ error: 'invalid_trip' }, 400);

    const { data: rules, error: rulesError } = await db
      .from('pricing_rules').select('convenience_cents, max_km, updated_at').single();
    if (rulesError) throw rulesError;

    // The same trip asked again shortly after gets the same quote, unless the
    // prices have been changed since.
    const soon = new Date(Date.now() + 10 * 60_000).toISOString();
    const { data: same } = await db
      .from('quotes')
      .select('id, price_cents, convenience_cents, distance_m, duration_s')
      .eq('customer_id', user.id)
      .eq('pickup_lat', pickup.lat).eq('pickup_lng', pickup.lng)
      .eq('delivery_lat', delivery.lat).eq('delivery_lng', delivery.lng)
      .gt('expires_at', soon)
      .gt('created_at', rules.updated_at)
      .order('created_at', { ascending: false })
      .limit(1);
    if (same?.length) return reply(same[0]);

    const { count } = await db
      .from('quotes')
      .select('id', { count: 'exact', head: true })
      .eq('customer_id', user.id)
      .gt('created_at', new Date(Date.now() - 3_600_000).toISOString());
    if ((count ?? 0) >= PER_HOUR) return json({ error: 'too_many' }, 429);

    const route = (await computeRoute(pickup, delivery)) ?? estimate(pickup, delivery);
    if (route.distanceM > rules.max_km * 1000) {
      return json({ error: 'too_far', max_km: rules.max_km }, 422);
    }

    const { data: price, error: priceError } = await db.rpc('price_for_distance', {
      p_distance_m: route.distanceM,
    });
    if (priceError) throw priceError;

    const { data: quote, error } = await db
      .from('quotes')
      .insert({
        customer_id: user.id,
        pickup_lat: pickup.lat,
        pickup_lng: pickup.lng,
        delivery_lat: delivery.lat,
        delivery_lng: delivery.lng,
        distance_m: route.distanceM,
        duration_s: route.durationS,
        route_polyline: route.polyline,
        price_cents: price,
        convenience_cents: rules.convenience_cents,
      })
      .select('id, price_cents, convenience_cents, distance_m, duration_s')
      .single();
    if (error) throw error;
    return reply(quote);
  } catch (e) {
    console.error('quote error', e);
    return json({ error: 'server_error' }, 500);
  }
});
