begin;
select plan(6);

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
select has_view('public', 'v_monthly_card_summary', 'v_monthly_card_summary view exists');
select has_view('public', 'v_work_month_summary', 'v_work_month_summary view exists');
select has_view('public', 'v_payment_schedule_summary', 'v_payment_schedule_summary view exists');

select * from finish();
rollback;
