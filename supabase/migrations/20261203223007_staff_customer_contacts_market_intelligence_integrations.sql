-- Operational CRM/staff/market-intelligence/integration configuration foundations.
-- No market data, competitors, credentials or staff records are fabricated.

CREATE TABLE IF NOT EXISTS public.departments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text NOT NULL UNIQUE CHECK (code ~ '^[A-Z0-9_-]{2,24}$'),
  name_ar text NOT NULL,
  name_en text,
  description text,
  manager_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  is_active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.staff_members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE RESTRICT,
  employee_number text NOT NULL UNIQUE,
  department_id uuid REFERENCES public.departments(id) ON DELETE SET NULL,
  reports_to_staff_id uuid REFERENCES public.staff_members(id) ON DELETE SET NULL,
  job_title_ar text,
  job_title_en text,
  employment_status text NOT NULL DEFAULT 'active'
    CHECK (employment_status IN ('active','on_leave','suspended','terminated')),
  employment_type text CHECK (employment_type IS NULL OR employment_type IN ('full_time','part_time','contract','consultant')),
  hired_on date,
  ended_on date,
  work_email text,
  work_phone text,
  notes text,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (ended_on IS NULL OR hired_on IS NULL OR ended_on >= hired_on)
);
CREATE INDEX IF NOT EXISTS idx_staff_members_department_status ON public.staff_members(department_id,employment_status);
CREATE INDEX IF NOT EXISTS idx_staff_members_manager ON public.staff_members(reports_to_staff_id);

CREATE TABLE IF NOT EXISTS public.teams (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text NOT NULL UNIQUE CHECK (code ~ '^[A-Z0-9_-]{2,24}$'),
  name_ar text NOT NULL,
  name_en text,
  department_id uuid REFERENCES public.departments(id) ON DELETE SET NULL,
  leader_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  description text,
  is_active boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_teams_department ON public.teams(department_id);

CREATE TABLE IF NOT EXISTS public.team_memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  team_id uuid NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  team_role text NOT NULL DEFAULT 'member' CHECK (team_role IN ('leader','member')),
  joined_at date NOT NULL DEFAULT current_date,
  left_at date,
  added_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (left_at IS NULL OR left_at >= joined_at),
  UNIQUE(team_id,user_id)
);
CREATE INDEX IF NOT EXISTS idx_team_memberships_user ON public.team_memberships(user_id,team_id);

CREATE TABLE IF NOT EXISTS public.staff_skills (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  staff_member_id uuid NOT NULL REFERENCES public.staff_members(id) ON DELETE CASCADE,
  skill_name text NOT NULL,
  skill_name_en text,
  proficiency text NOT NULL DEFAULT 'intermediate'
    CHECK (proficiency IN ('beginner','intermediate','advanced','expert')),
  verified boolean NOT NULL DEFAULT false,
  verified_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  verified_at timestamptz,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(staff_member_id,skill_name)
);
CREATE INDEX IF NOT EXISTS idx_staff_skills_member ON public.staff_skills(staff_member_id);

-- CRM contact persons for customer organizations; individual accounts remain in profiles/auth.
CREATE TABLE IF NOT EXISTS public.customer_contacts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES public.customer_organizations(id) ON DELETE CASCADE,
  user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  full_name text NOT NULL,
  job_title text,
  email text,
  phone text,
  whatsapp text,
  preferred_contact_method text NOT NULL DEFAULT 'phone'
    CHECK (preferred_contact_method IN ('phone','whatsapp','email')),
  is_primary boolean NOT NULL DEFAULT false,
  is_billing_contact boolean NOT NULL DEFAULT false,
  is_technical_contact boolean NOT NULL DEFAULT false,
  notes text,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_customer_contacts_org ON public.customer_contacts(organization_id);
CREATE INDEX IF NOT EXISTS idx_customer_contacts_user ON public.customer_contacts(user_id);
CREATE UNIQUE INDEX IF NOT EXISTS customer_contacts_one_primary_per_org
  ON public.customer_contacts(organization_id) WHERE is_primary;

