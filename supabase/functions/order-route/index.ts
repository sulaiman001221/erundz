// POST { order_id } -> { polyline: string | null }
//
// The road route for one of the caller's own orders. Worked out once, then
// served from the order, so reopening a screen costs nothing.
import {
  authedUser,
  corsHeaders,
  json,
  serviceClient,
  UUID_RE,
} from '../_shared/common.ts';
import { ensureOrderRoute } from '../_shared/routes.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);

  try {
    const db = serviceClient();
    const user = await authedUser(req, db);
    if (!user) return json({ error: 'unauthorized' }, 401);

    const body = await req.json().catch(() => null);
    const orderId = body?.order_id;
    if (typeof orderId !== 'string' || !UUID_RE.test(orderId)) return json({ error: 'invalid_order_id' }, 400);

    const { data: order } = await db
      .from('orders')
      .select('id, customer_id, request_id')
      .eq('id', orderId)
      .maybeSingle();
    if (!order || order.customer_id !== user.id) return json({ error: 'not_found' }, 404);

    const { data: r } = await db
      .from('requests')
      .select('pickup_lat, pickup_lng, delivery_lat, delivery_lng')
      .eq('id', order.request_id)
      .single();
    if (r?.pickup_lat == null || r?.pickup_lng == null || r?.delivery_lat == null || r?.delivery_lng == null) {
      return json({ polyline: null });
    }

    const polyline = await ensureOrderRoute(
      db,
      order.id,
      { lat: r.pickup_lat, lng: r.pickup_lng },
      { lat: r.delivery_lat, lng: r.delivery_lng },
    );
    return json({ polyline });
  } catch (e) {
    console.error('order-route error', e);
    return json({ error: 'server_error' }, 500);
  }
});
