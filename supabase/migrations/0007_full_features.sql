-- 0007_full_features.sql
-- Full feature schema for Settings, Payment Dates, Payments & Indexation,
-- Dashboard carry-over override, Salary items & side jobs, Payment Spaces, and Avatars.

-- 1. Profiles extensions
alter table public.profiles
  add column if not exists pay_period text not null default 'biweekly'
    check (pay_period in ('monthly', 'weekly', 'biweekly')),
  add column if not exists currency_format text not null default 'es-AR',
  add column if not exists accent_id text not null default 'indigo',
  add column if not exists avatar_url text;

-- 2. Payment Dates (Settings)
create table if not exists public.payment_dates (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  day_of_month smallint not null check (day_of_month between 1 and 31),
  label text not null default '',
  sort_order smallint not null default 0,
  created_at timestamptz not null default now(),
  unique (user_id, day_of_month)
);

create table if not exists public.payment_date_cards (
  id uuid primary key default gen_random_uuid(),
  payment_date_id uuid not null references public.payment_dates(id) on delete cascade,
  payment_method_id uuid not null references public.payment_methods(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (payment_date_id, payment_method_id)
);

alter table public.payment_dates enable row level security;
alter table public.payment_date_cards enable row level security;

create policy "payment_dates_own"
  on public.payment_dates for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "payment_date_cards_own"
  on public.payment_date_cards for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- 3. Payments & Indexation
alter table public.expense_plans
  alter column payment_method_id drop not null,
  add column if not exists kind text not null default 'installments'
    check (kind in ('single', 'installments', 'fixed')),
  add column if not exists index_type text not null default 'none'
    check (index_type in ('none', 'ipc', 'icl')),
  add column if not exists index_period_months smallint
    check (index_period_months is null or index_period_months between 1 and 24);

alter table public.expense_installments
  alter column payment_method_id drop not null;

create table if not exists public.fixed_expense_values (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.expense_plans(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  effective_year smallint not null check (effective_year between 2020 and 2100),
  effective_month smallint not null check (effective_month between 1 and 12),
  amount numeric(12, 2) not null,
  source text not null default 'manual' check (source in ('manual', 'estimated', 'indexed')),
  created_at timestamptz not null default now(),
  unique (plan_id, effective_year, effective_month)
);

create table if not exists public.fixed_expense_card_overrides (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.expense_plans(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  year smallint not null check (year between 2020 and 2100),
  month smallint not null check (month between 1 and 12),
  payment_method_id uuid references public.payment_methods(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (plan_id, year, month)
);

create table if not exists public.index_values (
  id uuid primary key default gen_random_uuid(),
  index_name text not null check (index_name in ('ipc', 'icl')),
  year smallint not null check (year between 2020 and 2100),
  month smallint not null check (month between 1 and 12),
  value numeric(10, 4) not null,
  fetched_at timestamptz not null default now(),
  unique (index_name, year, month)
);

alter table public.fixed_expense_values enable row level security;
alter table public.fixed_expense_card_overrides enable row level security;
alter table public.index_values enable row level security;

create policy "fixed_expense_values_own"
  on public.fixed_expense_values for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "fixed_expense_card_overrides_own"
  on public.fixed_expense_card_overrides for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "index_values_authenticated_read"
  on public.index_values for select
  to authenticated
  using (true);

create policy "index_values_authenticated_write"
  on public.index_values for insert
  to authenticated
  with check (true);

create policy "index_values_authenticated_update"
  on public.index_values for update
  to authenticated
  using (true)
  with check (true);

-- 4. Dashboard carry-over override
alter table public.monthly_balances
  add column if not exists carry_over_override numeric(12, 2);

-- 5. Salary: income items & side jobs
create table if not exists public.income_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  name text not null,
  mode text not null default 'fixed' check (mode in ('fixed', 'percent')),
  value numeric(12, 2) not null default 0,
  is_default boolean not null default false,
  quincena smallint not null default 1 check (quincena in (1, 2)),
  created_at timestamptz not null default now()
);

create table if not exists public.side_jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  name text not null,
  client text not null default '',
  rate_type text not null default 'fixed' check (rate_type in ('fixed', 'hourly')),
  default_rate numeric(12, 2) not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.side_job_entries (
  id uuid primary key default gen_random_uuid(),
  side_job_id uuid not null references public.side_jobs(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  entry_date date not null default current_date,
  hours numeric(5, 2) not null default 0,
  amount numeric(12, 2) not null default 0,
  notes text not null default '',
  created_at timestamptz not null default now()
);

alter table public.income_items enable row level security;
alter table public.side_jobs enable row level security;
alter table public.side_job_entries enable row level security;

create policy "income_items_own"
  on public.income_items for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "side_jobs_own"
  on public.side_jobs for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "side_job_entries_own"
  on public.side_job_entries for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- 6. Family / Payment Spaces
create table if not exists public.payment_spaces (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  space_type text not null default 'personal' check (space_type in ('personal', 'family', 'custom')),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  household_id uuid references public.households(id) on delete cascade,
  created_at timestamptz not null default now()
);

alter table public.payment_methods
  add column if not exists space_id uuid references public.payment_spaces(id) on delete set null;

alter table public.payment_spaces enable row level security;

create policy "payment_spaces_access"
  on public.payment_spaces for all
  using (
    owner_id = (select auth.uid())
    or (
      space_type <> 'personal'
      and household_id is not null
      and public.is_household_member(household_id)
    )
  )
  with check (owner_id = (select auth.uid()));

-- Allow household members to leave a household themselves
create policy "household_members_self_leave"
  on public.household_members for delete
  using (user_id = (select auth.uid()));

-- 7. Avatars Storage Bucket + RLS
insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do nothing;

create policy "avatars_public_read"
  on storage.objects for select
  using (bucket_id = 'avatars');

create policy "avatars_user_upload"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy "avatars_user_update"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy "avatars_user_delete"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
