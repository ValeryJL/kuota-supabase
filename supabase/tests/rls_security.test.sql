begin;
select plan(78);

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

-- ---------------------------------------------------------------------------
-- Functional RLS tests: several authenticated users acting on real rows.
--
-- Cast of users:
--   alice  owns the shared "family" space (so she is its owner)
--   bob    accepted an invite to the space with role 'editor'
--   carol  accepted an invite to the space with role 'viewer'
--   dave   only has a *pending* invite to the space
--   eve    unrelated user (a different tenant)
-- ---------------------------------------------------------------------------

-- Fixtures are created as the table owner, which bypasses RLS.
insert into auth.users (id, email) values
  ('a0000000-0000-0000-0000-00000000000a', 'alice@example.com'),
  ('b0000000-0000-0000-0000-00000000000b', 'bob@example.com'),
  ('c0000000-0000-0000-0000-00000000000c', 'carol@example.com'),
  ('d0000000-0000-0000-0000-00000000000d', 'dave@example.com'),
  ('e0000000-0000-0000-0000-00000000000e', 'eve@example.com');

insert into public.payment_spaces (id, name, space_type, owner_id) values
  ('50000000-0000-0000-0000-000000000001', 'Family space', 'family', 'a0000000-0000-0000-0000-00000000000a');

insert into public.space_invites (space_id, inviter_id, invited_email, role, status) values
  ('50000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-00000000000a', 'bob@example.com', 'editor', 'accepted'),
  ('50000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-00000000000a', 'carol@example.com', 'viewer', 'accepted'),
  ('50000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-00000000000a', 'dave@example.com', 'editor', 'pending');

insert into public.payment_methods (id, user_id, name, space_id) values
  ('c1000000-0000-0000-0000-00000000000a', 'a0000000-0000-0000-0000-00000000000a', 'Alice personal card', null),
  ('c1000000-0000-0000-0000-0000000000a5', 'a0000000-0000-0000-0000-00000000000a', 'Alice shared card', '50000000-0000-0000-0000-000000000001'),
  ('c1000000-0000-0000-0000-00000000000e', 'e0000000-0000-0000-0000-00000000000e', 'Eve personal card', null);

-- Inserting a plan generates its installments through a trigger.
insert into public.expense_plans
  (id, user_id, payment_method_id, description, installment_amount, total_installments, start_year, start_month, space_id)
values
  ('a1000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-00000000000a', 'c1000000-0000-0000-0000-0000000000a5',
   'Shared fridge', 100.00, 3, 2026, 1, '50000000-0000-0000-0000-000000000001'),
  ('a1000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-00000000000a', 'c1000000-0000-0000-0000-00000000000a',
   'Alice private purchase', 50.00, 2, 2026, 1, null);

insert into public.index_values (index_name, year, month, value) values ('ipc', 2026, 1, 1.5);

-- Acts as an authenticated user: sets the role and the JWT claims that auth.uid() and auth.jwt() read.
-- Call "reset role" first when changing user (it is a no-op while the role is already postgres).
create function pg_temp.act_as(p_id uuid, p_email text)
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_id, 'email', p_email, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_id::text, true);
  perform set_config('role', 'authenticated', true);
end;
$$;

-- 4. Cross-tenant isolation: eve (an unrelated tenant) cannot see or change alice's data
select pg_temp.act_as('e0000000-0000-0000-0000-00000000000e', 'eve@example.com');

