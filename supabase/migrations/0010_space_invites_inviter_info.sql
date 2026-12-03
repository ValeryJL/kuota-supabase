-- 0010_space_invites_inviter_info.sql
-- Store inviter_name and inviter_email on space_invites and allow invited/accepted members to read the space.

alter table public.space_invites
  add column if not exists inviter_name text not null default '',
  add column if not exists inviter_email text not null default '';

create policy "payment_spaces_invited_read"
  on public.payment_spaces for select
  using (
    exists (
      select 1
      from public.space_invites si
      where si.space_id = id
        and si.status in ('pending', 'accepted')
        and lower(si.invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), ''))
    )
  );
