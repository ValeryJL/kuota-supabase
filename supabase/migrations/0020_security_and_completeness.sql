-- 0020_security_and_completeness.sql
-- Hardening RLS, multi-user profile/side-job completeness, indexes, and audit attribution.

-- 1. Profile columns for full web/android parity
alter table public.profiles
  add column if not exists default_start_time text not null default '07:00',
  add column if not exists default_end_time text not null default '17:00',
  add column if not exists include_holidays_in_auto boolean not null default false,
  add column if not exists carry_over_override numeric,
  add column if not exists country_code text not null default 'AR';

-- 2. Side job entry columns for full persistence (collected state, currency, description)
alter table public.side_job_entries
  add column if not exists description text not null default 'Trabajo aparte',
  add column if not exists currency text not null default 'ARS',
  add column if not exists collected boolean not null default false,
  add column if not exists collected_at timestamptz;

-- 3. Ensure every new auth user automatically gets a profiles row
create or replace function public.handle_new_user_profile()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', split_part(coalesce(new.email, ''), '@', 1))
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_profile on auth.users;
create trigger on_auth_user_created_profile
  after insert on auth.users
  for each row execute function public.handle_new_user_profile();

-- 4. Lock down global index_values writes (read-only to clients; service_role manages writes)
drop policy if exists "index_values_authenticated_write" on public.index_values;
drop policy if exists "index_values_authenticated_update" on public.index_values;

-- 5. Helper to enforce 'editor' role (or space owner) for shared-space mutations
create or replace function public.can_edit_space(p_space_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select p_space_id is not null and (
    exists (
      select 1 from public.payment_spaces ps
      where ps.id = p_space_id
        and ps.owner_id = (select auth.uid())
    )
    or exists (
      select 1 from public.space_invites si
      where si.space_id = p_space_id
        and si.status = 'accepted'
        and si.role = 'editor'
        and lower(si.invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), ''))
    )
  );
$$;

-- 6. Prevent privilege/target tampering on space_invites_recipient_update
--    Trigger ensures recipient can only update status and responded_at.
create or replace function public.guard_space_invite_recipient_update()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Allow space owner or service_role to modify any field
  if auth.uid() is null then
    return new;
  end if;
  if exists (
    select 1 from public.payment_spaces ps
    where ps.id = old.space_id and ps.owner_id = auth.uid()
  ) then
    return new;
  end if;

  -- Invited recipient cannot alter immutable fields
  if new.space_id is distinct from old.space_id
     or new.inviter_id is distinct from old.inviter_id
     or lower(new.invited_email) is distinct from lower(old.invited_email)
     or new.role is distinct from old.role then
    raise exception 'Invited recipients may only update invite status';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_guard_space_invite_recipient_update on public.space_invites;
create trigger trg_guard_space_invite_recipient_update
  before update on public.space_invites
  for each row execute function public.guard_space_invite_recipient_update();

-- 7. Allow space owners (as well as members) to read shared monthly_balances
drop policy if exists "monthly_balances_space_member_read" on public.monthly_balances;
create policy "monthly_balances_space_member_read"
  on public.monthly_balances for select
  using (public.can_view_space(space_id));

-- 8. Allow shared-space members to read fixed_expense_values & fixed_expense_card_overrides
drop policy if exists "fixed_expense_values_space_member_select" on public.fixed_expense_values;
create policy "fixed_expense_values_space_member_select"
  on public.fixed_expense_values for select
  using (
    exists (
      select 1 from public.expense_plans ep
      where ep.id = fixed_expense_values.plan_id
        and (
          public.can_view_space(ep.space_id)
          or exists (
            select 1 from public.payment_methods pm
            where pm.id = ep.payment_method_id
              and public.can_view_space(pm.space_id)
          )
        )
    )
  );

drop policy if exists "fixed_expense_card_overrides_space_member_select" on public.fixed_expense_card_overrides;
create policy "fixed_expense_card_overrides_space_member_select"
  on public.fixed_expense_card_overrides for select
  using (
    exists (
      select 1 from public.expense_plans ep
      where ep.id = fixed_expense_card_overrides.plan_id
        and (
          public.can_view_space(ep.space_id)
          or exists (
            select 1 from public.payment_methods pm
            where pm.id = ep.payment_method_id
              and public.can_view_space(pm.space_id)
          )
        )
    )
  );

