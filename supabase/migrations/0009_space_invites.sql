-- 0009_space_invites.sql
-- Email-based invitations for shared payment spaces (supports unregistered emails and pending acceptance).

create table if not exists public.space_invites (
  id uuid primary key default gen_random_uuid(),
  space_id uuid not null references public.payment_spaces(id) on delete cascade,
  inviter_id uuid not null references public.profiles(id) on delete cascade,
  invited_email text not null,
  role text not null default 'editor' check (role in ('editor', 'viewer')),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  unique (space_id, invited_email)
);

alter table public.space_invites enable row level security;

create policy "space_invites_inviter_manage"
  on public.space_invites for all
  using (inviter_id = (select auth.uid()))
  with check (inviter_id = (select auth.uid()));

create policy "space_invites_recipient_read_and_respond"
  on public.space_invites for select
  using (lower(invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), '')));

create policy "space_invites_recipient_update"
  on public.space_invites for update
  using (lower(invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), '')))
  with check (lower(invited_email) = lower(coalesce((select auth.jwt() ->> 'email'), '')));
