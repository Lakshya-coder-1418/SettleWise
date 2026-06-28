-- Enable RLS safely on the existing FlowFinesse tables.
-- This migration is idempotent and does not delete or recreate user data.

SET search_path = public;

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, name, email)
  VALUES (
    NEW.id,
    COALESCE(
      NULLIF(TRIM(NEW.raw_user_meta_data ->> 'full_name'), ''),
      NULLIF(TRIM(NEW.raw_user_meta_data ->> 'name'), ''),
      split_part(COALESCE(NEW.email, 'user'), '@', 1)
    ),
    NEW.email
  )
  ON CONFLICT (id) DO UPDATE
  SET
    name = CASE
      WHEN public.profiles.name = split_part(public.profiles.email, '@', 1)
        THEN EXCLUDED.name
      ELSE public.profiles.name
    END,
    email = EXCLUDED.email,
    updated_at = NOW();

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT OR UPDATE OF email, raw_user_meta_data
  ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

INSERT INTO public.profiles (id, name, email)
SELECT
  users.id,
  COALESCE(
    NULLIF(TRIM(users.raw_user_meta_data ->> 'full_name'), ''),
    NULLIF(TRIM(users.raw_user_meta_data ->> 'name'), ''),
    split_part(COALESCE(users.email, 'user'), '@', 1)
  ),
  users.email
FROM auth.users AS users
WHERE users.email IS NOT NULL
ON CONFLICT (id) DO UPDATE
SET
  name = CASE
    WHEN public.profiles.name = split_part(public.profiles.email, '@', 1)
      THEN EXCLUDED.name
    ELSE public.profiles.name
  END,
  email = EXCLUDED.email,
  updated_at = NOW();

CREATE OR REPLACE FUNCTION public.is_group_member(target_group_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
STABLE
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.group_members
    WHERE group_id = target_group_id
      AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.is_group_admin(target_group_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
STABLE
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.group_members
    WHERE group_id = target_group_id
      AND user_id = auth.uid()
      AND role = 'admin'
  );
$$;

REVOKE ALL ON FUNCTION public.is_group_member(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.is_group_admin(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_group_member(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_group_admin(UUID) TO authenticated;

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expense_splits ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE
  policy_row RECORD;
BEGIN
  FOR policy_row IN
    SELECT schemaname, tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN (
        'profiles',
        'groups',
        'group_members',
        'expenses',
        'expense_splits',
        'group_invitations',
        'notifications'
      )
  LOOP
    EXECUTE format(
      'DROP POLICY IF EXISTS %I ON %I.%I',
      policy_row.policyname,
      policy_row.schemaname,
      policy_row.tablename
    );
  END LOOP;
END
$$;

DROP POLICY IF EXISTS "profiles_select_authenticated" ON public.profiles;
DROP POLICY IF EXISTS "profiles_insert_self" ON public.profiles;
DROP POLICY IF EXISTS "profiles_update_self" ON public.profiles;
CREATE POLICY "profiles_select_authenticated" ON public.profiles
  FOR SELECT TO authenticated USING (true);
CREATE POLICY "profiles_insert_self" ON public.profiles
  FOR INSERT TO authenticated WITH CHECK (id = auth.uid());
CREATE POLICY "profiles_update_self" ON public.profiles
  FOR UPDATE TO authenticated USING (id = auth.uid()) WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS "groups_select_members" ON public.groups;
DROP POLICY IF EXISTS "groups_insert_creator" ON public.groups;
DROP POLICY IF EXISTS "groups_update_admins" ON public.groups;
DROP POLICY IF EXISTS "groups_delete_admins" ON public.groups;
CREATE POLICY "groups_select_members" ON public.groups
  FOR SELECT TO authenticated
  USING (created_by = auth.uid() OR public.is_group_member(id));
CREATE POLICY "groups_insert_creator" ON public.groups
  FOR INSERT TO authenticated WITH CHECK (created_by = auth.uid());
CREATE POLICY "groups_update_admins" ON public.groups
  FOR UPDATE TO authenticated
  USING (created_by = auth.uid() OR public.is_group_admin(id))
  WITH CHECK (created_by = auth.uid() OR public.is_group_admin(id));
CREATE POLICY "groups_delete_admins" ON public.groups
  FOR DELETE TO authenticated
  USING (created_by = auth.uid() OR public.is_group_admin(id));

DROP POLICY IF EXISTS "members_select_group_members" ON public.group_members;
DROP POLICY IF EXISTS "members_insert_creator_admin_or_self" ON public.group_members;
DROP POLICY IF EXISTS "Allow users to join groups" ON public.group_members;
DROP POLICY IF EXISTS "Users can join groups" ON public.group_members;
DROP POLICY IF EXISTS "members_update_admins" ON public.group_members;
DROP POLICY IF EXISTS "members_delete_admins_or_self" ON public.group_members;
CREATE POLICY "members_select_group_members" ON public.group_members
  FOR SELECT TO authenticated
  USING (
    user_id = auth.uid()
    OR public.is_group_member(group_id)
    OR EXISTS (
      SELECT 1 FROM public.groups
      WHERE groups.id = group_members.group_id
        AND groups.created_by = auth.uid()
    )
  );
-- NOTE: This policy uses no helper functions.
-- A user may insert themselves (user_id = auth.uid()) only when:
--   (a) they created the group, OR
--   (b) they have a valid, unexpired, unused invitation for their email.
CREATE POLICY "group_members_insert" ON public.group_members
  FOR INSERT TO authenticated
  WITH CHECK (
    user_id = auth.uid()
    AND (
      EXISTS (
        SELECT 1 FROM public.groups
        WHERE groups.id = group_members.group_id
          AND groups.created_by = auth.uid()
      )
      OR
      EXISTS (
        SELECT 1 FROM public.group_invitations
        WHERE group_invitations.group_id = group_members.group_id
          AND lower(group_invitations.email) = lower(auth.jwt() ->> 'email')
          AND group_invitations.used = FALSE
          AND group_invitations.expires_at > NOW()
      )
    )
  );
CREATE POLICY "members_update_admins" ON public.group_members
  FOR UPDATE TO authenticated
  USING (public.is_group_admin(group_id))
  WITH CHECK (public.is_group_admin(group_id));
CREATE POLICY "members_delete_admins_or_self" ON public.group_members
  FOR DELETE TO authenticated
  USING (user_id = auth.uid() OR public.is_group_admin(group_id));

DROP POLICY IF EXISTS "expenses_select_members" ON public.expenses;
DROP POLICY IF EXISTS "expenses_insert_members" ON public.expenses;
DROP POLICY IF EXISTS "expenses_update_payer_or_admin" ON public.expenses;
DROP POLICY IF EXISTS "expenses_delete_payer_or_admin" ON public.expenses;
CREATE POLICY "expenses_select_members" ON public.expenses
  FOR SELECT TO authenticated USING (public.is_group_member(group_id));
CREATE POLICY "expenses_insert_members" ON public.expenses
  FOR INSERT TO authenticated
  WITH CHECK (public.is_group_member(group_id) AND paid_by = auth.uid());
CREATE POLICY "expenses_update_payer_or_admin" ON public.expenses
  FOR UPDATE TO authenticated
  USING (paid_by = auth.uid() OR public.is_group_admin(group_id))
  WITH CHECK (public.is_group_member(group_id));
CREATE POLICY "expenses_delete_payer_or_admin" ON public.expenses
  FOR DELETE TO authenticated
  USING (paid_by = auth.uid() OR public.is_group_admin(group_id));

DROP POLICY IF EXISTS "splits_select_group_members" ON public.expense_splits;
DROP POLICY IF EXISTS "splits_insert_expense_creator" ON public.expense_splits;
DROP POLICY IF EXISTS "splits_update_expense_creator" ON public.expense_splits;
DROP POLICY IF EXISTS "splits_delete_expense_creator" ON public.expense_splits;
CREATE POLICY "splits_select_group_members" ON public.expense_splits
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.expenses
      WHERE expenses.id = expense_splits.expense_id
        AND public.is_group_member(expenses.group_id)
    )
  );
CREATE POLICY "splits_insert_expense_creator" ON public.expense_splits
  FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.expenses
      WHERE expenses.id = expense_splits.expense_id
        AND (expenses.paid_by = auth.uid() OR public.is_group_admin(expenses.group_id))
    )
  );