select is(
  (select count(*)::int from public.payment_methods where user_id = 'a0000000-0000-0000-0000-00000000000a'),
  0, 'eve cannot read alice''s payment methods (personal or shared)'
);
select is(
  (select count(*)::int from public.expense_plans where user_id = 'a0000000-0000-0000-0000-00000000000a'),
  0, 'eve cannot read alice''s expense plans'
);
select is(
  (select count(*)::int from public.expense_installments where user_id = 'a0000000-0000-0000-0000-00000000000a'),
  0, 'eve cannot read alice''s installments'
);
select is(
  (select count(*)::int from public.payment_spaces),
  0, 'eve cannot see alice''s shared payment space'
);
select throws_ok(
  $$ insert into public.payment_methods (user_id, name) values ('a0000000-0000-0000-0000-00000000000a', 'injected card') $$,
  '42501', null, 'eve cannot create a payment method owned by alice'
);
select lives_ok(
  $$ update public.payment_methods set name = 'hijacked' where id = 'c1000000-0000-0000-0000-00000000000a' $$,
  'eve updating alice''s card is a silent no-op (RLS filters the row), not an error'
);
select lives_ok(
  $$ delete from public.payment_methods where id = 'c1000000-0000-0000-0000-00000000000a' $$,
  'eve deleting alice''s card is a silent no-op (RLS filters the row), not an error'
);

reset role;
select is(
  (select name from public.payment_methods where id = 'c1000000-0000-0000-0000-00000000000a'),
  'Alice personal card', 'alice''s card is unchanged and still present after eve''s update and delete'
);

-- A pending invite grants nothing: only an accepted invite makes the space visible.
select pg_temp.act_as('d0000000-0000-0000-0000-00000000000d', 'dave@example.com');
select is(
  (select count(*)::int from public.payment_methods where space_id = '50000000-0000-0000-0000-000000000001'),
  0, 'dave (pending invite) cannot see the shared space''s payment methods'
);

-- Alice sees her own data and nothing from another tenant.
reset role; select pg_temp.act_as('a0000000-0000-0000-0000-00000000000a', 'alice@example.com');
select is(
  (select count(*)::int from public.payment_methods),
  2, 'alice sees exactly her two payment methods'
);
select is(
  (select count(*)::int from public.payment_methods where user_id = 'e0000000-0000-0000-0000-00000000000e'),
  0, 'alice cannot see eve''s payment methods'
);

-- 5. Shared space roles: a viewer is read-only, an editor can edit, only the owner manages the space
reset role; select pg_temp.act_as('c0000000-0000-0000-0000-00000000000c', 'carol@example.com');
select is(
  (select count(*)::int from public.payment_methods where space_id = '50000000-0000-0000-0000-000000000001'),
  1, 'carol (viewer) can read the shared payment method'
);
select is(
  (select count(*)::int from public.payment_methods where id = 'c1000000-0000-0000-0000-00000000000a'),
  0, 'carol cannot read alice''s personal payment method'
);
select lives_ok(
  $$ update public.expense_installments set is_paid = true
     where plan_id = 'a1000000-0000-0000-0000-000000000001' $$,
  'carol (viewer) updating shared installments is a silent no-op, not an error'
);
select lives_ok(
  $$ delete from public.expense_installments where plan_id = 'a1000000-0000-0000-0000-000000000001' $$,
  'carol (viewer) deleting shared installments is a silent no-op, not an error'
);
select throws_ok(
  $$ update public.space_invites set role = 'editor' where invited_email = 'carol@example.com' $$,
  'P0001', 'Invited recipients may only update invite status',
  'carol (viewer) cannot promote herself to editor by editing her own invite'
);

reset role;
select is(
  (select count(*)::int from public.expense_installments
   where plan_id = 'a1000000-0000-0000-0000-000000000001' and is_paid = false),
  3, 'the viewer could neither mark nor delete the 3 shared installments'
);

select pg_temp.act_as('b0000000-0000-0000-0000-00000000000b', 'bob@example.com');
select lives_ok(
  $$ update public.expense_installments set is_paid = true
     where plan_id = 'a1000000-0000-0000-0000-000000000001' and installment_number = 1 $$,
  'bob (editor) can mark a shared installment as paid'
);
select throws_ok(
  $$ update public.expense_installments set user_id = 'b0000000-0000-0000-0000-00000000000b'
     where plan_id = 'a1000000-0000-0000-0000-000000000001' and installment_number = 2 $$,
  'P0001', 'Cannot reassign installment ownership',
  'an editor cannot take over the ownership of a shared installment'
);
select lives_ok(
  $$ delete from public.payment_spaces where id = '50000000-0000-0000-0000-000000000001' $$,
  'bob (editor) deleting the space is a silent no-op, not an error'
);
select throws_ok(
  $$ insert into public.space_invites (space_id, inviter_id, invited_email, role, status)
     values ('50000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-00000000000b', 'friend@example.com', 'editor', 'pending') $$,
  '42501', null, 'an editor cannot invite new members (only the space owner can)'
);

