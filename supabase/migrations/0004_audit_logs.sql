-- 0004_audit_logs.sql
-- Immutable audit log (ISO/IEC 27001 A.8.15)

create table public.audit_logs (
  id bigint generated always as identity primary key,
  user_id uuid not null,
  table_name text not null,
  record_id uuid,
  action text not null check (action in ('INSERT', 'UPDATE', 'DELETE')),
  created_at timestamptz not null default now()
);

alter table public.audit_logs enable row level security;

-- Users can only read their own audit trail; no direct insert/update/delete from clients
create policy "audit_logs_select_own"
  on public.audit_logs for select
  using ((select auth.uid()) = user_id);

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
    v_user_id := case when tg_table_name = 'profiles' then old.id else old.user_id end;
    v_record_id := old.id;
  else
    v_user_id := case when tg_table_name = 'profiles' then new.id else new.user_id end;
    v_record_id := new.id;
  end if;

  -- Skip if user_id is null (e.g. during auth cascade deletion)
  if v_user_id is not null then
    insert into public.audit_logs (user_id, table_name, record_id, action)
    values (v_user_id, tg_table_name, v_record_id, tg_op);
  end if;

  return coalesce(new, old);
end;
$$;

create trigger trg_audit_expense_plans
  after insert or update or delete on public.expense_plans
  for each row execute function public.record_audit_log();

create trigger trg_audit_work_months
  after insert or update or delete on public.work_months
  for each row execute function public.record_audit_log();

create trigger trg_audit_monthly_balances
  after insert or update or delete on public.monthly_balances
  for each row execute function public.record_audit_log();
