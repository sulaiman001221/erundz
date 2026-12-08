-- No limit on how far a trip can be: riders turn down what they can't manage.
-- Deploy the `quote` function (which no longer reads this) before applying.
alter table public.pricing_rules drop column max_km;
