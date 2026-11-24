-- Stage 3: money in cents, an order created with every request, payments.

-- ------------------------------------------------------- requests: cents
alter table public.requests add column budget_cents bigint;
update public.requests set budget_cents = round(budget * 100)::bigint;
alter table public.requests
  alter column budget_cents set not null,
  add constraint requests_budget_cents_check
    check (budget_cents > 0 and budget_cents <= 10000000);  -- up to R100,000
alter table public.requests drop column budget;              -- also drops its grant
grant insert (budget_cents) on public.requests to authenticated;

-- Coordinates come from Places: both set or both null, and on the globe.
alter table public.requests
  add constraint requests_pickup_coords_check check (
    (pickup_lat is null) = (pickup_lng is null)
    and (pickup_lat is null or (pickup_lat between -90 and 90 and pickup_lng between -180 and 180))),
  add constraint requests_delivery_coords_check check (
    (delivery_lat is null) = (delivery_lng is null)
    and (delivery_lat is null or (delivery_lat between -90 and 90 and delivery_lng between -180 and 180)));

-- --------------------------------------------------------- orders: cents
alter table public.orders
  drop constraint orders_split_adds_up,
  drop constraint orders_total_amount_check,
  drop constraint orders_customer_amount_check,
  drop constraint orders_provider_amount_check,
  drop constraint orders_erundz_fee_check;

alter table public.orders
  alter column total_amount type bigint using round(total_amount * 100)::bigint,
  alter column customer_amount type bigint using round(customer_amount * 100)::bigint,
  alter column provider_amount type bigint using round(provider_amount * 100)::bigint,
  alter column erundz_fee type bigint using round(erundz_fee * 100)::bigint;

alter table public.orders
  add constraint orders_amounts_nonneg check (
    total_amount >= 0 and customer_amount >= 0 and provider_amount >= 0 and erundz_fee >= 0),
  add constraint orders_split_adds_up check (provider_amount + erundz_fee = customer_amount);

-- An order now exists from the moment the customer asks (so it can be paid);
-- the provider is assigned later, when someone accepts.
alter table public.orders alter column provider_id drop not null;
alter table public.orders drop constraint orders_parties_differ;
alter table public.orders
  add constraint orders_parties_differ check (provider_id is null or provider_id <> customer_id);

alter table public.orders drop constraint orders_status_check;
alter table public.orders
  add constraint orders_status_check
    check (status in ('pending', 'accepted', 'in_progress', 'completed', 'cancelled'));
alter table public.orders alter column status set default 'pending';

-- refund_due: money was taken but the request was cancelled; needs a refund.
alter table public.orders drop constraint orders_payment_status_check;
alter table public.orders
  add constraint orders_payment_status_check
    check (payment_status in ('pending', 'paid', 'refund_due', 'refunded'));

-- --------------------------------------- order is created with the request
-- 80% provider / 20% Erundz, computed here so the client can never set it.
create function public.create_order_for_request() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  fee bigint := (new.budget_cents * 20 + 50) / 100;  -- 20%, rounded half up
begin
  insert into public.orders
    (request_id, customer_id, total_amount, customer_amount, provider_amount, erundz_fee)
  values
    (new.id, new.customer_id, new.budget_cents, new.budget_cents, new.budget_cents - fee, fee);
  return new;
end $$;

create trigger requests_create_order after insert on public.requests
  for each row execute function public.create_order_for_request();
revoke all on function public.create_order_for_request() from public, anon, authenticated;

-- Orders for requests made before this migration.
insert into public.orders
  (request_id, customer_id, status, total_amount, customer_amount, provider_amount, erundz_fee)
select r.id, r.customer_id,
       case when r.status = 'cancelled' then 'cancelled' else 'pending' end,
       r.budget_cents, r.budget_cents,
       r.budget_cents - ((r.budget_cents * 20 + 50) / 100),
       (r.budget_cents * 20 + 50) / 100
from public.requests r
where not exists (select 1 from public.orders o where o.request_id = r.id);

-- Cancelling also cancels the order; a paid order is flagged for a refund.
create or replace function public.cancel_request(p_request_id uuid) returns public.requests
language plpgsql security definer set search_path = '' as $$
declare result public.requests;
begin
  update public.requests
     set status = 'cancelled'
   where id = p_request_id
     and customer_id = (select auth.uid())
     and status = 'pending'
  returning * into result;
  if result.id is null then
    raise exception 'Request not found or can no longer be cancelled'
      using errcode = 'P0002';
  end if;
  update public.orders
     set status = 'cancelled',
         payment_status = case when payment_status = 'paid' then 'refund_due' else payment_status end
   where request_id = p_request_id;
  return result;
end $$;

-- --------------------------------------------------------------- payments
-- One row per Paystack checkout attempt. Written only by Edge Functions
-- (service role); customers can read their own.
create table public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id),
  reference text not null unique,
  amount_cents bigint not null check (amount_cents > 0),
  currency text not null default 'ZAR' check (currency = 'ZAR'),
  status text not null default 'initialized'
    check (status in ('initialized', 'success', 'failed')),
  paystack_transaction_id text,
  created_at timestamptz not null default now(),
  paid_at timestamptz
);
create index payments_order_idx on public.payments (order_id, created_at desc);

alter table public.payments enable row level security;
revoke all on public.payments from anon, authenticated, public;
grant select on public.payments to authenticated;
create policy payments_select_own on public.payments for select to authenticated
  using (exists (select 1 from public.orders o
                 where o.id = payments.order_id and o.customer_id = (select auth.uid())));

-- Called by the verify-payment and paystack-webhook functions once Paystack
-- has confirmed a charge. The amount is checked against what the DATABASE says
-- the order costs, never against anything the app sent. Idempotent.
create function public.mark_payment_success(
  p_reference text, p_amount_cents bigint, p_currency text, p_transaction_id text
) returns text
language plpgsql security definer set search_path = '' as $$
declare
  pay public.payments;
  ord public.orders;
begin
  select * into pay from public.payments where reference = p_reference for update;
  if not found then return 'unknown_reference'; end if;
  select * into ord from public.orders where id = pay.order_id for update;

  if pay.status = 'success' then return 'already_processed'; end if;

  if p_amount_cents <> pay.amount_cents
     or p_amount_cents <> ord.customer_amount
     or upper(p_currency) <> pay.currency then
    return 'amount_mismatch';
  end if;

  update public.payments
     set status = 'success', paid_at = now(), paystack_transaction_id = p_transaction_id
   where id = pay.id;

  if ord.payment_status = 'pending' and ord.status <> 'cancelled' then
    update public.orders set payment_status = 'paid' where id = ord.id;
    return 'paid';
  end if;

  if ord.payment_status = 'pending' then
    -- Cancelled before the money landed: it has to go back.
    update public.orders set payment_status = 'refund_due' where id = ord.id;
    return 'refund_due';
  end if;

  -- The order was already paid (or flagged): this is a second charge. The
  -- order stays as it is; both rows are in payments for a manual refund.
  return 'duplicate_payment';
end $$;

revoke all on function public.mark_payment_success(text, bigint, text, text)
  from public, anon, authenticated;
grant execute on function public.mark_payment_success(text, bigint, text, text) to service_role;