CREATE TABLE IF NOT EXISTS public.lead_sources (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  key text NOT NULL UNIQUE CHECK (key ~ '^[a-z][a-z0-9_-]*$'),
  name_ar text NOT NULL,
  name_en text,
  description text,
  is_active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Market intelligence is evidence-led: observations require an attributable source and capture date.
CREATE TABLE IF NOT EXISTS public.market_segments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  key text NOT NULL UNIQUE CHECK (key ~ '^[a-z][a-z0-9_-]*$'),
  name_ar text NOT NULL,
  name_en text,
  description text,
  parent_id uuid REFERENCES public.market_segments(id) ON DELETE SET NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_market_segments_parent ON public.market_segments(parent_id);

CREATE TABLE IF NOT EXISTS public.competitors (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  website_url text,
  country_code text,
  city text,
  description text,
  positioning_notes text,
  status text NOT NULL DEFAULT 'unverified'
    CHECK (status IN ('unverified','active','inactive','watchlist')),
  last_verified_at timestamptz,
  source_url text,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_competitors_status ON public.competitors(status);

CREATE TABLE IF NOT EXISTS public.competitor_services (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  competitor_id uuid NOT NULL REFERENCES public.competitors(id) ON DELETE CASCADE,
  service_name text NOT NULL,
  description text,
  source_url text,
  observed_at timestamptz,
  price_note text,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_competitor_services_competitor ON public.competitor_services(competitor_id);

CREATE TABLE IF NOT EXISTS public.report_sources (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  publisher text,
  source_url text NOT NULL,
  published_at date,
  accessed_at timestamptz NOT NULL DEFAULT now(),
  source_type text NOT NULL DEFAULT 'web'
    CHECK (source_type IN ('web','government','industry_report','internal','interview','survey','other')),
  credibility text NOT NULL DEFAULT 'unassessed'
    CHECK (credibility IN ('high','medium','low','unassessed')),
  notes text,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(source_url)
);

CREATE TABLE IF NOT EXISTS public.market_observations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  segment_id uuid REFERENCES public.market_segments(id) ON DELETE SET NULL,
  competitor_id uuid REFERENCES public.competitors(id) ON DELETE SET NULL,
  source_id uuid NOT NULL REFERENCES public.report_sources(id) ON DELETE RESTRICT,
  observation_type text NOT NULL
    CHECK (observation_type IN ('demand','pricing','technology','competitor','regulation','opportunity','risk','other')),
  title text NOT NULL,
  observation text NOT NULL,
  observed_on date NOT NULL,
  geography text,
  confidence text NOT NULL DEFAULT 'unassessed'
    CHECK (confidence IN ('high','medium','low','unassessed')),
  evidence jsonb NOT NULL DEFAULT '{}'::jsonb,
  collected_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_market_observations_segment_date ON public.market_observations(segment_id,observed_on DESC);
CREATE INDEX IF NOT EXISTS idx_market_observations_competitor_date ON public.market_observations(competitor_id,observed_on DESC);
CREATE INDEX IF NOT EXISTS idx_market_observations_type_date ON public.market_observations(observation_type,observed_on DESC);

CREATE TABLE IF NOT EXISTS public.market_trends (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  segment_id uuid REFERENCES public.market_segments(id) ON DELETE SET NULL,
  title text NOT NULL,
  description text NOT NULL,
  direction text NOT NULL CHECK (direction IN ('growing','stable','declining','uncertain')),
  confidence text NOT NULL DEFAULT 'unassessed'
    CHECK (confidence IN ('high','medium','low','unassessed')),
  period_start date,
  period_end date,
  source_ids uuid[] NOT NULL DEFAULT '{}'::uuid[],
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','reviewed','archived')),
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (period_end IS NULL OR period_start IS NULL OR period_end>=period_start)
);
CREATE INDEX IF NOT EXISTS idx_market_trends_segment_status ON public.market_trends(segment_id,status);

CREATE TABLE IF NOT EXISTS public.market_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  summary text,
  report_body text,
  period_start date,
  period_end date,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','review','published','archived')),
  prepared_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  published_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (period_end IS NULL OR period_start IS NULL OR period_end>=period_start)
);
CREATE INDEX IF NOT EXISTS idx_market_reports_status_date ON public.market_reports(status,created_at DESC);

CREATE TABLE IF NOT EXISTS public.market_report_sources (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  report_id uuid NOT NULL REFERENCES public.market_reports(id) ON DELETE CASCADE,
  source_id uuid NOT NULL REFERENCES public.report_sources(id) ON DELETE RESTRICT,
  note text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(report_id,source_id)
);

-- External integration metadata only. Secrets are stored out-of-band and referenced by secret_ref.
CREATE TABLE IF NOT EXISTS public.api_integrations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_key text NOT NULL UNIQUE CHECK (provider_key ~ '^[a-z][a-z0-9_-]*$'),
  display_name text NOT NULL,
  integration_type text NOT NULL
    CHECK (integration_type IN ('payment','email','sms','whatsapp','ai','analytics','shipping','other')),
  status text NOT NULL DEFAULT 'disabled' CHECK (status IN ('disabled','configured','active','error')),
  public_config jsonb NOT NULL DEFAULT '{}'::jsonb,
  secret_ref text,
  endpoint_url text,
  last_checked_at timestamptz,
  last_error_code text,
  notes text,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Webhook payloads can contain PII/payment data; keep event ledger outside exposed schemas.
CREATE TABLE IF NOT EXISTS app_private.webhook_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_key text NOT NULL,
  external_event_id text NOT NULL,
  event_type text NOT NULL,
  payload_sha256 text NOT NULL CHECK (payload_sha256 ~ '^[a-f0-9]{64}$'),
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  processing_status text NOT NULL DEFAULT 'received'
    CHECK (processing_status IN ('received','processing','processed','ignored','failed')),
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts>=0),
  last_error text,
  received_at timestamptz NOT NULL DEFAULT now(),
  processed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(provider_key,external_event_id)
);
CREATE INDEX IF NOT EXISTS idx_webhook_events_status_received
  ON app_private.webhook_events(processing_status,received_at);
