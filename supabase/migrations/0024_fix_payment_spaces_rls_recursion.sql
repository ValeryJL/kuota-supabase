-- 0024_fix_payment_spaces_rls_recursion.sql
-- Break RLS recursion between payment_spaces (payment_spaces_invited_read)
-- and space_invites (space_invites_inviter_manage) using a SECURITY DEFINER owner check.

create or replace function public.is_space_owner(p_space_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select p_space_id is not null and exists (
    select 1 from public.payment_spaces ps
    where ps.id = p_space_id
      and ps.owner_id = (select auth.uid())
  );
$$;

revoke all on function public.is_space_owner(uuid) from public, anon;

drop policy if exists "space_invites_inviter_manage" on public.space_invites;
create policy "space_invites_inviter_manage"
  on public.space_invites for all
  to authenticated
  using (
    inviter_id = (select auth.uid())
    and public.is_space_owner(space_id)
  )
  with check (
    inviter_id = (select auth.uid())
    and public.is_space_owner(space_id)
  );
