-- 0014_space_owner_see_member_cards.sql
-- Allow space owners (not only invited members) to view cards and expenses added by other members to their shared space.

create or replace function public.can_view_space(p_space_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select p_space_id is not null and (
    exists (
      select 1 from public.payment_spaces ps
      where ps.id = p_space_id
        and ps.owner_id = (select auth.uid())
    )
    or exists (
      select 1 from public.space_invites si
      where si.space_id = p_space_id
        and si.status = 'accepted'
        and lower(si.invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), ''))
    )
  );
$$;

drop policy if exists "payment_methods_space_member_select" on public.payment_methods;
create policy "payment_methods_space_member_select"
  on public.payment_methods for select
  using (public.can_view_space(space_id));

drop policy if exists "expense_plans_space_member_select" on public.expense_plans;
create policy "expense_plans_space_member_select"
  on public.expense_plans for select
  using (
    exists (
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
      select 1 from public.payment_methods pm
      where pm.id = expense_installments.payment_method_id
        and public.can_view_space(pm.space_id)
    )
  );
