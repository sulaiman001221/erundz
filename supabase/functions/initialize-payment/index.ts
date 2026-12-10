// POST { order_id } -> { authorization_url, reference }
//
// The amount is read from the database. Nothing the app sends can change it.
import {
  authedUser,
  corsHeaders,
  json,
  paystack,
  serviceClient,
  UUID_RE,
} from '../_shared/common.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);

  try {
    const db = serviceClient();
    const user = await authedUser(req, db);
    if (!user) return json({ error: 'unauthorized' }, 401);

    const body = await req.json().catch(() => null);
    const orderId = body?.order_id;
    if (typeof orderId !== 'string' || !UUID_RE.test(orderId)) {
      return json({ error: 'invalid_order_id' }, 400);
    }

    const { data: order, error: orderError } = await db
      .from('orders')
      .select('id, customer_id, customer_amount, payment_status, status, payment_method')
      .eq('id', orderId)
      .maybeSingle();
    if (orderError) throw orderError;
    // Same answer for "doesn't exist" and "not yours": don't leak which.
    if (!order || order.customer_id !== user.id) return json({ error: 'not_found' }, 404);
    if (order.status === 'cancelled') return json({ error: 'order_cancelled' }, 409);
    if (order.payment_method === 'cash') return json({ error: 'cash_order' }, 409);
    if (order.payment_status !== 'pending') return json({ error: 'already_paid' }, 409);

    const { data: profile } = await db
      .from('users')
      .select('email')
      .eq('id', user.id)
      .maybeSingle();
    // Paystack needs an email. Phone sign-ups have an EMPTY one (not a missing
    // one), so fall back on blank too. The stand-in is a reserved example.org
    // address (RFC 2606: it can never reach a real inbox).
    const email = profile?.email?.trim() || user.email?.trim() ||
      `customer-${user.id.slice(0, 8)}@example.org`;

    const reference = `ERZ-${orderId.replaceAll('-', '').slice(0, 12)}-${Date.now().toString(36)}`;
    const amount = Number(order.customer_amount); // cents

    // Record the attempt first so a fast webhook can never beat it.
    const { error: insertError } = await db.from('payments').insert({
      order_id: order.id,
      reference,
      amount_cents: amount,
      currency: 'ZAR',
    });
    if (insertError) throw insertError;

    const callback = `${Deno.env.get('SUPABASE_URL')}/functions/v1/verify-payment`;
    const res = await paystack('/transaction/initialize', {
      method: 'POST',
      body: {
        email,
        amount,
        currency: 'ZAR',
        reference,
        callback_url: callback,
        metadata: { order_id: order.id, cancel_action: `${callback}?cancelled=1` },
      },
    });

    if (!res.ok) {
      await db.from('payments').update({ status: 'failed' }).eq('reference', reference);
      console.error('paystack initialize failed', res.status, res.body?.message);
      return json({ error: 'paystack_error', message: res.body?.message ?? 'Payment provider error' }, 502);
    }

    return json({
      authorization_url: res.body.data.authorization_url,
      reference,
      callback_url: callback,
    });
  } catch (e) {
    console.error('initialize-payment error', e);
    return json({ error: 'server_error' }, 500);
  }
});
