-- 0016_expense_plans_ended_at.sql
-- Persist ended_at_key (YYYY-MM) on expense_plans so fixed expenses have start and end dates
-- just like income_items (monotributo): active from start_year/start_month onward until ended_at_key.

alter table public.expense_plans
  add column if not exists ended_at_key text;
