-- Promotions shown on the home screen. Manage rows from the dashboard or with
-- the service key; the app can only read promotions that are live right now.
-- No rows = no promo card (the home screen collapses it).
create table public.promotions (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 1 and 80),
  description text not null check (length(btrim(description)) between 1 and 200),
  cta_label text not null default 'Claim Now' check (length(btrim(cta_label)) between 1 and 30),
  is_active boolean not null default true,
  starts_at timestamptz not null default now(),
  ends_at timestamptz,
  created_at timestamptz not null default now(),
  check (ends_at is null or ends_at > starts_at)
);

alter table public.promotions enable row level security;
revoke all on public.promotions from anon, authenticated, public;
grant select on public.promotions to authenticated;

create policy promotions_select_live on public.promotions for select to authenticated
  using (is_active and starts_at <= now() and (ends_at is null or ends_at > now()));
