-- 0018_salary_state_and_fixed_installments.sql
-- 1. Persist monthly salary state (work entries, period settlements, holidays, closed snapshot) in Supabase.
-- 2. Allow multiple monthly expense_installments rows for fixed plans (unique per plan_id, year, month, installment_number).
-- 3. Allow shared space members to update is_paid on shared expense_installments.

create table if not exists public.salary_month_states (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  month_key text not null,
  entries jsonb not null default '[]'::jsonb,
  periods jsonb not null default '[]'::jsonb,
  holidays jsonb,
  snapshot jsonb,
  updated_at timestamptz not null default now(),
  unique (user_id, month_key)
);

alter table public.salary_month_states enable row level security;

drop policy if exists "salary_month_states_all_own" on public.salary_month_states;
create policy "salary_month_states_all_own"
  on public.salary_month_states for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Fix unique constraint on expense_installments so fixed plans can have 1 row per (year, month)
alter table public.expense_installments
  drop constraint if exists expense_installments_plan_id_installment_number_key;

alter table public.expense_installments
  drop constraint if exists expense_installments_plan_ym_num_key;

alter table public.expense_installments
  add constraint expense_installments_plan_ym_num_key
  unique (plan_id, year, month, installment_number);

-- Allow space members to update installments (e.g., mark paid) in shared spaces
drop policy if exists "expense_installments_space_member_update" on public.expense_installments;
create policy "expense_installments_space_member_update"
  on public.expense_installments for update
  using (
    exists (
      select 1 from public.expense_plans ep
      where ep.id = expense_installments.plan_id
        and public.can_view_space(ep.space_id)
    )
    or exists (
      select 1 from public.payment_methods pm
      where pm.id = expense_installments.payment_method_id
        and public.can_view_space(pm.space_id)
    )
  )
  with check (
    exists (
      select 1 from public.expense_plans ep
      where ep.id = expense_installments.plan_id
        and public.can_view_space(ep.space_id)
    )
    or exists (
      select 1 from public.payment_methods pm
      where pm.id = expense_installments.payment_method_id
        and public.can_view_space(pm.space_id)
    )
  );
