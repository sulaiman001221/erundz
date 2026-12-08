-- Automatic pricing. The server prices every trip; the app can't set an amount.
--
--   price = base + km x (per_km + fuel per km), at least the minimum,
--           rounded up to a whole rand; special instructions add a fee.
--   fuel per km = fuel price x litres/100km / 100 x empty_km_factor
--
-- The order then splits it 80% rider / 20% Erundz as before. Change prices by
-- editing the single row of pricing_rules (Supabase Table Editor).

create table public.pricing_rules (
  id boolean primary key default true check (id),              -- one row only
  base_cents integer not null check (base_cents >= 0),
  per_km_cents integer not null check (per_km_cents >= 0),     -- excluding fuel
  fuel_cents_per_litre integer not null check (fuel_cents_per_litre >= 0),
  litres_per_100km numeric(4, 2) not null check (litres_per_100km >= 0),
  -- The rider also rides to the pickup and back from the drop-off.
  empty_km_factor numeric(3, 2) not null check (empty_km_factor >= 1),
  minimum_cents integer not null check (minimum_cents > 0),
  convenience_cents integer not null check (convenience_cents >= 0),
  max_km integer not null check (max_km > 0),
  updated_at timestamptz not null default now()
);
create trigger pricing_rules_updated_at before update on public.pricing_rules
  for each row execute function public.set_updated_at();

-- December 2026: inland 95 petrol R26.72/l, a 125-150cc delivery bike.
insert into public.pricing_rules
  (base_cents, per_km_cents, fuel_cents_per_litre, litres_per_100km,
   empty_km_factor, minimum_cents, convenience_cents, max_km)
values (2000, 575, 2672, 3.00, 1.60, 4000, 1500, 60);

alter table public.pricing_rules enable row level security;
revoke all on public.pricing_rules from anon, authenticated, public;

create function public.price_for_distance(p_distance_m integer) returns bigint
language sql stable security definer set search_path = '' as $$
  select greatest(
    p.minimum_cents,
    ceil((p.base_cents + p_distance_m / 1000.0 * (
            p.per_km_cents
            + p.fuel_cents_per_litre * p.litres_per_100km / 100 * p.empty_km_factor
          )) / 100) * 100
  )::bigint
  from public.pricing_rules p
$$;
revoke all on function public.price_for_distance(integer) from public, anon, authenticated;
grant execute on function public.price_for_distance(integer) to service_role;

-- ------------------------------------------------------------------ quotes
-- One priced trip, offered to one customer for half an hour. Written by the
-- `quote` function, which measures the road distance.
create table public.quotes (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.users (id) on delete cascade,
  pickup_lat numeric(10, 8) not null,
  pickup_lng numeric(11, 8) not null,
  delivery_lat numeric(10, 8) not null,
  delivery_lng numeric(11, 8) not null,
  distance_m integer not null check (distance_m >= 0),
  duration_s integer not null check (duration_s >= 0),
  route_polyline text check (route_polyline is null or length(route_polyline) <= 100000),
  price_cents bigint not null check (price_cents > 0),
  convenience_cents bigint not null check (convenience_cents >= 0),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '30 minutes'
);
create index quotes_customer_idx on public.quotes (customer_id, created_at desc);
alter table public.quotes enable row level security;
revoke all on public.quotes from anon, authenticated, public;

alter table public.requests
  add column quote_id uuid references public.quotes (id) on delete set null;

-- Customers name a quote, never an amount.
revoke insert (budget_cents) on public.requests from authenticated;
grant insert (quote_id) on public.requests to authenticated;

