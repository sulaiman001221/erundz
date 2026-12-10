-- Cash payments: the customer can pay the rider in cash instead of by card.
--
-- A cash order needs no payment before it starts, so it goes straight to the
-- riders. The money is collected on delivery and only then does the order
-- count as paid. A card order works exactly as before.

alter table public.requests
  add column payment_method text not null default 'card'
    check (payment_method in ('card', 'cash'));
-- Customers choose it when they ask; nothing can change it afterwards.
grant insert (payment_method) on public.requests to authenticated;

alter table public.orders
  add column payment_method text not null default 'card'
    check (payment_method in ('card', 'cash'));

-- "placed" is the first step of a cash order's timeline (a card order's is
-- "paid").
alter table public.order_events drop constraint order_events_status_check;
alter table public.order_events
  add constraint order_events_status_check check (status in
    ('placed', 'paid', 'accepted', 'picked_up', 'on_the_way', 'delivered', 'completed', 'cancelled'));

-- ------------------------------------------------- the order is created
create or replace function public.create_order_for_request() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  fee bigint := (new.budget_cents * 20 + 50) / 100;  -- 20%, rounded half up
  line text;
  metres integer;
  seconds integer;
  order_id uuid;
begin
  if new.quote_id is not null then
    select route_polyline, distance_m, duration_s into line, metres, seconds
      from public.quotes where id = new.quote_id;
  elsif new.rebooked_from is not null then
    select route_polyline, route_distance_m, route_duration_s into line, metres, seconds
      from public.orders where request_id = new.rebooked_from;
  end if;

  insert into public.orders
    (request_id, customer_id, total_amount, customer_amount, provider_amount,
     erundz_fee, route_polyline, route_distance_m, route_duration_s, payment_method)
  values
    (new.id, new.customer_id, new.budget_cents, new.budget_cents, new.budget_cents - fee,
     fee, line, metres, seconds, new.payment_method)
  returning id into order_id;

  if new.payment_method = 'cash' then
    insert into public.order_events (order_id, status) values (order_id, 'placed');
  end if;
  return new;
end $$;

-- ------------------------------------------------------------ advance_order
-- As before, except that a cash order doesn't have to be paid first, and its
-- cash is counted as received when it is delivered.
create or replace function public.advance_order(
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
  if ord.payment_method = 'card' and ord.payment_status <> 'paid' then return 'unpaid'; end if;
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
         completed_at = case when p_status = 'completed' then now() else completed_at end,
         payment_status = case
           when p_status = 'delivered' and ord.payment_method = 'cash' then 'paid'
           else payment_status end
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

-- ------------------------------------------------------------- rebooking
-- The same errand again, paid the way the customer picks (the old way if they
-- don't say).
drop function public.rebook_request(uuid);

create function public.rebook_request(p_request_id uuid, p_payment_method text default null)
returns public.requests
language plpgsql security definer set search_path = '' as $$
declare
  old public.requests;
  old_order public.orders;
  result public.requests;
  price bigint;
  method text;
begin
  select * into old from public.requests
   where id = p_request_id and customer_id = (select auth.uid())
     for update;  -- two quick taps queue up here
  if not found then
    raise exception 'Request not found' using errcode = 'P0002';
  end if;
  method := coalesce(p_payment_method, old.payment_method);
  if method not in ('card', 'cash') then
    raise exception 'Unknown payment method' using errcode = 'P0001';
  end if;
  select * into old_order from public.orders where request_id = old.id;
  if old_order.status not in ('delivered', 'completed', 'cancelled') then
    raise exception 'This errand is still in progress' using errcode = 'P0001';
  end if;
  price := public.price_for_rebooking(old.id);

  -- A rebooking of this one that hasn't started is reused, unless the price or
  -- the way of paying has changed since.
  select r.* into result
    from public.requests r join public.orders o on o.request_id = r.id
   where r.rebooked_from = old.id and r.status = 'pending' and r.budget_cents = price
     and r.payment_method = method
     and o.status = 'pending' and o.payment_status = 'pending'
   order by r.created_at desc limit 1;
  if found then return result; end if;

  insert into public.requests (
    customer_id, service_type, request_type,
    pickup_address, pickup_lat, pickup_lng,
    delivery_address, delivery_lat, delivery_lng,
    description, special_instructions, budget_cents,
    rebooked_from, preferred_provider_id, payment_method
  ) values (
    old.customer_id, old.service_type, old.request_type,
    old.pickup_address, old.pickup_lat, old.pickup_lng,
    old.delivery_address, old.delivery_lat, old.delivery_lng,
    old.description, old.special_instructions, price,
    old.id, coalesce(old_order.provider_id, old.preferred_provider_id), method
  ) returning * into result;
  return result;
end $$;

revoke all on function public.rebook_request(uuid, text) from public, anon;
grant execute on function public.rebook_request(uuid, text) to authenticated;
