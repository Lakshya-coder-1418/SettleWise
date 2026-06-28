-- FIXED RLS POLICIES FOR GROUP INVITATIONS & MEMBERS
-- Applied on 2026-06-27 to resolve "Failed to join group" errors and identity swap issues.

-- 1. GROUP MEMBERS: Allow users to join as themselves (Stable Logic)
DROP POLICY IF EXISTS "group_members_insert_stable" ON public.group_members;
CREATE POLICY "group_members_insert_stable" ON public.group_members
  FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = user_id);

-- 2. GROUP INVITATIONS: Allow updating 'used' status
DROP POLICY IF EXISTS "invitations_update_stable" ON public.group_invitations;
CREATE POLICY "invitations_update_stable" ON public.group_invitations
  FOR UPDATE TO authenticated
  USING (true) 
  WITH CHECK (true);

-- 3. GROUPS: Visibility for members
DROP POLICY IF EXISTS "groups_select_stable" ON public.groups;
CREATE POLICY "groups_select_stable" ON public.groups
  FOR SELECT TO authenticated
  USING (
    created_by = auth.uid() OR 
    id IN (SELECT group_id FROM group_members WHERE user_id = auth.uid())
  );

-- 4. PROFILES: Publicly readable for display
DROP POLICY IF EXISTS "profiles_select_stable" ON public.profiles;
CREATE POLICY "profiles_select_stable" ON public.profiles
  FOR SELECT USING (true);
