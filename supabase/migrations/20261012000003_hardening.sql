-- The app talks to PostgREST + Realtime only. Turn off GraphQL so tables are
-- not also exposed through pg_graphql.
drop extension if exists pg_graphql cascade;

-- Foreign key used by review lookups per reviewer.
create index reviews_reviewer_idx on public.reviews (reviewer_id);
