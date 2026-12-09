-- Profile page: places a customer saves, and their own profile photo.

-- ----------------------------------------------------------- saved places
create table public.saved_places (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references public.users (id) on delete cascade,
  label text not null check (label = btrim(label) and length(label) between 1 and 30),
  place_id text not null check (length(place_id) between 1 and 300),
  address text not null check (length(address) between 1 and 300),
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  created_at timestamptz not null default now(),
  unique (user_id, label)
);

alter table public.saved_places enable row level security;
revoke all on public.saved_places from anon, authenticated, public;
grant select, delete on public.saved_places to authenticated;
-- Saving a label again replaces it, which needs update on the same columns.
grant insert (user_id, label, place_id, address, lat, lng) on public.saved_places to authenticated;
grant update (user_id, label, place_id, address, lat, lng) on public.saved_places to authenticated;
create policy saved_places_own on public.saved_places for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create function public.limit_saved_places() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (select count(*) from public.saved_places
       where user_id = new.user_id and label <> new.label) >= 10 then
    raise exception 'You can save up to 10 places' using errcode = '22023';
  end if;
  return new;
end $$;
revoke all on function public.limit_saved_places() from public, anon, authenticated;
create trigger saved_places_limit before insert on public.saved_places
  for each row execute function public.limit_saved_places();

-- --------------------------------------------------------- profile photos
-- Anyone with a photo's address can view it (riders will need to), but each
-- customer can only add and remove files in the folder named after their id.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

create policy avatars_select_own on storage.objects for select to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy avatars_insert_own on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy avatars_delete_own on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- The photo address is written by the app, so only a file the customer uploaded
-- themselves is accepted: riders must never be pointed at some other website.
alter table public.users add constraint users_picture_is_own_upload check (
  profile_picture_url is null
  or profile_picture_url ~ ('^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/avatars/'
                            || id::text || '/[A-Za-z0-9_-]+\.(jpg|png|webp)$')
);
