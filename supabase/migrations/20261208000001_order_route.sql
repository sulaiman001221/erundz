-- The road route from pickup to delivery, worked out once on the server
-- (Google Routes API) and cached on the order so the app can draw it and the
-- rider can follow it. Customers can read it with their order; only the server
-- writes it (no client update grant exists on orders).
alter table public.orders
  add column route_polyline text check (route_polyline is null or length(route_polyline) <= 100000),
  add column route_distance_m integer check (route_distance_m is null or route_distance_m >= 0),
  add column route_duration_s integer check (route_duration_s is null or route_duration_s >= 0);
