begin;
select plan(10);

-- 1. Verify RLS is enabled on all public tables
select ok(
  (select count(*) = 0
   from pg_tables
   where schemaname = 'public'
     and rowsecurity = false),
  'All public tables must have Row Level Security enabled'
);

-- 2. Verify installment generator & work summary functions exist
select has_function('public', 'generate_installments_for_plan', 'Installment generator trigger function exists');
select has_function('public', 'mark_card_month_paid', 'Batch mark_card_month_paid RPC exists');
select has_function('public', 'can_edit_space', 'can_edit_space helper exists');
select has_function('public', 'guard_space_invite_recipient_update', 'space_invites recipient guard exists');
select has_function('public', 'guard_installment_owner_immutable', 'installment owner/editor guard exists');
select has_view('public', 'v_monthly_card_summary', 'v_monthly_card_summary view exists');
select has_view('public', 'v_work_month_summary', 'v_work_month_summary view exists');
select has_view('public', 'v_payment_schedule_summary', 'v_payment_schedule_summary view exists');

-- 3. Verify all SECURITY DEFINER functions set search_path
select ok(
  (select count(*) = 0
   from pg_proc p
   join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.prosecdef = true
     and (p.proconfig is null or not array_to_string(p.proconfig, ',') like '%search_path=%')),
  'All SECURITY DEFINER functions must explicitly set search_path'
);

select * from finish();
rollback;
