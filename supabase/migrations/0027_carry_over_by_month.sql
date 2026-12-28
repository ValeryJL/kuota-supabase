-- 0027_carry_over_by_month.sql
-- Per-month carry-over override stored as a JSONB map keyed by YYYY-MM on public.profiles.
-- Keeps legacy carry_over_override nullable so older clients continue to work.

alter table public.profiles
  add column if not exists carry_over_by_month jsonb not null default '{}'::jsonb
    check (jsonb_typeof(carry_over_by_month) = 'object');

-- One-time idempotent backfill from legacy carry_over_override into the profile's
-- last-updated month (Argentina local time) when carry_over_by_month is still empty.
update public.profiles
set carry_over_by_month = jsonb_build_object(
  to_char(
    coalesce(updated_at, now()) at time zone 'America/Argentina/Buenos_Aires',
    'YYYY-MM'
  ),
  carry_over_override
)
where carry_over_override is not null
  and carry_over_by_month = '{}'::jsonb;