reset role;
select is(
  (select count(*)::int from public.expense_installments
   where plan_id = 'a1000000-0000-0000-0000-000000000001' and is_paid = true),
  1, 'exactly the one installment bob marked is paid'
);
select is(
  (select count(*)::int from public.payment_spaces where id = '50000000-0000-0000-0000-000000000001'),
  1, 'the shared space survived the editor''s delete attempt'
);

-- 6. index_values: readable by authenticated users, writable only by service_role
select pg_temp.act_as('e0000000-0000-0000-0000-00000000000e', 'eve@example.com');
select is((select count(*)::int from public.index_values), 1, 'authenticated users can read index_values');
select throws_ok(
  $$ insert into public.index_values (index_name, year, month, value) values ('icl', 2026, 2, 9.9) $$,
  '42501', null, 'authenticated users cannot insert index_values'
);
select lives_ok($$ update public.index_values set value = 99 $$, 'an authenticated update of index_values is a no-op');
select lives_ok($$ delete from public.index_values $$, 'an authenticated delete of index_values is a no-op');
reset role;
select is(
  (select value from public.index_values where index_name = 'ipc' and year = 2026 and month = 1),
  1.5000::numeric, 'the index_values row is unchanged after the authenticated write attempts'
);

-- 7. audit_logs: each user reads only their own trail, and clients can never write it
select ok(
  (select count(*) > 0 from public.audit_logs where user_id = 'a0000000-0000-0000-0000-00000000000a'),
  'the fixtures produced audit rows for alice (precondition)'
);
select pg_temp.act_as('e0000000-0000-0000-0000-00000000000e', 'eve@example.com');
select is(
  (select count(*)::int from public.audit_logs where user_id = 'a0000000-0000-0000-0000-00000000000a'),
  0, 'eve cannot read alice''s audit trail'
);
select throws_ok(
  $$ insert into public.audit_logs (user_id, table_name, action) values ('e0000000-0000-0000-0000-00000000000e', 'x', 'INSERT') $$,
  '42501', null, 'authenticated users cannot insert audit_logs'
);
select throws_ok($$ update public.audit_logs set action = 'DELETE' $$, '42501', null, 'authenticated users cannot update audit_logs');
select throws_ok($$ delete from public.audit_logs $$, '42501', null, 'authenticated users cannot delete audit_logs');

-- 8. Side job pay schedules (0026): schema columns, constraints, owner RLS, and shared monthly_balances wave split
reset role;

select has_column('public', 'side_jobs', 'pay_frequency', 'side_jobs.pay_frequency exists');
select has_column('public', 'side_jobs', 'pay_day_1', 'side_jobs.pay_day_1 exists');
select has_column('public', 'side_jobs', 'pay_day_2', 'side_jobs.pay_day_2 exists');
select has_column('public', 'side_jobs', 'pay_weekday', 'side_jobs.pay_weekday exists');
select has_column('public', 'side_jobs', 'pay_in_arrears', 'side_jobs.pay_in_arrears exists');
select has_column('public', 'side_jobs', 'currency', 'side_jobs.currency exists');
select has_column('public', 'side_jobs', 'is_active', 'side_jobs.is_active exists');
select has_column('public', 'side_job_entries', 'expected_pay_date', 'side_job_entries.expected_pay_date exists');
select has_column('public', 'monthly_balances', 'extras_wave1_income', 'monthly_balances.extras_wave1_income exists');
select has_column('public', 'monthly_balances', 'extras_wave2_income', 'monthly_balances.extras_wave2_income exists');

insert into public.side_jobs
  (id, user_id, name, client, rate_type, default_rate, pay_frequency, pay_day_1, pay_day_2, pay_weekday, pay_in_arrears, currency, is_active)
