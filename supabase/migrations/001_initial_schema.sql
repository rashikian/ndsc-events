-- Notre Dame Science Club (NDSC) Event & Festival Platform
-- Supabase PostgreSQL Migration: 001_initial_schema.sql
-- Apply via: supabase db push  OR  psql "$DATABASE_URL" -f supabase/migrations/001_initial_schema.sql

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE TABLE IF NOT EXISTS public.festivals (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug TEXT NOT NULL UNIQUE,
  title TEXT NOT NULL,
  subtitle TEXT NOT NULL DEFAULT '',
  edition_year INTEGER NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('upcoming', 'open', 'active', 'archived')) DEFAULT 'upcoming',
  start_date TEXT NOT NULL DEFAULT '',
  end_date TEXT NOT NULL DEFAULT '',
  venue TEXT NOT NULL DEFAULT 'Notre Dame College Campus, Dhaka',
  hero_headline TEXT NOT NULL,
  hero_summary TEXT NOT NULL,
  about_content TEXT NOT NULL,
  registration_notice TEXT NOT NULL DEFAULT '',
  payment_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  payment_instructions TEXT NOT NULL DEFAULT '',
  is_featured BOOLEAN NOT NULL DEFAULT FALSE,
  highlights_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  speakers_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  sponsors_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  faqs_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.competitions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  festival_id UUID NOT NULL REFERENCES public.festivals(id) ON DELETE CASCADE,
  slug TEXT NOT NULL,
  title TEXT NOT NULL,
  category TEXT NOT NULL,
  participation_type TEXT NOT NULL CHECK (participation_type IN ('individual', 'team')) DEFAULT 'individual',
  min_team_size INTEGER NOT NULL DEFAULT 1,
  max_team_size INTEGER NOT NULL DEFAULT 1,
  eligible_levels TEXT NOT NULL DEFAULT '',
  summary TEXT NOT NULL,
  rules_markdown TEXT NOT NULL DEFAULT '',
  venue TEXT NOT NULL DEFAULT '',
  event_date TEXT NOT NULL DEFAULT '',
  fee_bdt INTEGER NOT NULL DEFAULT 0,
  is_registration_open BOOLEAN NOT NULL DEFAULT TRUE,
  form_schema_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  sort_order INTEGER NOT NULL DEFAULT 0,
  UNIQUE (festival_id, slug)
);

CREATE TABLE IF NOT EXISTS public.registrations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reference_id TEXT NOT NULL UNIQUE,
  festival_id UUID NOT NULL REFERENCES public.festivals(id) ON DELETE CASCADE,
  competition_id UUID NOT NULL REFERENCES public.competitions(id) ON DELETE CASCADE,
  participation_type TEXT NOT NULL CHECK (participation_type IN ('individual', 'team')),
  participant_name TEXT NOT NULL,
  email TEXT NOT NULL,
  phone TEXT NOT NULL,
  institution TEXT NOT NULL,
  academic_level TEXT NOT NULL,
  team_name TEXT NOT NULL DEFAULT '',
  team_members_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  custom_answers_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  consent_accepted BOOLEAN NOT NULL DEFAULT TRUE,
  status TEXT NOT NULL CHECK (status IN ('pending', 'verified', 'waitlisted', 'cancelled')) DEFAULT 'pending',
  payment_status TEXT NOT NULL CHECK (payment_status IN ('not_required', 'pending', 'verified', 'waived')) DEFAULT 'not_required',
  payment_reference TEXT NOT NULL DEFAULT '',
  admin_notes TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_registrations_unique_email_comp
  ON public.registrations (festival_id, competition_id, LOWER(email))
  WHERE status <> 'cancelled';

CREATE TABLE IF NOT EXISTS public.schedules (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  festival_id UUID NOT NULL REFERENCES public.festivals(id) ON DELETE CASCADE,
  day_label TEXT NOT NULL,
  event_date TEXT NOT NULL DEFAULT '',
  start_time TEXT NOT NULL,
  end_time TEXT NOT NULL DEFAULT '',
  title TEXT NOT NULL,
  location TEXT NOT NULL DEFAULT '',
  competition_id UUID REFERENCES public.competitions(id) ON DELETE SET NULL,
  description TEXT NOT NULL DEFAULT '',
  sort_order INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS public.announcements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  festival_id UUID NOT NULL REFERENCES public.festivals(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  priority TEXT NOT NULL CHECK (priority IN ('normal', 'important')) DEFAULT 'normal',
  is_published BOOLEAN NOT NULL DEFAULT TRUE,
  published_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.results (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  festival_id UUID NOT NULL REFERENCES public.festivals(id) ON DELETE CASCADE,
  competition_id UUID NOT NULL REFERENCES public.competitions(id) ON DELETE CASCADE,
  placement_label TEXT NOT NULL,
  participant_or_team TEXT NOT NULL,
  institution TEXT NOT NULL,
  remarks TEXT NOT NULL DEFAULT '',
  is_published BOOLEAN NOT NULL DEFAULT TRUE,
  published_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.site_settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS public.admin_profiles (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email TEXT NOT NULL UNIQUE,
  display_name TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('super_admin', 'moderator')) DEFAULT 'moderator',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Row Level Security (RLS)
ALTER TABLE public.festivals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.competitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.registrations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.schedules ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.announcements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.results ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.site_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admin_profiles ENABLE ROW LEVEL SECURITY;

-- Public read access for festival catalog, schedules, published announcements & results
CREATE POLICY "Public read festivals" ON public.festivals FOR SELECT USING (true);
CREATE POLICY "Public read competitions" ON public.competitions FOR SELECT USING (true);
CREATE POLICY "Public read schedules" ON public.schedules FOR SELECT USING (true);
CREATE POLICY "Public read published announcements" ON public.announcements FOR SELECT USING (is_published = true);
CREATE POLICY "Public read published results" ON public.results FOR SELECT USING (is_published = true);
CREATE POLICY "Public read site settings" ON public.site_settings FOR SELECT USING (true);

-- Public registration submission allowed, reading PII restricted to admins (status check handled via Edge Function / RPC)
CREATE POLICY "Public insert registrations" ON public.registrations FOR INSERT WITH CHECK (consent_accepted = true);
CREATE POLICY "Admins manage all tables" ON public.registrations FOR ALL
  USING (EXISTS (SELECT 1 FROM public.admin_profiles ap WHERE ap.user_id = auth.uid()));
CREATE POLICY "Admins manage festivals" ON public.festivals FOR ALL
  USING (EXISTS (SELECT 1 FROM public.admin_profiles ap WHERE ap.user_id = auth.uid()));
CREATE POLICY "Admins manage competitions" ON public.competitions FOR ALL
  USING (EXISTS (SELECT 1 FROM public.admin_profiles ap WHERE ap.user_id = auth.uid()));
CREATE POLICY "Admins manage schedules" ON public.schedules FOR ALL
  USING (EXISTS (SELECT 1 FROM public.admin_profiles ap WHERE ap.user_id = auth.uid()));
CREATE POLICY "Admins manage announcements" ON public.announcements FOR ALL
  USING (EXISTS (SELECT 1 FROM public.admin_profiles ap WHERE ap.user_id = auth.uid()));
CREATE POLICY "Admins manage results" ON public.results FOR ALL
  USING (EXISTS (SELECT 1 FROM public.admin_profiles ap WHERE ap.user_id = auth.uid()));
CREATE POLICY "Admins manage site_settings" ON public.site_settings FOR ALL
  USING (EXISTS (SELECT 1 FROM public.admin_profiles ap WHERE ap.user_id = auth.uid()));
