-- 0013_fix_payment_spaces_rls.sql
-- Fix unqualified `id` inside subquery (was resolving to si.id instead of payment_spaces.id).

drop policy if exists "payment_spaces_invited_read" on public.payment_spaces;

create policy "payment_spaces_invited_read"
  on public.payment_spaces for select
  using (
    exists (
      select 1
      from public.space_invites si
      where si.space_id = payment_spaces.id
        and si.status in ('pending', 'accepted')
        and lower(si.invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), ''))
    )
  );
