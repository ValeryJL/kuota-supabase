-- 0026_side_job_pay_schedules.sql
-- Configurable pay schedules on side_jobs, explicit expected_pay_date on side_job_entries,
-- and Wave 1 / Wave 2 split columns for extras income on monthly_balances.
--
-- Convention: pay_weekday uses 0 = Sunday .. 6 = Saturday (matching JS Date.getDay()
-- and consistently mapped in Kuota Web and Android).

alter table public.side_jobs
  add column if not exists pay_frequency text not null default 'per_entry'
    check (pay_frequency in ('per_entry', 'weekly', 'biweekly', 'monthly')),
  add column if not exists pay_day_1 smallint
    check (pay_day_1 is null or (pay_day_1 between 1 and 31)),
  add column if not exists pay_day_2 smallint
    check (pay_day_2 is null or (pay_day_2 between 1 and 31)),
  add column if not exists pay_weekday smallint
    check (pay_weekday is null or (pay_weekday between 0 and 6)),
  add column if not exists pay_in_arrears boolean not null default true,
  add column if not exists currency text not null default 'ARS',
  add column if not exists is_active boolean not null default true;

alter table public.side_job_entries
  add column if not exists expected_pay_date date;

create index if not exists idx_side_job_entries_user_pay_date
  on public.side_job_entries (user_id, expected_pay_date);

alter table public.monthly_balances
  add column if not exists extras_wave1_income numeric(14, 2) not null default 0,
  add column if not exists extras_wave2_income numeric(14, 2) not null default 0;
