-- 0025: Share quincena salary breakdown, payment dates, and member profile names across shared spaces

ALTER TABLE public.monthly_balances
  ADD COLUMN IF NOT EXISTS q1_income numeric(14,2) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS q2_income numeric(14,2) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS extras_income numeric(14,2) NOT NULL DEFAULT 0;

CREATE OR REPLACE FUNCTION public.shares_space_with(p_other_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE SECURITY DEFINER
SET search_path TO 'public', 'auth'
AS $$
  SELECT p_other_user_id IS NOT NULL AND EXISTS (
    SELECT 1
    FROM public.payment_spaces ps
    WHERE ps.space_type <> 'personal'
      AND public.can_view_space(ps.id)
      AND (
        ps.owner_id = p_other_user_id
        OR EXISTS (
          SELECT 1
          FROM public.space_invites si
          JOIN auth.users au ON lower(au.email) = lower(si.invited_email)
          WHERE si.space_id = ps.id
            AND si.status = 'accepted'
            AND au.id = p_other_user_id
        )
      )
  );
$$;

REVOKE ALL ON FUNCTION public.shares_space_with(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.shares_space_with(uuid) TO authenticated;

DROP POLICY IF EXISTS payment_dates_space_member_select ON public.payment_dates;
CREATE POLICY payment_dates_space_member_select ON public.payment_dates
  FOR SELECT TO authenticated
  USING (public.shares_space_with(user_id));

DROP POLICY IF EXISTS payment_date_cards_space_member_select ON public.payment_date_cards;
CREATE POLICY payment_date_cards_space_member_select ON public.payment_date_cards
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.payment_dates pd
      WHERE pd.id = payment_date_cards.payment_date_id
        AND public.shares_space_with(pd.user_id)
    )
  );

DROP POLICY IF EXISTS profiles_space_member_select ON public.profiles;
CREATE POLICY profiles_space_member_select ON public.profiles
  FOR SELECT TO authenticated
  USING (public.shares_space_with(id));
