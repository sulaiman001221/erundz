-- Stage 4: live order tracking.
--
-- Order flow:  paid -> accepted -> picked_up -> on_the_way -> delivered -> completed
-- "paid" is a payment state, not an orders.status: an order sits at status
-- 'pending' until a provider accepts it, and gets a 'paid' event the moment the
-- payment is verified. Every step is recorded in order_events for the timeline.

-- ------------------------------------------------------- order status flow
alter table public.orders drop constraint orders_status_check;
update public.orders set status = 'picked_up' where status = 'in_progress';
alter table public.orders
  add constraint orders_status_check check (status in
    ('pending', 'accepted', 'picked_up', 'on_the_way', 'delivered', 'completed', 'cancelled'));

-- ------------------------------------------------------------ order_events
create table public.order_events (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  status text not null check (status in
    ('paid', 'accepted', 'picked_up', 'on_the_way', 'delivered', 'completed', 'cancelled')),
  created_at timestamptz not null default now(),
  unique (order_id, status)   -- each step happens once, so replays are harmless
);
create index order_events_order_idx on public.order_events (order_id, created_at);

alter table public.order_events enable row level security;
revoke all on public.order_events from anon, authenticated, public;
grant select on public.order_events to authenticated;
create policy order_events_select_party on public.order_events for select to authenticated
  using (exists (select 1 from public.orders o
                 where o.id = order_events.order_id
                   and (select auth.uid()) in (o.customer_id, o.provider_id)));

-- Orders that already exist get their history.
insert into public.order_events (order_id, status, created_at)
select id, 'paid', updated_at from public.orders where payment_status in ('paid', 'refund_due')
on conflict do nothing;
insert into public.order_events (order_id, status, created_at)
select id, 'cancelled', updated_at from public.orders where status = 'cancelled'
on conflict do nothing;

-- ------------------------------------------------------- provider_locations
-- The provider's latest position, one row per provider per order. Only the
-- server writes it (the provider app in a later stage, the simulator for now).
create table public.provider_locations (
  order_id uuid not null references public.orders (id) on delete cascade,
  provider_id uuid not null references public.users (id),
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  heading real check (heading is null or (heading >= 0 and heading < 360)),
  updated_at timestamptz not null default now(),
  primary key (order_id, provider_id)
);

create trigger provider_locations_updated_at before update on public.provider_locations
  for each row execute function public.set_updated_at();

alter table public.provider_locations enable row level security;
revoke all on public.provider_locations from anon, authenticated, public;
grant select on public.provider_locations to authenticated;
-- A customer sees the position for their OWN orders only; a provider sees
-- their own. Nobody writes through the API.
create policy provider_locations_select on public.provider_locations for select to authenticated
  using (
    provider_id = (select auth.uid())
    or exists (select 1 from public.orders o
               where o.id = provider_locations.order_id
                 and o.customer_id = (select auth.uid()))
  );

-- ---------------------------------------------------------------- realtime
-- orders and requests are already published; add the two new tables.
alter publication supabase_realtime add table public.provider_locations, public.order_events;

-- ------------------------------------------------------------ advance_order
-- The one way an order moves forward. Strictly in sequence, only once paid,
-- never after a cancellation, and idempotent (asking for the status it already
-- has is a no-op), so a retried call can't skip or repeat a step. The provider
-- app and the simulator both go through here; customers can't call it.
create function public.advance_order(
  p_order_id uuid, p_status text, p_provider_id uuid default null
) returns text
language plpgsql security definer set search_path = '' as $$
declare
  ord public.orders;
  expected text;
begin
  select * into ord from public.orders where id = p_order_id for update;
  if not found then return 'not_found'; end if;
  if ord.status = 'cancelled' then return 'cancelled'; end if;
  if ord.payment_status <> 'paid' then return 'unpaid'; end if;
  if ord.status = p_status then return 'unchanged'; end if;

  expected := case ord.status
    when 'pending' then 'accepted'
    when 'accepted' then 'picked_up'
    when 'picked_up' then 'on_the_way'
    when 'on_the_way' then 'delivered'
    when 'delivered' then 'completed'
  end;
  if expected is distinct from p_status then return 'invalid_transition'; end if;

  if p_status = 'accepted' then
    if p_provider_id is null or p_provider_id = ord.customer_id
       or not exists (select 1 from public.users where id = p_provider_id and role = 'provider') then
      return 'provider_required';
    end if;
    update public.orders set provider_id = p_provider_id where id = ord.id;
  end if;

  update public.orders
     set status = p_status,
         completed_at = case when p_status = 'completed' then now() else completed_at end
   where id = ord.id;

  update public.requests
     set status = case p_status
                    when 'accepted' then 'accepted'
                    when 'completed' then 'completed'
                    else 'in_progress'
                  end,
         completed_at = case when p_status = 'completed' then now() else completed_at end
   where id = ord.request_id;

  insert into public.order_events (order_id, status) values (ord.id, p_status);
  return 'ok';
end $$;

revoke all on function public.advance_order(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.advance_order(uuid, text, uuid) to service_role;

-- ------------------------------------- payment + cancel now write the timeline
create or replace function public.mark_payment_success(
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
    insert into public.order_events (order_id, status) values (ord.id, 'paid')
      on conflict do nothing;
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
  insert into public.order_events (order_id, status)
    select id, 'cancelled' from public.orders where request_id = p_request_id
    on conflict do nothing;
  return result;
end $$;