CREATE INDEX IF NOT EXISTS idx_webhook_events_provider_type
  ON app_private.webhook_events(provider_key,event_type,received_at DESC);
ALTER TABLE app_private.webhook_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY webhook_events_service_only ON app_private.webhook_events
FOR ALL TO service_role USING (true) WITH CHECK (true);
REVOKE ALL ON app_private.webhook_events FROM PUBLIC,anon,authenticated;
GRANT ALL ON app_private.webhook_events TO service_role;

-- Timestamps and audit trail for newly added operational entities.
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'departments','staff_members','teams','staff_skills','customer_contacts','lead_sources',
    'market_segments','competitors','competitor_services','market_observations','market_trends',
    'market_reports','api_integrations'
  ] LOOP
    EXECUTE format('CREATE TRIGGER %I BEFORE UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at()','set_'||t||'_updated_at',t);
    EXECUTE format('CREATE TRIGGER %I AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log()','audit_'||t,t);
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  END LOOP;
  FOREACH t IN ARRAY ARRAY['market_report_sources','team_memberships'] LOOP
    EXECUTE format('CREATE TRIGGER %I AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log()','audit_'||t,t);
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  END LOOP;
END $$;

CREATE TRIGGER set_webhook_events_updated_at BEFORE UPDATE ON app_private.webhook_events
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
CREATE TRIGGER audit_webhook_events AFTER INSERT OR UPDATE OR DELETE ON app_private.webhook_events
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();

-- Staff records are internal. A user can view their own staff record; management permissions expose team records.
CREATE POLICY departments_read_staff ON public.departments
FOR SELECT TO authenticated USING (
  app_private.has_permission('users.read') OR app_private.has_permission('users.manage')
);
CREATE POLICY departments_manage ON public.departments
FOR ALL TO authenticated USING (app_private.has_permission('users.manage'))
WITH CHECK (app_private.has_permission('users.manage'));

CREATE POLICY staff_members_self_or_admin_read ON public.staff_members
FOR SELECT TO authenticated USING (
  user_id=(SELECT auth.uid()) OR app_private.has_permission('users.read')
);
CREATE POLICY staff_members_manage ON public.staff_members
FOR ALL TO authenticated USING (app_private.has_permission('users.manage'))
WITH CHECK (app_private.has_permission('users.manage'));

CREATE POLICY teams_read_staff ON public.teams
FOR SELECT TO authenticated USING (
  app_private.has_permission('users.read') OR app_private.has_permission('users.manage')
  OR EXISTS (SELECT 1 FROM public.team_memberships tm WHERE tm.team_id=id AND tm.user_id=(SELECT auth.uid()) AND tm.left_at IS NULL)
);
CREATE POLICY teams_manage ON public.teams
FOR ALL TO authenticated USING (app_private.has_permission('users.manage'))
WITH CHECK (app_private.has_permission('users.manage'));

CREATE POLICY team_memberships_self_or_admin_read ON public.team_memberships
FOR SELECT TO authenticated USING (
  user_id=(SELECT auth.uid()) OR app_private.has_permission('users.read')
);
CREATE POLICY team_memberships_manage ON public.team_memberships
FOR ALL TO authenticated USING (app_private.has_permission('users.manage'))
WITH CHECK (app_private.has_permission('users.manage'));

