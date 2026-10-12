-- Erundz Stage 2 schema. Auth = Supabase phone OTP, so public.users.id is the
-- auth.users id and RLS keys off auth.uid().

-- ---------------------------------------------------------------- helpers
create function public.set_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- ------------------------------------------------------------------ users
create table public.users (
  id uuid primary key references auth.users (id) on delete cascade,
  phone_number text unique not null,
  email text,
  first_name text,
  last_name text,
  profile_picture_url text,
  role text not null default 'customer'
    check (role in ('customer', 'provider', 'admin')),
  is_verified boolean not null default false,
  kyc_status text not null default 'pending'
    check (kyc_status in ('pending', 'verified', 'rejected')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint users_name_len check (
    coalesce(length(first_name), 0) <= 80 and coalesce(length(last_name), 0) <= 80
  ),
  constraint users_email_len check (coalesce(length(email), 0) <= 254)
);

create trigger users_updated_at before update on public.users
  for each row execute function public.set_updated_at();

-- Every new auth user (phone OTP sign-in) gets a profile row.
create function public.handle_new_auth_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.phone is not null and new.phone <> '' then
    insert into public.users (id, phone_number)
    values (new.id, '+' || new.phone)
    on conflict (id) do nothing;
  end if;
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_auth_user();

-- --------------------------------------------------------------- requests
create table public.requests (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null default auth.uid() references public.users (id),
  service_type text not null check (service_type in
    ('instant_courier', 'personal_convenience', 'personal_shop', 'custom')),
  request_type text not null check (request_type in
    ('send', 'receive', 'shop', 'custom')),

  pickup_address text not null check (length(btrim(pickup_address)) between 1 and 300),
  pickup_lat numeric(10, 8),
  pickup_lng numeric(11, 8),
  delivery_address text not null check (length(btrim(delivery_address)) between 1 and 300),
  delivery_lat numeric(10, 8),
  delivery_lng numeric(11, 8),

  description text not null check (length(btrim(description)) between 1 and 1000),
  special_instructions text check (length(special_instructions) <= 1000),
  budget numeric(10, 2) not null check (budget > 0),

  status text not null default 'pending' check (status in
    ('pending', 'accepted', 'in_progress', 'completed', 'cancelled')),
  provider_id uuid references public.users (id),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz,
  constraint requests_provider_not_customer check (provider_id is distinct from customer_id)
);

create index requests_customer_created_idx on public.requests (customer_id, created_at desc);
create index requests_provider_idx on public.requests (provider_id) where provider_id is not null;
create index requests_status_idx on public.requests (status);

create trigger requests_updated_at before update on public.requests
  for each row execute function public.set_updated_at();

-- ----------------------------------------------------------------- orders
-- Created server-side when a provider accepts a request (Stage 4). Clients
-- can only read them.
create table public.orders (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique references public.requests (id),
  customer_id uuid not null references public.users (id),
  provider_id uuid not null references public.users (id),

  total_amount numeric(10, 2) not null check (total_amount >= 0),
  customer_amount numeric(10, 2) not null check (customer_amount >= 0),
  provider_amount numeric(10, 2) not null check (provider_amount >= 0),
  erundz_fee numeric(10, 2) not null check (erundz_fee >= 0),
  payment_status text not null default 'pending'
    check (payment_status in ('pending', 'paid', 'refunded')),

  status text not null default 'accepted'
    check (status in ('accepted', 'in_progress', 'completed', 'cancelled')),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz,
  constraint orders_split_adds_up check (provider_amount + erundz_fee = customer_amount),
  constraint orders_parties_differ check (provider_id <> customer_id)
);

create index orders_customer_created_idx on public.orders (customer_id, created_at desc);
create index orders_provider_idx on public.orders (provider_id);

create trigger orders_updated_at before update on public.orders
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------- reviews
create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id),
  reviewer_id uuid not null default auth.uid() references public.users (id),
  rating integer not null check (rating between 1 and 5),
  comment text check (length(comment) <= 1000),
  created_at timestamptz not null default now(),
  unique (order_id, reviewer_id)
);

