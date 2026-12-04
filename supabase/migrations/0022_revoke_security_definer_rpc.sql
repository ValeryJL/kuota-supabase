-- 0022_revoke_security_definer_rpc.sql
-- Revoke unnecessary EXECUTE privileges on SECURITY DEFINER helper/trigger functions
-- from anon/PUBLIC (and from authenticated for trigger-only functions).

revoke all on function public.can_edit_space(uuid) from public, anon;
revoke all on function public.can_view_space(uuid) from public, anon;
revoke all on function public.is_household_member(uuid) from public, anon;

revoke all on function public.guard_installment_owner_immutable() from public, anon, authenticated;
revoke all on function public.guard_space_invite_recipient_update() from public, anon, authenticated;
revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.handle_new_user_profile() from public, anon, authenticated;
revoke all on function public.record_audit_log() from public, anon, authenticated;