CREATE POLICY "splits_update_expense_creator" ON public.expense_splits
  FOR UPDATE TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.expenses
      WHERE expenses.id = expense_splits.expense_id
        AND (expenses.paid_by = auth.uid() OR public.is_group_admin(expenses.group_id))
    )
  );
CREATE POLICY "splits_delete_expense_creator" ON public.expense_splits
  FOR DELETE TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.expenses
      WHERE expenses.id = expense_splits.expense_id
        AND (expenses.paid_by = auth.uid() OR public.is_group_admin(expenses.group_id))
    )
  );

DROP POLICY IF EXISTS "invitations_select_recipient_or_members" ON public.group_invitations;
DROP POLICY IF EXISTS "invitations_insert_admins" ON public.group_invitations;
DROP POLICY IF EXISTS "invitations_update_recipient_or_admins" ON public.group_invitations;
DROP POLICY IF EXISTS "invitations_delete_admins" ON public.group_invitations;
CREATE POLICY "invitations_select_recipient_or_members" ON public.group_invitations
  FOR SELECT TO authenticated
  USING (
    lower(email) = lower(COALESCE(auth.jwt() ->> 'email', ''))
    OR public.is_group_member(group_id)
  );
CREATE POLICY "invitations_insert_admins" ON public.group_invitations
  FOR INSERT TO authenticated WITH CHECK (public.is_group_admin(group_id));
CREATE POLICY "invitations_update_recipient_or_admins" ON public.group_invitations
  FOR UPDATE TO authenticated
  USING (
    lower(email) = lower(COALESCE(auth.jwt() ->> 'email', ''))
    OR public.is_group_admin(group_id)
  );
CREATE POLICY "invitations_delete_admins" ON public.group_invitations
  FOR DELETE TO authenticated USING (public.is_group_admin(group_id));

DROP POLICY IF EXISTS "notifications_select_self" ON public.notifications;
DROP POLICY IF EXISTS "notifications_insert_authenticated" ON public.notifications;
DROP POLICY IF EXISTS "notifications_update_self" ON public.notifications;
DROP POLICY IF EXISTS "notifications_delete_self" ON public.notifications;
CREATE POLICY "notifications_select_self" ON public.notifications
  FOR SELECT TO authenticated USING (user_id = auth.uid());
CREATE POLICY "notifications_insert_authenticated" ON public.notifications
  FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid());
CREATE POLICY "notifications_update_self" ON public.notifications
  FOR UPDATE TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
CREATE POLICY "notifications_delete_self" ON public.notifications
  FOR DELETE TO authenticated USING (user_id = auth.uid());

REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon;
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
