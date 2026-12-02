-- 0008_income_items_effective_dates.sql
-- Persist effective_year, effective_month, and ended_at_key on income_items
-- so items start in their creation month and never appear retroactively in earlier months.

alter table public.income_items
  add column if not exists effective_year smallint,
  add column if not exists effective_month smallint,
  add column if not exists ended_at_key text;
