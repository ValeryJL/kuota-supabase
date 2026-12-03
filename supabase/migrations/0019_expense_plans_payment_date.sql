-- 0019_expense_plans_payment_date.sql
-- Allow assigning an expense plan (especially Sin tarjeta / no-card expenses) to a specific payment_date.

alter table public.expense_plans
  add column if not exists payment_date_id uuid references public.payment_dates(id) on delete set null;
