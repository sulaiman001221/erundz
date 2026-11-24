-- now() is frozen at the start of a transaction; clock_timestamp() is the real
-- time of the insert, so timeline events always sort in the order they happened.
alter table public.order_events alter column created_at set default clock_timestamp();