-- ------------------------------------------------------------- shop_items
create table public.shop_items (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.requests (id) on delete cascade,
  item_name text not null check (length(btrim(item_name)) between 1 and 200),
  store_name text check (length(store_name) <= 200),
  quantity integer not null default 1 check (quantity >= 1),
  price numeric(10, 2) check (price >= 0),
  photo_url text,
  status text not null default 'pending'
    check (status in ('pending', 'found', 'purchased', 'delivered')),
  created_at timestamptz not null default now()
);

create index shop_items_request_idx on public.shop_items (request_id);

-- -------------------------------------------------------------------- RLS
alter table public.users enable row level security;
alter table public.requests enable row level security;
alter table public.orders enable row level security;
alter table public.reviews enable row level security;
alter table public.shop_items enable row level security;

-- Nothing is exposed by default; grant only what the app needs.
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke all on sequences from anon, authenticated;
alter default privileges in schema public revoke execute on functions from anon, authenticated, public;

revoke all on public.users, public.requests, public.orders, public.reviews, public.shop_items
  from anon, authenticated, public;
revoke all on function public.set_updated_at(), public.handle_new_auth_user()
  from anon, authenticated, public;

-- users: read own row; edit only harmless profile columns (never role / kyc / verified).
grant select on public.users to authenticated;
grant update (first_name, last_name, email, profile_picture_url) on public.users to authenticated;
create policy users_select_own on public.users for select to authenticated
  using (id = (select auth.uid()));
create policy users_update_own on public.users for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- requests: customer creates + reads own; assigned provider reads. No client
-- UPDATE/DELETE: cancelling goes through cancel_request().
grant select on public.requests to authenticated;
grant insert (customer_id, service_type, request_type, pickup_address, pickup_lat,
  pickup_lng, delivery_address, delivery_lat, delivery_lng, description,
  special_instructions, budget) on public.requests to authenticated;
create policy requests_select_party on public.requests for select to authenticated
  using (customer_id = (select auth.uid()) or provider_id = (select auth.uid()));
create policy requests_insert_own on public.requests for insert to authenticated
  with check (customer_id = (select auth.uid()) and status = 'pending' and provider_id is null);

-- orders: read-only for the two parties.
grant select on public.orders to authenticated;
create policy orders_select_party on public.orders for select to authenticated
  using (customer_id = (select auth.uid()) or provider_id = (select auth.uid()));

-- reviews: only a party to a completed order, once each.
grant select on public.reviews to authenticated;
grant insert (order_id, reviewer_id, rating, comment) on public.reviews to authenticated;
create policy reviews_select_party on public.reviews for select to authenticated
  using (
    reviewer_id = (select auth.uid())
    or exists (select 1 from public.orders o where o.id = reviews.order_id
               and (select auth.uid()) in (o.customer_id, o.provider_id))
  );
create policy reviews_insert_party on public.reviews for insert to authenticated
  with check (
    reviewer_id = (select auth.uid())
    and exists (select 1 from public.orders o where o.id = order_id
                and o.status = 'completed'
                and (select auth.uid()) in (o.customer_id, o.provider_id))
  );

-- shop_items: the customer lists items on their own pending request.
grant select on public.shop_items to authenticated;
grant insert (request_id, item_name, store_name, quantity) on public.shop_items to authenticated;
create policy shop_items_select_party on public.shop_items for select to authenticated
  using (exists (select 1 from public.requests r where r.id = shop_items.request_id
                 and (select auth.uid()) in (r.customer_id, r.provider_id)));
create policy shop_items_insert_own on public.shop_items for insert to authenticated
  with check (exists (select 1 from public.requests r where r.id = request_id
                      and r.customer_id = (select auth.uid()) and r.status = 'pending'));

-- --------------------------------------------------------------- functions
create function public.cancel_request(p_request_id uuid) returns public.requests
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
  return result;
end $$;
revoke all on function public.cancel_request(uuid) from public, anon;
grant execute on function public.cancel_request(uuid) to authenticated;

-- --------------------------------------------------------------- realtime
alter publication supabase_realtime add table public.requests, public.orders;
