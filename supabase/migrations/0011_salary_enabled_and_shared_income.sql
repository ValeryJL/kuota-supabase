-- 0011_salary_enabled_and_shared_income.sql
-- Opt-in salary tracking per profile and shared monthly income visibility across space members.

alter table public.profiles
  add column if not exists salary_enabled boolean not null default false;

alter table public.monthly_balances
  add column if not exists space_id uuid references public.payment_spaces(id) on delete set null;

create policy "monthly_balances_space_member_read"
  on public.monthly_balances for select
  using (
    space_id is not null and exists (
      select 1 from public.space_invites si
      where si.space_id = monthly_balances.space_id
        and si.status = 'accepted'
        and lower(si.invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), ''))
    )
  );