values
  ('60000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-00000000000a',
   'Freelance QA', 'Acme', 'hourly', 12000.00, 'biweekly', 1, 16, null, true, 'ARS', true);

insert into public.side_job_entries
  (id, side_job_id, user_id, entry_date, expected_pay_date, hours, amount, description, currency, collected)
values
  ('61000000-0000-0000-0000-000000000001', '60000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-00000000000a',
   '2026-03-10', '2026-03-16', 2.00, 24000.00, 'Regression suite', 'ARS', true);

insert into public.monthly_balances
  (user_id, year, month, space_id, expected_salary, q1_income, q2_income, extras_income, extras_wave1_income, extras_wave2_income)
values
  ('a0000000-0000-0000-0000-00000000000a', 2026, 3, '50000000-0000-0000-0000-000000000001',
   1024000.00, 500000.00, 500000.00, 24000.00, 10000.00, 14000.00);

select throws_ok(
  $$ insert into public.side_jobs (user_id, name, pay_frequency)
     values ('a0000000-0000-0000-0000-00000000000a', 'Bad freq', 'daily') $$,
  '23514', null, 'side_jobs rejects invalid pay_frequency'
);
select throws_ok(
  $$ insert into public.side_jobs (user_id, name, pay_weekday)
     values ('a0000000-0000-0000-0000-00000000000a', 'Bad weekday', 7) $$,
  '23514', null, 'side_jobs rejects pay_weekday outside 0..6'
);

-- Owner (alice) reads her own side_jobs, side_job_entries, and monthly_balances wave columns
select pg_temp.act_as('a0000000-0000-0000-0000-00000000000a', 'alice@example.com');
select is(
  (select pay_frequency from public.side_jobs where id = '60000000-0000-0000-0000-000000000001'),
  'biweekly', 'alice reads her side_jobs pay_frequency'
);
select is(
  (select expected_pay_date from public.side_job_entries where id = '61000000-0000-0000-0000-000000000001'),
  '2026-03-16'::date, 'alice reads her side_job_entries expected_pay_date'
);
select is(
  (select extras_wave1_income + extras_wave2_income from public.monthly_balances
   where user_id = 'a0000000-0000-0000-0000-00000000000a' and year = 2026 and month = 3),
  24000.00::numeric, 'alice reads her monthly_balances extras wave split'
);

-- Shared space member (carol) cannot read alice's side_jobs/entries, but CAN read shared monthly_balances wave columns
reset role; select pg_temp.act_as('c0000000-0000-0000-0000-00000000000c', 'carol@example.com');
select is(
  (select count(*)::int from public.side_jobs where user_id = 'a0000000-0000-0000-0000-00000000000a'),
  0, 'carol (shared space viewer) cannot read alice''s side_jobs'
);
select is(
  (select count(*)::int from public.side_job_entries where user_id = 'a0000000-0000-0000-0000-00000000000a'),
  0, 'carol (shared space viewer) cannot read alice''s side_job_entries'
);
select is(
  (select extras_wave1_income from public.monthly_balances
   where user_id = 'a0000000-0000-0000-0000-00000000000a' and year = 2026 and month = 3),
  10000.00::numeric, 'carol (shared space viewer) reads alice''s shared extras_wave1_income'
);
select is(
  (select extras_wave2_income from public.monthly_balances
   where user_id = 'a0000000-0000-0000-0000-00000000000a' and year = 2026 and month = 3),
  14000.00::numeric, 'carol (shared space viewer) reads alice''s shared extras_wave2_income'
);
select lives_ok(
  $$ update public.monthly_balances set extras_wave1_income = 999999
     where user_id = 'a0000000-0000-0000-0000-00000000000a' and year = 2026 and month = 3 $$,
  'carol updating alice''s shared monthly_balances is a silent no-op'
);

