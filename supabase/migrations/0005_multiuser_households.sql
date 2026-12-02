-- 0005_multiuser_households.sql
-- Multi-user & Joint Account (Household) support with strict RLS membership

create table public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  owner_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.household_members (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'editor' check (role in ('owner', 'editor', 'viewer')),
  joined_at timestamptz not null default now(),
  unique (household_id, user_id)
);

alter table public.households enable row level security;
alter table public.household_members enable row level security;

-- Helper function: checks if current user belongs to a household
create or replace function public.is_household_member(p_household_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.household_members hm
    where hm.household_id = p_household_id
      and hm.user_id = (select auth.uid())
  );
$$;

create policy "households_member_select"
  on public.households for select
  using (public.is_household_member(id));

create policy "households_owner_write"
  on public.households for all
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

create policy "household_members_select"
  on public.household_members for select
  using (public.is_household_member(household_id));

create policy "household_members_owner_manage"
  on public.household_members for all
  using (
    exists (
      select 1 from public.households h
      where h.id = household_id and h.owner_id = (select auth.uid())
    )
  );

-- Add optional household_id to shared financial tables (null = personal, non-null = joint account)
alter table public.payment_methods add column household_id uuid references public.households(id) on delete cascade;
alter table public.expense_plans add column household_id uuid references public.households(id) on delete cascade;
alter table public.expense_installments add column household_id uuid references public.households(id) on delete cascade;
alter table public.monthly_balances add column household_id uuid references public.households(id) on delete cascade;
alter table public.payment_allocations add column household_id uuid references public.households(id) on delete cascade;

create index idx_payment_methods_household on public.payment_methods(household_id) where household_id is not null;
create index idx_expense_installments_household_ym on public.expense_installments(household_id, year, month) where household_id is not null;

-- Update RLS policies on shared tables to allow either owner OR household member access
drop policy if exists "payment_methods_all_own" on public.payment_methods;
create policy "payment_methods_personal_or_household"
  on public.payment_methods for all
  using (
    (select auth.uid()) = user_id
    or (household_id is not null and public.is_household_member(household_id))
  )
  with check (
    (select auth.uid()) = user_id
    or (household_id is not null and public.is_household_member(household_id))
  );

drop policy if exists "expense_plans_all_own" on public.expense_plans;
create policy "expense_plans_personal_or_household"
  on public.expense_plans for all
  using (
    (select auth.uid()) = user_id
    or (household_id is not null and public.is_household_member(household_id))
  )
  with check (
    (select auth.uid()) = user_id
    or (household_id is not null and public.is_household_member(household_id))
  );

drop policy if exists "expense_installments_all_own" on public.expense_installments;
create policy "expense_installments_personal_or_household"
  on public.expense_installments for all
  using (
    (select auth.uid()) = user_id
    or (household_id is not null and public.is_household_member(household_id))
  )
  with check (
    (select auth.uid()) = user_id
    or (household_id is not null and public.is_household_member(household_id))
  );

drop policy if exists "monthly_balances_all_own" on public.monthly_balances;
create policy "monthly_balances_personal_or_household"
  on public.monthly_balances for all
  using (
    (select auth.uid()) = user_id
    or (household_id is not null and public.is_household_member(household_id))
  )
  with check (
    (select auth.uid()) = user_id
    or (household_id is not null and public.is_household_member(household_id))
  );

drop policy if exists "payment_allocations_all_own" on public.payment_allocations;
create policy "payment_allocations_personal_or_household"
  on public.payment_allocations for all
  using (
    (select auth.uid()) = user_id
    or (household_id is not null and public.is_household_member(household_id))
  )
  with check (
    (select auth.uid()) = user_id
    or (household_id is not null and public.is_household_member(household_id))
  );