CREATE POLICY staff_skills_self_or_admin_read ON public.staff_skills
FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.staff_members sm WHERE sm.id=staff_member_id AND sm.user_id=(SELECT auth.uid()))
  OR app_private.has_permission('users.read')
);
CREATE POLICY staff_skills_manage ON public.staff_skills
FOR ALL TO authenticated USING (app_private.has_permission('users.manage'))
WITH CHECK (app_private.has_permission('users.manage'));

-- Customer organization contacts: only the organization members and authorized CRM staff may read.
CREATE POLICY customer_contacts_org_or_staff_read ON public.customer_contacts
FOR SELECT TO authenticated USING (
  app_private.is_organization_member(organization_id)
  OR app_private.has_permission('crm.contacts.read')
  OR app_private.has_permission('crm.contacts.manage')
);
CREATE POLICY customer_contacts_org_or_staff_insert ON public.customer_contacts
FOR INSERT TO authenticated WITH CHECK (
  app_private.is_organization_admin(organization_id)
  OR app_private.has_permission('crm.contacts.manage')
);
CREATE POLICY customer_contacts_org_or_staff_update ON public.customer_contacts
FOR UPDATE TO authenticated
USING (app_private.is_organization_admin(organization_id) OR app_private.has_permission('crm.contacts.manage'))
WITH CHECK (app_private.is_organization_admin(organization_id) OR app_private.has_permission('crm.contacts.manage'));
CREATE POLICY customer_contacts_org_or_staff_delete ON public.customer_contacts
FOR DELETE TO authenticated USING (
  app_private.is_organization_admin(organization_id)
  OR app_private.has_permission('crm.contacts.manage')
);

-- Lead source lookup can be displayed internally and maintained by CRM staff.
CREATE POLICY lead_sources_staff_read ON public.lead_sources
FOR SELECT TO authenticated USING (app_private.has_permission('crm.contacts.read') OR app_private.has_permission('crm.contacts.manage'));
CREATE POLICY lead_sources_staff_manage ON public.lead_sources
FOR ALL TO authenticated USING (app_private.has_permission('crm.contacts.manage'))
WITH CHECK (app_private.has_permission('crm.contacts.manage'));

-- Market intelligence and integration configuration are manager-only.
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'market_segments','competitors','competitor_services','report_sources',
    'market_observations','market_trends','market_reports','market_report_sources'
  ] LOOP
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING (app_private.has_permission(''audit.read'') OR app_private.has_permission(''settings.manage''))',
      t||'_read',t
    );
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (app_private.has_permission(''settings.manage''))',
      t||'_insert',t
    );
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (app_private.has_permission(''settings.manage'')) WITH CHECK (app_private.has_permission(''settings.manage''))',
      t||'_update',t
    );
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR DELETE TO authenticated USING (app_private.has_permission(''settings.manage''))',
      t||'_delete',t
    );
  END LOOP;
END $$;

CREATE POLICY api_integrations_settings_read ON public.api_integrations
FOR SELECT TO authenticated USING (app_private.has_permission('settings.manage'));
CREATE POLICY api_integrations_settings_insert ON public.api_integrations
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('settings.manage'));
CREATE POLICY api_integrations_settings_update ON public.api_integrations
FOR UPDATE TO authenticated USING (app_private.has_permission('settings.manage'))
WITH CHECK (app_private.has_permission('settings.manage'));
CREATE POLICY api_integrations_settings_delete ON public.api_integrations
FOR DELETE TO authenticated USING (app_private.has_permission('settings.manage'));

-- Explicit Data API grants; policies above decide which rows are visible.
GRANT SELECT,INSERT,UPDATE,DELETE ON public.departments,public.staff_members,public.teams,
  public.team_memberships,public.staff_skills TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.customer_contacts,public.lead_sources TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.market_segments,public.competitors,
  public.competitor_services,public.report_sources,public.market_observations,
  public.market_trends,public.market_reports,public.market_report_sources,public.api_integrations
TO authenticated;
GRANT ALL ON public.departments,public.staff_members,public.teams,public.team_memberships,
  public.staff_skills,public.customer_contacts,public.lead_sources,public.market_segments,
  public.competitors,public.competitor_services,public.report_sources,public.market_observations,
  public.market_trends,public.market_reports,public.market_report_sources,public.api_integrations
TO service_role;
