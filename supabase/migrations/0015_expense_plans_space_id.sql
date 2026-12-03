-- 0015_expense_plans_space_id.sql
-- Allow fixed expenses (even without a card) to belong to a shared payment_space.

alter table public.expense_plans
  add column if not exists space_id uuid references public.payment_spaces(id) on delete set null;

drop policy if exists "expense_plans_space_member_select" on public.expense_plans;
create policy "expense_plans_space_member_select"
  on public.expense_plans for select
  using (
    public.can_view_space(space_id)
    or exists (
      select 1 from public.payment_methods pm
      where pm.id = expense_plans.payment_method_id
        and public.can_view_space(pm.space_id)
    )
  );

drop policy if exists "expense_installments_space_member_select" on public.expense_installments;
create policy "expense_installments_space_member_select"
  on public.expense_installments for select
  using (
    exists (
      select 1 from public.expense_plans ep
      where ep.id = expense_installments.plan_id
        and public.can_view_space(ep.space_id)
    )
    or exists (
      select 1 from public.payment_methods pm
      where pm.id = expense_installments.payment_method_id
        and public.can_view_space(pm.space_id)
    )
  );