-- 9. Enforce editor role and prevent user_id hijacking on shared expense_installments
drop policy if exists "expense_installments_space_member_update" on public.expense_installments;
create policy "expense_installments_space_member_update"
  on public.expense_installments for update
  using (
    exists (
      select 1 from public.expense_plans ep
      where ep.id = expense_installments.plan_id
        and public.can_edit_space(ep.space_id)
    )
    or exists (
      select 1 from public.payment_methods pm
      where pm.id = expense_installments.payment_method_id
        and public.can_edit_space(pm.space_id)
    )
  )
  with check (
    exists (
      select 1 from public.expense_plans ep
      where ep.id = expense_installments.plan_id
        and public.can_edit_space(ep.space_id)
    )
    or exists (
      select 1 from public.payment_methods pm
      where pm.id = expense_installments.payment_method_id
        and public.can_edit_space(pm.space_id)
    )
  );

create or replace function public.guard_installment_owner_immutable()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null and new.user_id is distinct from old.user_id then
    raise exception 'Cannot reassign installment ownership';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_guard_installment_owner_immutable on public.expense_installments;
create trigger trg_guard_installment_owner_immutable
  before update on public.expense_installments
  for each row execute function public.guard_installment_owner_immutable();

-- 10. Explicit WITH CHECK on avatars UPDATE policy
drop policy if exists "avatars_user_update" on storage.objects;
create policy "avatars_user_update"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- 11. Performance indexes for RLS and client queries
create index if not exists idx_audit_logs_user_created
  on public.audit_logs (user_id, created_at desc);

create index if not exists idx_space_invites_lower_email
  on public.space_invites (lower(invited_email));

create index if not exists idx_space_invites_inviter
  on public.space_invites (inviter_id);

create index if not exists idx_monthly_balances_space_ym
  on public.monthly_balances (space_id, year, month)
  where space_id is not null;

create index if not exists idx_expense_plans_user
  on public.expense_plans (user_id);

create index if not exists idx_expense_plans_pm
  on public.expense_plans (payment_method_id);

create index if not exists idx_expense_plans_space
  on public.expense_plans (space_id);

create index if not exists idx_fixed_expense_values_user
  on public.fixed_expense_values (user_id);

create index if not exists idx_fixed_expense_card_overrides_user_ym
  on public.fixed_expense_card_overrides (user_id, year, month);

create index if not exists idx_income_items_user
  on public.income_items (user_id);

create index if not exists idx_side_jobs_user
  on public.side_jobs (user_id);

create index if not exists idx_side_job_entries_user
  on public.side_job_entries (user_id);

create index if not exists idx_payment_spaces_owner
  on public.payment_spaces (owner_id);

-- 12. Audit log attribution using auth.uid() when available + missing tables
create or replace function public.record_audit_log()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
  v_record_id uuid;
begin
  if tg_op = 'DELETE' then
    v_user_id := coalesce(
      auth.uid(),
      case when tg_table_name = 'profiles' then old.id else old.user_id end
    );
    v_record_id := old.id;
  else
    v_user_id := coalesce(
      auth.uid(),
      case when tg_table_name = 'profiles' then new.id else new.user_id end
    );
    v_record_id := new.id;
  end if;

  if v_user_id is not null then
    insert into public.audit_logs (user_id, table_name, record_id, action)
    values (v_user_id, tg_table_name, v_record_id, tg_op);
  end if;

  return coalesce(new, old);
end;
$$;

drop trigger if exists trg_audit_income_items on public.income_items;
create trigger trg_audit_income_items
  after insert or update or delete on public.income_items
  for each row execute function public.record_audit_log();

drop trigger if exists trg_audit_salary_month_states on public.salary_month_states;
create trigger trg_audit_salary_month_states
  after insert or update or delete on public.salary_month_states
  for each row execute function public.record_audit_log();

drop trigger if exists trg_audit_payment_methods on public.payment_methods;
create trigger trg_audit_payment_methods
  after insert or update or delete on public.payment_methods
  for each row execute function public.record_audit_log();
