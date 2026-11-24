// Paystack -> us (charge.success). The source of truth for payment status.
//
// Set this function's URL as the webhook URL in the Paystack dashboard
// (Settings -> API Keys & Webhooks, Test mode). Paystack signs every call with
// HMAC-SHA512 of the raw body using the secret key; anything unsigned or
// wrongly signed is rejected before it touches the database.
import { hmacSha512Hex, paystackSecret, safeEqual, serviceClient } from '../_shared/common.ts';

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('method not allowed', { status: 405 });

  const raw = await req.text();
  const signature = req.headers.get('x-paystack-signature') ?? '';

  let expected: string;
  try {
    expected = await hmacSha512Hex(paystackSecret(), raw);
  } catch (e) {
    console.error('webhook misconfigured', e);
    return new Response('server error', { status: 500 });
  }
  if (!safeEqual(signature, expected)) return new Response('invalid signature', { status: 401 });

  let event: any;
  try {
    event = JSON.parse(raw);
  } catch (_) {
    return new Response('bad request', { status: 400 });
  }

  if (event?.event !== 'charge.success') return new Response('ignored', { status: 200 });

  const tx = event.data;
  if (typeof tx?.reference !== 'string' || typeof tx?.amount !== 'number') {
    return new Response('bad request', { status: 400 });
  }

  const { data: outcome, error } = await serviceClient().rpc('mark_payment_success', {
    p_reference: tx.reference,
    p_amount_cents: tx.amount,
    p_currency: tx.currency ?? '',
    p_transaction_id: String(tx.id ?? ''),
  });
  if (error) {
    console.error('webhook mark_payment_success failed', error);
    return new Response('server error', { status: 500 }); // Paystack retries
  }
  if (outcome !== 'paid' && outcome !== 'already_processed') {
    console.error('webhook needs review', outcome, tx.reference);
  }
  return new Response('ok', { status: 200 });
});
