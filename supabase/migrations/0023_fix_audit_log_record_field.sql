-- 0023_fix_audit_log_record_field.sql
-- Fix "record 'new' has no field 'owner_id'" in record_audit_log() when triggered
-- on tables without owner_id/inviter_id (e.g. salary_month_states, expense_plans, expense_installments).
-- Using to_jsonb(new/old) avoids PL/pgSQL compile-time field resolution errors across tables.

create or replace function public.record_audit_log()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row jsonb;
  v_user_id uuid;
  v_record_id uuid;
begin
  -- Skip logging cascade deletions when auth.uid() is null (account erasure)
  if tg_op = 'DELETE' and auth.uid() is null then
    return old;
  end if;

  v_row := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;

  v_user_id := coalesce(
    auth.uid(),
    case
      when tg_table_name = 'profiles' then nullif(v_row ->> 'id', '')::uuid
      when tg_table_name = 'payment_spaces' then nullif(v_row ->> 'owner_id', '')::uuid
      when tg_table_name = 'space_invites' then nullif(v_row ->> 'inviter_id', '')::uuid
      else nullif(v_row ->> 'user_id', '')::uuid
    end
  );
  v_record_id := nullif(v_row ->> 'id', '')::uuid;

  if v_user_id is not null then
    insert into public.audit_logs (user_id, table_name, record_id, action)
    values (v_user_id, tg_table_name, v_record_id, tg_op);
  end if;

  return coalesce(new, old);
end;
$$;
