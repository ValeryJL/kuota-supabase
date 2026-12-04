-- 0021_iram_hardening.sql
-- IRAM-ISO/IEC 27001 / 27002 / 27701 & Ley 25.326 security hardening.

-- 1. Fix CRITICAL-01: space_invites_inviter_manage must verify space ownership
drop policy if exists "space_invites_inviter_manage" on public.space_invites;
create policy "space_invites_inviter_manage"
  on public.space_invites for all
  to authenticated
  using (
    inviter_id = (select auth.uid())
    and exists (
      select 1 from public.payment_spaces ps
      where ps.id = space_invites.space_id
        and ps.owner_id = (select auth.uid())
    )
  )
  with check (
    inviter_id = (select auth.uid())
    and exists (
      select 1 from public.payment_spaces ps
      where ps.id = space_invites.space_id
        and ps.owner_id = (select auth.uid())
    )
  );

-- Restrict recipient policies to authenticated users only
drop policy if exists "space_invites_recipient_read_and_respond" on public.space_invites;
create policy "space_invites_recipient_read_and_respond"
  on public.space_invites for select
  to authenticated
  using (lower(invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), '')));

drop policy if exists "space_invites_recipient_update" on public.space_invites;
create policy "space_invites_recipient_update"
  on public.space_invites for update
  to authenticated
  using (lower(invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), '')))
  with check (lower(invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), '')));

alter table public.space_invites
  drop constraint if exists space_invites_email_format_check;
alter table public.space_invites
  add constraint space_invites_email_format_check
  check (length(trim(invited_email)) > 3 and invited_email like '%@%');

-- 2. Restrict payment_spaces write/delete to owner_id only (viewers cannot delete spaces)
drop policy if exists "payment_spaces_access" on public.payment_spaces;
drop policy if exists "payment_spaces_select_access" on public.payment_spaces;
drop policy if exists "payment_spaces_owner_manage" on public.payment_spaces;

create policy "payment_spaces_select_access"
  on public.payment_spaces for select
  to authenticated
  using (
    owner_id = (select auth.uid())
    or public.can_view_space(id)
    or public.is_household_member(household_id)
  );

create policy "payment_spaces_owner_manage"
  on public.payment_spaces for all
  to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

-- 3. Validate parent ownership in WITH CHECK for child tables (prevent cross-tenant FK injection)
drop policy if exists "fixed_expense_values_own" on public.fixed_expense_values;
create policy "fixed_expense_values_own"
  on public.fixed_expense_values for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (
      select 1 from public.expense_plans ep
      where ep.id = fixed_expense_values.plan_id
        and ep.user_id = (select auth.uid())
    )
  );

drop policy if exists "fixed_expense_card_overrides_own" on public.fixed_expense_card_overrides;
create policy "fixed_expense_card_overrides_own"
  on public.fixed_expense_card_overrides for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (
      select 1 from public.expense_plans ep
      where ep.id = fixed_expense_card_overrides.plan_id
        and ep.user_id = (select auth.uid())
    )
  );

drop policy if exists "side_job_entries_own" on public.side_job_entries;
create policy "side_job_entries_own"
  on public.side_job_entries for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (
      select 1 from public.side_jobs sj
      where sj.id = side_job_entries.side_job_id
        and sj.user_id = (select auth.uid())
    )
  );

drop policy if exists "payment_date_cards_own" on public.payment_date_cards;
create policy "payment_date_cards_own"
  on public.payment_date_cards for all
  to authenticated
  using (
    exists (
      select 1 from public.payment_dates pd
      where pd.id = payment_date_cards.payment_date_id
        and pd.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.payment_dates pd
      where pd.id = payment_date_cards.payment_date_id
        and pd.user_id = (select auth.uid())
    )
  );

-- 4. Restrict shared-space editors on expense_installments to only toggle is_paid / paid_at
create or replace function public.guard_installment_owner_immutable()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null then
    if new.user_id is distinct from old.user_id then
      raise exception 'Cannot reassign installment ownership';
    end if;
    if auth.uid() <> old.user_id then
      if new.plan_id is distinct from old.plan_id
         or new.payment_method_id is distinct from old.payment_method_id
         or new.year is distinct from old.year
         or new.month is distinct from old.month
         or new.installment_number is distinct from old.installment_number
         or new.amount is distinct from old.amount then
        raise exception 'Shared space editors may only update payment status';
      end if;
    end if;
  end if;
  return new;
end;
$$;

-- 5. Enforce audit_logs immutability & expand triggers to remaining critical tables
revoke update, delete, insert on public.audit_logs from authenticated, anon;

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
      case
        when tg_table_name = 'profiles' then old.id
        when tg_table_name = 'payment_spaces' then old.owner_id
        when tg_table_name = 'space_invites' then old.inviter_id
        else old.user_id
      end
    );
    v_record_id := old.id;
  else
    v_user_id := coalesce(
      auth.uid(),
      case
        when tg_table_name = 'profiles' then new.id
        when tg_table_name = 'payment_spaces' then new.owner_id
        when tg_table_name = 'space_invites' then new.inviter_id
        else new.user_id
      end
    );
    v_record_id := new.id;
  end if;

  -- Skip logging cascade deletions when auth.uid() is null (account erasure)
  if tg_op = 'DELETE' and auth.uid() is null then
    return old;
  end if;

  if v_user_id is not null then
    insert into public.audit_logs (user_id, table_name, record_id, action)
    values (v_user_id, tg_table_name, v_record_id, tg_op);
  end if;

  return coalesce(new, old);
end;
$$;

drop trigger if exists trg_audit_profiles on public.profiles;
create trigger trg_audit_profiles
  after insert or update or delete on public.profiles
  for each row execute function public.record_audit_log();

drop trigger if exists trg_audit_space_invites on public.space_invites;
create trigger trg_audit_space_invites
  after insert or update or delete on public.space_invites
  for each row execute function public.record_audit_log();

drop trigger if exists trg_audit_payment_spaces on public.payment_spaces;
create trigger trg_audit_payment_spaces
  after insert or update or delete on public.payment_spaces
  for each row execute function public.record_audit_log();

drop trigger if exists trg_audit_expense_installments on public.expense_installments;
create trigger trg_audit_expense_installments
  after insert or update or delete on public.expense_installments
  for each row execute function public.record_audit_log();

drop trigger if exists trg_audit_fixed_expense_values on public.fixed_expense_values;
create trigger trg_audit_fixed_expense_values
  after insert or update or delete on public.fixed_expense_values
  for each row execute function public.record_audit_log();

drop trigger if exists trg_audit_side_jobs on public.side_jobs;
create trigger trg_audit_side_jobs
  after insert or update or delete on public.side_jobs
  for each row execute function public.record_audit_log();

drop trigger if exists trg_audit_side_job_entries on public.side_job_entries;
create trigger trg_audit_side_job_entries
  after insert or update or delete on public.side_job_entries
  for each row execute function public.record_audit_log();