create function public.apply_quote() returns trigger
language plpgsql security definer set search_path = '' as $$
declare q public.quotes;
begin
  if new.quote_id is null then
    -- Rebookings (rebooked_from can't be set by customers) are priced by
    -- rebook_request; every other customer request needs a quote.
    if new.rebooked_from is null and current_setting('role', true) = 'authenticated' then
      raise exception 'A price quote is required' using errcode = 'P0001';
    end if;
    return new;
  end if;

  select * into q from public.quotes
   where id = new.quote_id and customer_id = new.customer_id and expires_at > now();
  if not found then
    raise exception 'That price has expired' using errcode = 'P0001';
  end if;
  if new.pickup_lat is null or new.delivery_lat is null
     or abs(q.pickup_lat - new.pickup_lat) > 0.00001
     or abs(q.pickup_lng - new.pickup_lng) > 0.00001
     or abs(q.delivery_lat - new.delivery_lat) > 0.00001
     or abs(q.delivery_lng - new.delivery_lng) > 0.00001 then
    raise exception 'That price is for a different trip' using errcode = 'P0001';
  end if;

  new.budget_cents := q.price_cents
    + case when btrim(coalesce(new.special_instructions, '')) <> '' then q.convenience_cents else 0 end;
  return new;
end $$;
revoke all on function public.apply_quote() from public, anon, authenticated;

create trigger requests_apply_quote before insert on public.requests
  for each row execute function public.apply_quote();

-- The order starts with the route that was priced, so it isn't looked up twice.
create or replace function public.create_order_for_request() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  fee bigint := (new.budget_cents * 20 + 50) / 100;  -- 20%, rounded half up
  line text;
  metres integer;
  seconds integer;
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
     erundz_fee, route_polyline, route_distance_m, route_duration_s)
  values
    (new.id, new.customer_id, new.budget_cents, new.budget_cents, new.budget_cents - fee,
     fee, line, metres, seconds);
  return new;
end $$;

-- ------------------------------------------------------------ rebook price
-- Today's price for a trip already made; the old price if its distance was
-- never measured.
create function public.price_for_rebooking(p_request_id uuid) returns bigint
language sql stable security definer set search_path = '' as $$
  select case
    when o.route_distance_m is null then r.budget_cents
    else public.price_for_distance(o.route_distance_m)
         + case when btrim(coalesce(r.special_instructions, '')) <> ''
                then (select convenience_cents from public.pricing_rules) else 0 end
  end
  from public.requests r join public.orders o on o.request_id = r.id
  where r.id = p_request_id
$$;
revoke all on function public.price_for_rebooking(uuid) from public, anon, authenticated;

-- What the app shows before the customer confirms a rebooking.
create function public.rebook_price(p_request_id uuid) returns bigint
language sql stable security definer set search_path = '' as $$
  select public.price_for_rebooking(id) from public.requests
   where id = p_request_id and customer_id = (select auth.uid())
$$;
revoke all on function public.rebook_price(uuid) from public, anon;
grant execute on function public.rebook_price(uuid) to authenticated;

create or replace function public.rebook_request(p_request_id uuid) returns public.requests
language plpgsql security definer set search_path = '' as $$
declare
  old public.requests;
  old_order public.orders;
  result public.requests;
  price bigint;
begin
  select * into old from public.requests
   where id = p_request_id and customer_id = (select auth.uid())
     for update;  -- two quick taps queue up here
  if not found then
    raise exception 'Request not found' using errcode = 'P0002';
  end if;
  select * into old_order from public.orders where request_id = old.id;
  if old_order.status not in ('delivered', 'completed', 'cancelled') then
    raise exception 'This errand is still in progress' using errcode = 'P0001';
  end if;
  price := public.price_for_rebooking(old.id);

  -- A rebooking of this one that was never paid is reused, unless the price
  -- has changed since.
  select r.* into result
    from public.requests r join public.orders o on o.request_id = r.id
   where r.rebooked_from = old.id and r.status = 'pending' and r.budget_cents = price
     and o.status = 'pending' and o.payment_status = 'pending'
   order by r.created_at desc limit 1;
  if found then return result; end if;

  insert into public.requests (
    customer_id, service_type, request_type,
    pickup_address, pickup_lat, pickup_lng,
    delivery_address, delivery_lat, delivery_lng,
    description, special_instructions, budget_cents,
    rebooked_from, preferred_provider_id
  ) values (
    old.customer_id, old.service_type, old.request_type,
    old.pickup_address, old.pickup_lat, old.pickup_lng,
    old.delivery_address, old.delivery_lat, old.delivery_lng,
    old.description, old.special_instructions, price,
    old.id, coalesce(old_order.provider_id, old.preferred_provider_id)
  ) returning * into result;
  return result;
end $$;