-- Unrelated tenant (eve) is completely isolated from alice's side_jobs, entries, and monthly_balances
reset role; select pg_temp.act_as('e0000000-0000-0000-0000-00000000000e', 'eve@example.com');
select is(
  (select count(*)::int from public.side_jobs where user_id = 'a0000000-0000-0000-0000-00000000000a'),
  0, 'eve cannot read alice''s side_jobs'
);
select is(
  (select count(*)::int from public.side_job_entries where user_id = 'a0000000-0000-0000-0000-00000000000a'),
  0, 'eve cannot read alice''s side_job_entries'
);
select is(
  (select count(*)::int from public.monthly_balances where user_id = 'a0000000-0000-0000-0000-00000000000a'),
  0, 'eve cannot read alice''s monthly_balances'
);
select throws_ok(
  $$ insert into public.side_jobs (user_id, name, pay_frequency)
     values ('a0000000-0000-0000-0000-00000000000a', 'Injected job', 'weekly') $$,
  '42501', null, 'eve cannot insert side_jobs owned by alice'
);
select throws_ok(
  $$ insert into public.side_job_entries (side_job_id, user_id, amount, expected_pay_date)
     values ('60000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-00000000000a', 100, '2026-03-16') $$,
  '42501', null, 'eve cannot insert side_job_entries owned by alice'
);

reset role;
select is(
  (select extras_wave1_income from public.monthly_balances
   where user_id = 'a0000000-0000-0000-0000-00000000000a' and year = 2026 and month = 3),
  10000.00::numeric, 'alice''s shared monthly_balances extras_wave1_income remained unchanged after carol''s update attempt'
);

-- 9. Per-month carry-over override (0027): column, JSON object check constraint, and profile RLS
select has_column('public', 'profiles', 'carry_over_by_month', 'profiles.carry_over_by_month exists');

select throws_ok(
  $$ update public.profiles set carry_over_by_month = '[1, 2]'::jsonb
     where id = 'a0000000-0000-0000-0000-00000000000a' $$,
  '23514', null, 'profiles.carry_over_by_month rejects JSON arrays'
);
select throws_ok(
  $$ update public.profiles set carry_over_by_month = '123'::jsonb
     where id = 'a0000000-0000-0000-0000-00000000000a' $$,
  '23514', null, 'profiles.carry_over_by_month rejects JSON scalars'
);

-- Owner (alice) can update and read her own carry_over_by_month
select pg_temp.act_as('a0000000-0000-0000-0000-00000000000a', 'alice@example.com');
select lives_ok(
  $$ update public.profiles set carry_over_by_month = '{"2026-12": 15000.5}'::jsonb
     where id = 'a0000000-0000-0000-0000-00000000000a' $$,
  'alice can update her own carry_over_by_month'
);
select is(
  (select (carry_over_by_month ->> '2026-12')::numeric from public.profiles
   where id = 'a0000000-0000-0000-0000-00000000000a'),
  15000.5::numeric, 'alice can read her updated carry_over_by_month'
);

-- Unrelated tenant (eve) cannot read or update alice's profile
reset role; select pg_temp.act_as('e0000000-0000-0000-0000-00000000000e', 'eve@example.com');
select is(
  (select count(*)::int from public.profiles where id = 'a0000000-0000-0000-0000-00000000000a'),
  0, 'eve cannot read alice''s profile'
);
select lives_ok(
  $$ update public.profiles set carry_over_by_month = '{"2026-12": 999999}'::jsonb
     where id = 'a0000000-0000-0000-0000-00000000000a' $$,
  'eve updating alice''s carry_over_by_month is a silent no-op'
);

-- Shared space member (bob, editor) cannot update alice's profile
reset role; select pg_temp.act_as('b0000000-0000-0000-0000-00000000000b', 'bob@example.com');
select lives_ok(
  $$ update public.profiles set carry_over_by_month = '{"2026-12": 888888}'::jsonb
     where id = 'a0000000-0000-0000-0000-00000000000a' $$,
  'bob (shared space editor) updating alice''s carry_over_by_month is a silent no-op'
);

reset role;
select is(
  (select carry_over_by_month from public.profiles
   where id = 'a0000000-0000-0000-0000-00000000000a'),
  '{"2026-12": 15000.5}'::jsonb, 'alice''s carry_over_by_month is unchanged after eve''s and bob''s update attempts'
);

select * from finish();
rollback;
