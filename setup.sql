-- =============================================================================
-- SR_study_hub_for_student - signup trigger, roles and first admin
-- Run in Supabase SQL Editor AFTER your tables and RLS script exist.
-- ASSUMED columns (rename if yours differ):
--   roles(id, name)
--   users(id, email, role_id, is_active, is_blocked)
--   profiles(user_id, full_name)
-- =============================================================================

-- 1. Make sure the four roles exist
INSERT INTO public.roles (name)
SELECT v.name FROM (VALUES ('super_admin'), ('admin'), ('editor'), ('student')) AS v(name)
WHERE NOT EXISTS (SELECT 1 FROM public.roles r WHERE r.name = v.name);

-- 2. When someone verifies their email OTP for the first time, create their rows
--    (every new user becomes a 'student'; nobody can pick their own role)
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.users (id, email, role_id, is_active, is_blocked)
  VALUES (
    NEW.id,
    NEW.email,
    (SELECT id FROM public.roles WHERE name = 'student' LIMIT 1),
    TRUE,
    FALSE
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.profiles (user_id, full_name)
  VALUES (NEW.id, COALESCE(NEW.raw_user_meta_data ->> 'full_name', ''))
  ON CONFLICT DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- 3. Safer helper functions (fixed search_path)
CREATE OR REPLACE FUNCTION public.is_admin_user()
RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.users u JOIN public.roles r ON r.id = u.role_id
    WHERE u.id = auth.uid() AND u.is_active AND NOT u.is_blocked
      AND r.name IN ('super_admin', 'admin', 'editor')
  );
$$;

CREATE OR REPLACE FUNCTION public.is_super_admin_user()
RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.users u JOIN public.roles r ON r.id = u.role_id
    WHERE u.id = auth.uid() AND u.is_active AND NOT u.is_blocked
      AND r.name = 'super_admin'
  );
$$;

-- 4. Only a super admin may change users (stops an editor promoting themselves)
DROP POLICY IF EXISTS "Admins manage users" ON public.users;
CREATE POLICY "Super admins manage users" ON public.users
  FOR ALL USING (public.is_super_admin_user()) WITH CHECK (public.is_super_admin_user());

-- 5. FIRST ADMIN
--    Step A: open the website and sign in once with your email (verify the OTP).
--    Step B: put your email below and run only this statement.
UPDATE public.users
SET role_id = (SELECT id FROM public.roles WHERE name = 'super_admin' LIMIT 1)
WHERE email = 'YOUR_EMAIL_HERE';

-- Check:
-- SELECT u.email, r.name FROM public.users u JOIN public.roles r ON r.id = u.role_id;
