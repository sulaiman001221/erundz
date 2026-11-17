// POST { reference } -> { status: 'paid' | 'unpaid' | 'failed' }
//
// Asks Paystack whether the charge really succeeded, then lets the database
// mark the order paid (it re-checks the amount against the order). The
// paystack-webhook function does the same, so whichever arrives first wins and
// the other is a no-op.
import { authedUser, corsHeaders, json, paystack, serviceClient } from '../_shared/common.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);

  try {
    const db = serviceClient();
    const user = await authedUser(req, db);
    if (!user) return json({ error: 'unauthorized' }, 401);

    const body = await req.json().catch(() => null);
    const reference = body?.reference;
    if (typeof reference !== 'string' || !/^ERZ-[A-Za-z0-9-]{6,60}$/.test(reference)) {
      return json({ error: 'invalid_reference' }, 400);
    }

    const { data: payment } = await db
      .from('payments')
      .select('reference, status, order_id, orders!inner(customer_id)')
      .eq('reference', reference)
      .maybeSingle();
    // @ts-ignore joined row shape
    if (!payment || payment.orders?.customer_id !== user.id) return json({ error: 'not_found' }, 404);

    if (payment.status === 'success') return json({ status: 'paid' });

    const res = await paystack(`/transaction/verify/${encodeURIComponent(reference)}`);
    if (!res.ok) {
      console.error('paystack verify failed', res.status, res.body?.message);
      return json({ error: 'paystack_error' }, 502);
    }

    const tx = res.body.data;
    if (tx.status !== 'success') {
      // abandoned / failed / ongoing: nothing is charged, order stays unpaid
      return json({ status: tx.status === 'failed' ? 'failed' : 'unpaid', paystack_status: tx.status });
    }

    const { data: outcome, error } = await db.rpc('mark_payment_success', {
      p_reference: reference,
      p_amount_cents: tx.amount,
      p_currency: tx.currency,
      p_transaction_id: String(tx.id),
    });
    if (error) throw error;

    if (outcome === 'paid' || outcome === 'already_processed') return json({ status: 'paid' });
    // refund_due / duplicate_payment / amount_mismatch need a human, not the customer
    console.error('verify-payment unexpected outcome', outcome, reference);
    return json({ status: 'review', outcome });
  } catch (e) {
    console.error('verify-payment error', e);
    return json({ error: 'server_error' }, 500);
  }
});
