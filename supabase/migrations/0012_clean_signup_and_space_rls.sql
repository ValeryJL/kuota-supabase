-- 0012_clean_signup_and_space_rls.sql
-- 1. Stop auto-creating 8 hardcoded payment_methods on new user signup.
-- 2. Allow accepted space members to read/update shared cards and their expenses.

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, privacy_accepted, privacy_accepted_at)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    coalesce((new.raw_user_meta_data->>'privacy_accepted')::boolean, false),
    case
      when coalesce((new.raw_user_meta_data->>'privacy_accepted')::boolean, false) then now()
      else null
    end
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

create policy "payment_methods_space_member_select"
  on public.payment_methods for select
  using (
    space_id is not null and exists (
      select 1 from public.space_invites si
      where si.space_id = payment_methods.space_id
        and si.status = 'accepted'
        and lower(si.invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), ''))
    )
  );

create policy "expense_plans_space_member_select"
  on public.expense_plans for select
  using (
    exists (
      select 1
      from public.payment_methods pm
      join public.space_invites si on si.space_id = pm.space_id
      where pm.id = expense_plans.payment_method_id
        and si.status = 'accepted'
        and lower(si.invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), ''))
    )
  );

create policy "expense_installments_space_member_select"
  on public.expense_installments for select
  using (
    exists (
      select 1
      from public.payment_methods pm
      join public.space_invites si on si.space_id = pm.space_id
      where pm.id = expense_installments.payment_method_id
        and si.status = 'accepted'
        and lower(si.invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), ''))
    )
  );
