-- Called daily by .github/workflows/keep-supabase-awake.yml so the free-plan
-- project isn't paused for inactivity. One real, harmless database query: it
-- needs no login and reveals nothing but the server time.
create function public.keep_alive() returns timestamptz
language sql stable set search_path = '' as $$ select now() $$;

revoke all on function public.keep_alive() from public, authenticated;
grant execute on function public.keep_alive() to anon;
