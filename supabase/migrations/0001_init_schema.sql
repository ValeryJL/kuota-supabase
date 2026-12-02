-- 0001_init_schema.sql
-- Core schema for Gastos, Tarjetas, Cuotas y Horas Laburo

create extension if not exists "pgcrypto";

-- 1. User profiles (extends auth.users)
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  currency text not null default 'ARS',
  default_hourly_rate numeric(12, 2) not null default 7500.00,
  default_monotributo numeric(12, 2) not null default 0.00,
  pay_day_1 smallint not null default 1 check (pay_day_1 between 1 and 31),
  pay_day_2 smallint not null default 15 check (pay_day_2 between 1 and 31),
  privacy_accepted boolean not null default false,
  privacy_accepted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 2. Payment methods / Credit cards (ordered by due_day)
create table public.payment_methods (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  name text not null,
  due_day smallint not null default 1 check (due_day between 1 and 31),
  closing_day smallint check (closing_day is null or closing_day between 1 and 31),
  color_hex text not null default '#6366F1',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (user_id, name)
);

-- 3. Work months (Horas laburo header & rates)
create table public.work_months (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  year smallint not null check (year between 2020 and 2100),
  month smallint not null check (month between 1 and 12),
  hourly_rate numeric(12, 2) not null default 0.00,
  monotributo_amount numeric(12, 2) not null default 0.00,
  monotributo_quincena smallint not null default 1 check (monotributo_quincena in (1, 2)),
  q1_extras numeric(12, 2) not null default 0.00,
  q2_extras numeric(12, 2) not null default 0.00,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, year, month)
);

-- 4. Daily work entries (clock_in / clock_out / hours)
create table public.work_entries (
  id uuid primary key default gen_random_uuid(),
  work_month_id uuid not null references public.work_months(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  work_date date not null,
  clock_in time,
  clock_out time,
  hours_worked numeric(5, 2) not null default 0.00 check (hours_worked >= 0 and hours_worked <= 24),
  notes text,
  created_at timestamptz not null default now(),
  unique (user_id, work_date)
);

-- 5. Expense plans (1-time, multi-installment, refunds, or fixed recurring)
create table public.expense_plans (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  payment_method_id uuid not null references public.payment_methods(id) on delete restrict,
  description text not null,
  category text not null default 'General',
  purchase_date date,
  installment_amount numeric(12, 2) not null, -- negative allowed for refunds/reintegros
  total_installments smallint not null default 1 check (total_installments >= 1 and total_installments <= 120),
  start_year smallint not null check (start_year between 2020 and 2100),
  start_month smallint not null check (start_month between 1 and 12),
  start_installment smallint not null default 1 check (start_installment >= 1),
  is_recurring_fixed boolean not null default false,
  created_at timestamptz not null default now(),
  check (start_installment <= total_installments)
);

-- 6. Materialized monthly installments generated from expense_plans
create table public.expense_installments (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.expense_plans(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  payment_method_id uuid not null references public.payment_methods(id) on delete restrict,
  year smallint not null check (year between 2020 and 2100),
  month smallint not null check (month between 1 and 12),
  installment_number smallint not null check (installment_number >= 1),
  amount numeric(12, 2) not null,
  is_paid boolean not null default false,
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  unique (plan_id, installment_number)
);

-- 7. Monthly budget & salary projection vs actual
create table public.monthly_balances (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  year smallint not null check (year between 2020 and 2100),
  month smallint not null check (month between 1 and 12),
  expected_salary numeric(12, 2) not null default 0.00,
  actual_salary_override numeric(12, 2),
  previous_month_remainder numeric(12, 2) not null default 0.00,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, year, month)
);

-- 8. Payment allocations: split card/expense payments across configurable pay dates (e.g. 1st and 15th)
create table public.payment_allocations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  payment_method_id uuid not null references public.payment_methods(id) on delete cascade,
  year smallint not null check (year between 2020 and 2100),
  month smallint not null check (month between 1 and 12),
  planned_pay_day smallint not null check (planned_pay_day between 1 and 31),
  allocated_amount numeric(12, 2) not null check (allocated_amount > 0),
  is_paid boolean not null default false,
  paid_at timestamptz,
  notes text,
  created_at timestamptz not null default now()
);

-- Performance indexes
create index idx_payment_methods_user_due on public.payment_methods(user_id, due_day);
create index idx_work_entries_month on public.work_entries(work_month_id, work_date);
create index idx_expense_installments_user_ym on public.expense_installments(user_id, year, month);
create index idx_expense_installments_pm on public.expense_installments(payment_method_id, year, month);
create index idx_monthly_balances_user_ym on public.monthly_balances(user_id, year, month);
create index idx_payment_allocations_user_ym on public.payment_allocations(user_id, year, month, planned_pay_day);
