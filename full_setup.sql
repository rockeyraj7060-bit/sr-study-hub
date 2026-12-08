-- SR_study_hub_for_student: ONE script that creates everything the website needs.
-- Run it once in Supabase > SQL Editor > New query > Run.
-- (Use this instead of setup.sql if you do not have your own tables yet.)

-- 1. Tables
CREATE TABLE IF NOT EXISTS public.roles (
  id   SERIAL PRIMARY KEY,
  name TEXT UNIQUE NOT NULL
);

CREATE TABLE IF NOT EXISTS public.users (
  id         UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email      TEXT,
  role_id    INT REFERENCES public.roles(id),
  is_active  BOOLEAN NOT NULL DEFAULT TRUE,
  is_blocked BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.profiles (
  user_id    UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name  TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.study_materials (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title       TEXT NOT NULL,
  description TEXT,
  file_url    TEXT,
  status      TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published')),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO public.roles (name)
SELECT v.name FROM (VALUES ('super_admin'), ('admin'), ('editor'), ('student')) AS v(name)
WHERE NOT EXISTS (SELECT 1 FROM public.roles r WHERE r.name = v.name);

-- 2. Helper functions (fixed search_path)
CREATE OR REPLACE FUNCTION public.is_admin_user()
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.users u JOIN public.roles r ON r.id = u.role_id
    WHERE u.id = auth.uid() AND u.is_active AND NOT u.is_blocked
      AND r.name IN ('super_admin', 'admin', 'editor'));
$$;

CREATE OR REPLACE FUNCTION public.is_super_admin_user()
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.users u JOIN public.roles r ON r.id = u.role_id
    WHERE u.id = auth.uid() AND u.is_active AND NOT u.is_blocked
      AND r.name = 'super_admin');
$$;

-- 3. Row Level Security
ALTER TABLE public.roles            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.users            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.study_materials  ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read roles" ON public.roles;
CREATE POLICY "Public read roles" ON public.roles FOR SELECT USING (TRUE);
DROP POLICY IF EXISTS "Super admins manage roles" ON public.roles;
CREATE POLICY "Super admins manage roles" ON public.roles FOR ALL
  USING (public.is_super_admin_user()) WITH CHECK (public.is_super_admin_user());

DROP POLICY IF EXISTS "Read own user row" ON public.users;
CREATE POLICY "Read own user row" ON public.users FOR SELECT
  USING ((SELECT auth.uid()) = id OR public.is_admin_user());
DROP POLICY IF EXISTS "Super admins manage users" ON public.users;
CREATE POLICY "Super admins manage users" ON public.users FOR ALL
  USING (public.is_super_admin_user()) WITH CHECK (public.is_super_admin_user());

DROP POLICY IF EXISTS "Read own profile" ON public.profiles;
CREATE POLICY "Read own profile" ON public.profiles FOR SELECT
  USING ((SELECT auth.uid()) = user_id OR public.is_admin_user());
DROP POLICY IF EXISTS "Update own profile" ON public.profiles;
CREATE POLICY "Update own profile" ON public.profiles FOR UPDATE
  USING ((SELECT auth.uid()) = user_id) WITH CHECK ((SELECT auth.uid()) = user_id);
DROP POLICY IF EXISTS "Admins manage profiles" ON public.profiles;
CREATE POLICY "Admins manage profiles" ON public.profiles FOR ALL
  USING (public.is_admin_user()) WITH CHECK (public.is_admin_user());

DROP POLICY IF EXISTS "Public read published materials" ON public.study_materials;
CREATE POLICY "Public read published materials" ON public.study_materials FOR SELECT
  USING (status = 'published' OR public.is_admin_user());
DROP POLICY IF EXISTS "Admins manage materials" ON public.study_materials;
CREATE POLICY "Admins manage materials" ON public.study_materials FOR ALL
  USING (public.is_admin_user()) WITH CHECK (public.is_admin_user());

-- 4. New auth users automatically become 'student' (nobody picks their own role)
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO public.users (id, email, role_id)
  VALUES (NEW.id, NEW.email, (SELECT id FROM public.roles WHERE name = 'student'))
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.profiles (user_id, full_name)
  VALUES (NEW.id, COALESCE(NEW.raw_user_meta_data ->> 'full_name', ''))
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- 5. LATER, after you add your admin user (Authentication > Users > Add user):
--    put your email below and run ONLY this statement.
-- UPDATE public.users
-- SET role_id = (SELECT id FROM public.roles WHERE name = 'super_admin')
-- WHERE email = 'YOUR_EMAIL_HERE';
