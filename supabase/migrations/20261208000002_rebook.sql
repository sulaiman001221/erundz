-- Rebooking: the same errand again, asking the same rider first.

alter table public.requests
  add column rebooked_from uuid references public.requests (id) on delete set null,
  add column preferred_provider_id uuid references public.users (id);
-- Customers' insert rights are per column, so neither can be set from the app:
-- only rebook_request() writes them.

-- ---------------------------------------------------------- rebook_request
-- Copies one of the caller's finished or cancelled requests: same places, item,
-- instructions and price. The order is created by the usual trigger.
create function public.rebook_request(p_request_id uuid) returns public.requests
language plpgsql security definer set search_path = '' as $$
declare
  old public.requests;
  old_order public.orders;
  result public.requests;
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

  -- A rebooking of this one that was never paid is reused, not duplicated.
  select r.* into result
    from public.requests r join public.orders o on o.request_id = r.id
   where r.rebooked_from = old.id and r.status = 'pending'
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
    old.description, old.special_instructions, old.budget_cents,
    old.id, coalesce(old_order.provider_id, old.preferred_provider_id)
  ) returning * into result;
  return result;
end $$;

revoke all on function public.rebook_request(uuid) from public, anon;
grant execute on function public.rebook_request(uuid) to authenticated;

-- --------------------------------------------------------------- my_riders
-- The first name and photo of riders who have carried the caller's orders.
-- Customers can't read other users' rows, and must not see more than this.
create function public.my_riders()
returns table (provider_id uuid, first_name text, picture_url text)
language sql stable security definer set search_path = '' as $$
  select distinct u.id, u.first_name, u.profile_picture_url
    from public.orders o join public.users u on u.id = o.provider_id
   where o.customer_id = (select auth.uid())
$$;

revoke all on function public.my_riders() from public, anon;
grant execute on function public.my_riders() to authenticated;

-- ---------------------------------------------------------------- matching
-- "Available" means not on another job. The provider app will add online and
-- offline to this.
create function public.provider_is_available(p_provider_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.users where id = p_provider_id and role = 'provider')
     and not exists (select 1 from public.orders
                      where provider_id = p_provider_id
                        and status in ('accepted', 'picked_up', 'on_the_way'))
$$;

-- Who should take an order: the preferred rider if free, otherwise another free
-- rider, otherwise nobody (null). p_skip rules a rider out (declined, or not
-- answering). Server only.
create function public.match_provider(p_order_id uuid, p_skip uuid default null)
returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare
  preferred uuid;
  customer uuid;
  chosen uuid;
begin
  select r.preferred_provider_id, o.customer_id into preferred, customer
    from public.orders o join public.requests r on r.id = o.request_id
   where o.id = p_order_id;
  if not found then return null; end if;

  if preferred is not null and preferred is distinct from p_skip
     and public.provider_is_available(preferred) then
    return preferred;
  end if;

  select u.id into chosen from public.users u
   where u.role = 'provider' and u.id <> customer
     and u.id is distinct from p_skip and u.id is distinct from preferred
     and public.provider_is_available(u.id)
   order by u.created_at limit 1;
  return chosen;
end $$;

revoke all on function public.provider_is_available(uuid) from public, anon, authenticated;
revoke all on function public.match_provider(uuid, uuid) from public, anon, authenticated;
grant execute on function public.provider_is_available(uuid) to service_role;
grant execute on function public.match_provider(uuid, uuid) to service_role;
