-- 0003_functions_and_views.sql
-- Installment generation, payment tracking, and salary/expense summary views

-- 1. Generate installments automatically when an expense_plan is inserted
create or replace function public.generate_installments_for_plan()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
declare
  i smallint;
  offset_months integer;
  target_year smallint;
  target_month smallint;
begin
  for i in new.start_installment..new.total_installments loop
    offset_months := (i - new.start_installment);
    target_year := new.start_year + ((new.start_month - 1 + offset_months) / 12);
    target_month := ((new.start_month - 1 + offset_months) % 12) + 1;

    insert into public.expense_installments (
      plan_id,
      user_id,
      payment_method_id,
      year,
      month,
      installment_number,
      amount,
      is_paid
    ) values (
      new.id,
      new.user_id,
      new.payment_method_id,
      target_year,
      target_month,
      i,
      new.installment_amount,
      false
    );
  end loop;

  return new;
end;
$$;

create trigger trg_generate_installments
  after insert on public.expense_plans
  for each row execute function public.generate_installments_for_plan();

-- 2. Maintain paid_at timestamp automatically
create or replace function public.sync_installment_paid_at()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
begin
  if new.is_paid and not old.is_paid then
    new.paid_at := now();
  elsif not new.is_paid and old.is_paid then
    new.paid_at := null;
  end if;
  return new;
end;
$$;

create trigger trg_sync_installment_paid_at
  before update on public.expense_installments
  for each row execute function public.sync_installment_paid_at();

-- 3. Batch mark all installments for a card in a month as paid/unpaid
create or replace function public.mark_card_month_paid(
  p_year smallint,
  p_month smallint,
  p_payment_method_id uuid,
  p_is_paid boolean
)
returns integer
language plpgsql
security invoker
set search_path = public
as $$
declare
  updated_count integer;
begin
  update public.expense_installments
  set is_paid = p_is_paid
  where user_id = (select auth.uid())
    and year = p_year
    and month = p_month
    and payment_method_id = p_payment_method_id;

  get diagnostics updated_count = row_count;
  return updated_count;
end;
$$;

-- 4. View: Monthly card summary ordered by card due_day
create or replace view public.v_monthly_card_summary
with (security_invoker = true) as
select
  ei.user_id,
  ei.year,
  ei.month,
  pm.id as payment_method_id,
  pm.name as payment_method_name,
  pm.due_day,
  pm.closing_day,
  pm.color_hex,
  count(ei.id) as item_count,
  coalesce(sum(ei.amount), 0)::numeric(12, 2) as total_amount,
  coalesce(sum(case when ei.is_paid then ei.amount else 0 end), 0)::numeric(12, 2) as paid_amount,
  coalesce(sum(case when not ei.is_paid then ei.amount else 0 end), 0)::numeric(12, 2) as remaining_amount
from public.expense_installments ei
join public.payment_methods pm on pm.id = ei.payment_method_id
group by ei.user_id, ei.year, ei.month, pm.id, pm.name, pm.due_day, pm.closing_day, pm.color_hex
order by pm.due_day asc, pm.name asc;

create trigger trg_sync_allocation_paid_at
  before update on public.payment_allocations
  for each row execute function public.sync_installment_paid_at();

-- 5. View: Planned payments grouped by configurable pay day (e.g. 1st vs 15th)
create or replace view public.v_payment_schedule_summary
with (security_invoker = true) as
select
  pa.user_id,
  pa.year,
  pa.month,
  pa.planned_pay_day,
  coalesce(sum(pa.allocated_amount), 0)::numeric(12, 2) as total_allocated,
  coalesce(sum(case when pa.is_paid then pa.allocated_amount else 0 end), 0)::numeric(12, 2) as paid_allocated,
  coalesce(sum(case when not pa.is_paid then pa.allocated_amount else 0 end), 0)::numeric(12, 2) as pending_allocated
from public.payment_allocations pa
group by pa.user_id, pa.year, pa.month, pa.planned_pay_day
order by pa.planned_pay_day asc;

-- 5. View: Work month salary summary (matches Horas laburo Quincena 1 & 2)
create or replace view public.v_work_month_summary
with (security_invoker = true) as
select
  wm.id as work_month_id,
  wm.user_id,
  wm.year,
  wm.month,
  wm.hourly_rate,
  wm.monotributo_amount,
  wm.monotributo_quincena,
  wm.q1_extras,
  wm.q2_extras,
  coalesce(sum(case when extract(day from we.work_date) <= 15 then we.hours_worked else 0 end), 0)::numeric(8, 2) as q1_hours,
  coalesce(sum(case when extract(day from we.work_date) > 15 then we.hours_worked else 0 end), 0)::numeric(8, 2) as q2_hours,
  (coalesce(sum(case when extract(day from we.work_date) <= 15 then we.hours_worked else 0 end), 0) * wm.hourly_rate)::numeric(12, 2) as q1_pay,
  (coalesce(sum(case when extract(day from we.work_date) > 15 then we.hours_worked else 0 end), 0) * wm.hourly_rate)::numeric(12, 2) as q2_pay,
  ((coalesce(sum(case when extract(day from we.work_date) <= 15 then we.hours_worked else 0 end), 0) * wm.hourly_rate)
    + case when wm.monotributo_quincena = 1 then wm.monotributo_amount else 0 end)::numeric(12, 2) as q1_to_invoice,
  ((coalesce(sum(case when extract(day from we.work_date) > 15 then we.hours_worked else 0 end), 0) * wm.hourly_rate)
    + case when wm.monotributo_quincena = 2 then wm.monotributo_amount else 0 end)::numeric(12, 2) as q2_to_invoice,
  ((coalesce(sum(case when extract(day from we.work_date) <= 15 then we.hours_worked else 0 end), 0) * wm.hourly_rate) + wm.q1_extras)::numeric(12, 2) as q1_total,
  ((coalesce(sum(case when extract(day from we.work_date) > 15 then we.hours_worked else 0 end), 0) * wm.hourly_rate) + wm.q2_extras)::numeric(12, 2) as q2_total,
  ((coalesce(sum(we.hours_worked), 0) * wm.hourly_rate) + wm.q1_extras + wm.q2_extras)::numeric(12, 2) as month_total
from public.work_months wm
left join public.work_entries we on we.work_month_id = wm.id
group by wm.id;
