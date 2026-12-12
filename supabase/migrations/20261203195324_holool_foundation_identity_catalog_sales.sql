CREATE SCHEMA IF NOT EXISTS app_private;
REVOKE ALL ON SCHEMA app_private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA app_private TO authenticated;

CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name text,
  phone text,
  avatar_path text,
  locale text NOT NULL DEFAULT 'ar' CHECK (locale IN ('ar','en')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  key text NOT NULL UNIQUE,
  name_ar text NOT NULL,
  name_en text NOT NULL,
  description text,
  is_system boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT roles_key_format CHECK (key ~ '^[a-z][a-z0-9_]*$')
);

CREATE TABLE IF NOT EXISTS public.permissions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  key text NOT NULL UNIQUE,
  module text NOT NULL,
  action text NOT NULL,
  description text,
  CONSTRAINT permissions_key_format CHECK (key ~ '^[a-z][a-z0-9_.]*$')
);

CREATE TABLE IF NOT EXISTS public.role_permissions (
  role_id uuid NOT NULL REFERENCES public.roles(id) ON DELETE CASCADE,
  permission_id uuid NOT NULL REFERENCES public.permissions(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (role_id, permission_id)
);

CREATE TABLE IF NOT EXISTS public.user_role_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role_id uuid NOT NULL REFERENCES public.roles(id) ON DELETE RESTRICT,
  assigned_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, role_id)
);

CREATE TABLE IF NOT EXISTS public.customer_organizations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  display_name text NOT NULL,
  legal_name text,
  registration_number text,
  country_code text,
  city text,
  address text,
  website text,
  status text NOT NULL DEFAULT 'active'
    CHECK (status IN ('active','inactive','suspended')),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  archived_at timestamptz,
  CONSTRAINT customer_organizations_name_not_blank CHECK (length(trim(display_name)) > 0)
);

CREATE TABLE IF NOT EXISTS public.organization_memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES public.customer_organizations(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  membership_role text NOT NULL DEFAULT 'member'
    CHECK (membership_role IN ('owner','admin','member')),
  status text NOT NULL DEFAULT 'active'
    CHECK (status IN ('invited','active','suspended')),
  invited_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  joined_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (organization_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.currencies (
  code text PRIMARY KEY CHECK (code ~ '^[A-Z]{3}$'),
  name_ar text NOT NULL,
  name_en text NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  is_default boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.service_categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  parent_id uuid REFERENCES public.service_categories(id) ON DELETE RESTRICT,
  slug text NOT NULL UNIQUE,
  sort_order integer NOT NULL DEFAULT 0,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT service_categories_slug_format CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$')
);

CREATE TABLE IF NOT EXISTS public.service_category_translations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id uuid NOT NULL REFERENCES public.service_categories(id) ON DELETE CASCADE,
  locale text NOT NULL CHECK (locale IN ('ar','en')),
  name text NOT NULL,
  description text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (category_id, locale),
  CONSTRAINT category_translation_name_not_blank CHECK (length(trim(name)) > 0)
);

CREATE TABLE IF NOT EXISTS public.services (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id uuid REFERENCES public.service_categories(id) ON DELETE SET NULL,
  slug text NOT NULL UNIQUE,
  code text UNIQUE,
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','published','archived')),
  pricing_model text NOT NULL DEFAULT 'custom_quote'
    CHECK (pricing_model IN ('fixed','starting_at','per_user','per_branch','subscription','usage_based','project_based','custom_quote','site_survey')),
  sort_order integer NOT NULL DEFAULT 0,
  is_featured boolean NOT NULL DEFAULT false,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  published_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  archived_at timestamptz,
  CONSTRAINT services_slug_format CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$')
);

CREATE TABLE IF NOT EXISTS public.service_translations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  service_id uuid NOT NULL REFERENCES public.services(id) ON DELETE CASCADE,
  locale text NOT NULL CHECK (locale IN ('ar','en')),
  name text NOT NULL,
  short_description text,
  description text,
  features jsonb NOT NULL DEFAULT '[]'::jsonb
    CHECK (jsonb_typeof(features) = 'array'),
  seo_title text,
  seo_description text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (service_id, locale),
  CONSTRAINT service_translation_name_not_blank CHECK (length(trim(name)) > 0)
);

CREATE TABLE IF NOT EXISTS public.service_prices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  service_id uuid NOT NULL REFERENCES public.services(id) ON DELETE CASCADE,
  currency_code text NOT NULL REFERENCES public.currencies(code) ON DELETE RESTRICT,
  price_type text NOT NULL DEFAULT 'fixed'
    CHECK (price_type IN ('fixed','starting_at')),
  amount numeric(18,4) NOT NULL CHECK (amount >= 0),
  billing_period text
    CHECK (billing_period IS NULL OR billing_period IN ('one_time','monthly','quarterly','yearly')),
  valid_from timestamptz NOT NULL DEFAULT now(),
  valid_until timestamptz,
  is_active boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT service_prices_validity CHECK (valid_until IS NULL OR valid_until > valid_from)
);

CREATE TABLE IF NOT EXISTS public.quote_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reference_code text NOT NULL UNIQUE,
  customer_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE SET NULL,
  requester_name text NOT NULL,
  organization_name text,
  sector text,
  phone text NOT NULL,
  whatsapp text,
  email text,
  country_code text,
  city text,
  service_id uuid REFERENCES public.services(id) ON DELETE SET NULL,
  description text NOT NULL,
  estimated_budget numeric(18,4) CHECK (estimated_budget IS NULL OR estimated_budget >= 0),
  budget_currency text REFERENCES public.currencies(code) ON DELETE RESTRICT,
  expected_timeline text,
  preferred_contact_method text NOT NULL DEFAULT 'phone'
    CHECK (preferred_contact_method IN ('phone','whatsapp','email')),
  dynamic_answers jsonb NOT NULL DEFAULT '{}'::jsonb
    CHECK (jsonb_typeof(dynamic_answers) = 'object'),
  source text NOT NULL DEFAULT 'website'
    CHECK (source IN ('website','android','admin','other')),
  status text NOT NULL DEFAULT 'new'
    CHECK (status IN ('new','under_review','contacted','needs_analysis','quoted','accepted','rejected','converted','closed')),
  priority text NOT NULL DEFAULT 'normal'
    CHECK (priority IN ('low','normal','high','urgent')),
  assigned_to uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  internal_notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT quote_request_requester_not_blank CHECK (length(trim(requester_name)) > 0),
  CONSTRAINT quote_request_phone_not_blank CHECK (length(trim(phone)) > 0),
  CONSTRAINT quote_request_description_not_blank CHECK (length(trim(description)) > 0)
);

CREATE SEQUENCE IF NOT EXISTS public.quote_request_reference_seq;

CREATE TABLE IF NOT EXISTS public.quote_request_status_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_request_id uuid NOT NULL REFERENCES public.quote_requests(id) ON DELETE CASCADE,
  from_status text,
  to_status text NOT NULL,
  changed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  changed_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  entity_type text NOT NULL,
  entity_id uuid NOT NULL,
  action text NOT NULL CHECK (action IN ('INSERT','UPDATE','DELETE')),
  changed_fields text[] NOT NULL DEFAULT ARRAY[]::text[],
  source text NOT NULL DEFAULT 'database',
  occurred_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.system_settings (
  key text PRIMARY KEY,
  value jsonb NOT NULL,
  is_public boolean NOT NULL DEFAULT false,
  description text,
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT system_settings_key_format CHECK (key ~ '^[a-z][a-z0-9_.-]*$')
);

CREATE INDEX IF NOT EXISTS idx_org_memberships_user ON public.organization_memberships(user_id, status);
CREATE INDEX IF NOT EXISTS idx_org_memberships_org ON public.organization_memberships(organization_id, status);
CREATE INDEX IF NOT EXISTS idx_user_roles_user_active ON public.user_role_assignments(user_id) WHERE is_active;
CREATE INDEX IF NOT EXISTS idx_service_categories_parent_sort ON public.service_categories(parent_id, sort_order);
CREATE INDEX IF NOT EXISTS idx_services_category_status_sort ON public.services(category_id, status, sort_order);
CREATE INDEX IF NOT EXISTS idx_service_prices_service_currency ON public.service_prices(service_id, currency_code) WHERE is_active;
CREATE INDEX IF NOT EXISTS idx_quote_requests_customer_created ON public.quote_requests(customer_user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_quote_requests_org_created ON public.quote_requests(organization_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_quote_requests_status_created ON public.quote_requests(status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_quote_requests_assigned ON public.quote_requests(assigned_to, status);
CREATE INDEX IF NOT EXISTS idx_quote_status_history_request ON public.quote_request_status_history(quote_request_id, changed_at);

CREATE OR REPLACE FUNCTION app_private.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.has_permission(permission_key text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.user_role_assignments ura
    JOIN public.role_permissions rp ON rp.role_id = ura.role_id
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE ura.user_id = (SELECT auth.uid())
      AND ura.is_active
      AND p.key = permission_key
  );
$function$;

CREATE OR REPLACE FUNCTION app_private.is_organization_member(target_organization_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.organization_memberships om
    WHERE om.organization_id = target_organization_id
      AND om.user_id = (SELECT auth.uid())
      AND om.status = 'active'
  );
$function$;

CREATE OR REPLACE FUNCTION app_private.is_organization_admin(target_organization_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.organization_memberships om
    WHERE om.organization_id = target_organization_id
      AND om.user_id = (SELECT auth.uid())
      AND om.status = 'active'
      AND om.membership_role IN ('owner','admin')
  );
$function$;

CREATE OR REPLACE FUNCTION app_private.handle_new_auth_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  INSERT INTO public.profiles (id, display_name, phone)
  VALUES (
    NEW.id,
    NULLIF(COALESCE(NEW.raw_user_meta_data ->> 'full_name', NEW.raw_user_meta_data ->> 'name'), ''),
    NEW.phone
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.create_organization_owner()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  INSERT INTO public.organization_memberships
    (organization_id, user_id, membership_role, status, joined_at)
  VALUES (NEW.id, NEW.created_by, 'owner', 'active', now())
  ON CONFLICT (organization_id, user_id) DO NOTHING;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.assign_quote_reference()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  NEW.reference_code := 'QR-' || to_char(now(), 'YYYYMMDD') || '-' ||
    lpad(nextval('public.quote_request_reference_seq')::text, 6, '0');
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.track_quote_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.quote_request_status_history
      (quote_request_id, from_status, to_status, changed_by)
    VALUES (NEW.id, NULL, NEW.status, auth.uid());
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    INSERT INTO public.quote_request_status_history
      (quote_request_id, from_status, to_status, changed_by)
    VALUES (NEW.id, OLD.status, NEW.status, auth.uid());
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.write_audit_log()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  old_data jsonb;
  new_data jsonb;
  record_id uuid;
  changed text[];
BEGIN
  IF TG_OP = 'DELETE' THEN
    old_data := to_jsonb(OLD);
    record_id := (old_data ->> 'id')::uuid;
    changed := ARRAY(SELECT jsonb_object_keys(old_data));
  ELSIF TG_OP = 'INSERT' THEN
    new_data := to_jsonb(NEW);
    record_id := (new_data ->> 'id')::uuid;
    changed := ARRAY(SELECT jsonb_object_keys(new_data));
  ELSE
    old_data := to_jsonb(OLD);
    new_data := to_jsonb(NEW);
    record_id := (new_data ->> 'id')::uuid;
    SELECT COALESCE(array_agg(n.key ORDER BY n.key), ARRAY[]::text[])
      INTO changed
      FROM jsonb_each(new_data) AS n
      JOIN jsonb_each(old_data) AS o USING (key)
      WHERE n.value IS DISTINCT FROM o.value;
  END IF;

  INSERT INTO public.audit_logs
    (actor_user_id, entity_type, entity_id, action, changed_fields)
  VALUES
    (auth.uid(), TG_TABLE_SCHEMA || '.' || TG_TABLE_NAME, record_id, TG_OP, changed);
  RETURN COALESCE(NEW, OLD);
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.reject_audit_log_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  RAISE EXCEPTION 'audit_logs is append-only';
END;
$function$;

DROP TRIGGER IF EXISTS on_auth_user_created_profile ON auth.users;
CREATE TRIGGER on_auth_user_created_profile
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION app_private.handle_new_auth_user();

DROP TRIGGER IF EXISTS set_profiles_updated_at ON public.profiles;
CREATE TRIGGER set_profiles_updated_at BEFORE UPDATE ON public.profiles
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

DROP TRIGGER IF EXISTS set_organizations_updated_at ON public.customer_organizations;
CREATE TRIGGER set_organizations_updated_at BEFORE UPDATE ON public.customer_organizations
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

DROP TRIGGER IF EXISTS set_categories_updated_at ON public.service_categories;
CREATE TRIGGER set_categories_updated_at BEFORE UPDATE ON public.service_categories
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

DROP TRIGGER IF EXISTS set_category_translations_updated_at ON public.service_category_translations;
CREATE TRIGGER set_category_translations_updated_at BEFORE UPDATE ON public.service_category_translations
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

DROP TRIGGER IF EXISTS set_services_updated_at ON public.services;
CREATE TRIGGER set_services_updated_at BEFORE UPDATE ON public.services
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

DROP TRIGGER IF EXISTS set_service_translations_updated_at ON public.service_translations;
CREATE TRIGGER set_service_translations_updated_at BEFORE UPDATE ON public.service_translations
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

DROP TRIGGER IF EXISTS set_quote_requests_updated_at ON public.quote_requests;
CREATE TRIGGER set_quote_requests_updated_at BEFORE UPDATE ON public.quote_requests
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

DROP TRIGGER IF EXISTS create_initial_organization_owner ON public.customer_organizations;
CREATE TRIGGER create_initial_organization_owner AFTER INSERT ON public.customer_organizations
FOR EACH ROW EXECUTE FUNCTION app_private.create_organization_owner();

DROP TRIGGER IF EXISTS assign_quote_reference_before_insert ON public.quote_requests;
CREATE TRIGGER assign_quote_reference_before_insert BEFORE INSERT ON public.quote_requests
FOR EACH ROW EXECUTE FUNCTION app_private.assign_quote_reference();

DROP TRIGGER IF EXISTS track_quote_status_changes ON public.quote_requests;
CREATE TRIGGER track_quote_status_changes AFTER INSERT OR UPDATE OF status ON public.quote_requests
FOR EACH ROW EXECUTE FUNCTION app_private.track_quote_status();

DROP TRIGGER IF EXISTS audit_user_role_assignments ON public.user_role_assignments;
CREATE TRIGGER audit_user_role_assignments AFTER INSERT OR UPDATE OR DELETE ON public.user_role_assignments
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();

DROP TRIGGER IF EXISTS audit_customer_organizations ON public.customer_organizations;
CREATE TRIGGER audit_customer_organizations AFTER INSERT OR UPDATE OR DELETE ON public.customer_organizations
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();

DROP TRIGGER IF EXISTS audit_organization_memberships ON public.organization_memberships;
CREATE TRIGGER audit_organization_memberships AFTER INSERT OR UPDATE OR DELETE ON public.organization_memberships
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();

DROP TRIGGER IF EXISTS audit_services ON public.services;
CREATE TRIGGER audit_services AFTER INSERT OR UPDATE OR DELETE ON public.services
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();

DROP TRIGGER IF EXISTS audit_service_prices ON public.service_prices;
CREATE TRIGGER audit_service_prices AFTER INSERT OR UPDATE OR DELETE ON public.service_prices
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();

DROP TRIGGER IF EXISTS audit_quote_requests ON public.quote_requests;
CREATE TRIGGER audit_quote_requests AFTER INSERT OR UPDATE OR DELETE ON public.quote_requests
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();

CREATE OR REPLACE FUNCTION app_private.prevent_audit_log_changes()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  RAISE EXCEPTION 'audit_logs is append-only';
END;
$function$;

DROP TRIGGER IF EXISTS audit_logs_append_only ON public.audit_logs;
CREATE TRIGGER audit_logs_append_only BEFORE UPDATE OR DELETE ON public.audit_logs
FOR EACH ROW EXECUTE FUNCTION app_private.prevent_audit_log_changes();

REVOKE ALL ON FUNCTION app_private.set_updated_at() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.has_permission(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION app_private.is_organization_member(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION app_private.is_organization_admin(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION app_private.handle_new_auth_user() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.create_organization_owner() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.assign_quote_reference() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.track_quote_status() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.write_audit_log() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.reject_audit_log_mutation() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.prevent_audit_log_changes() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_private.has_permission(text) TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.is_organization_member(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.is_organization_admin(uuid) TO authenticated;

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.role_permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_role_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_organizations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organization_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.currencies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.service_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.service_category_translations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.services ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.service_translations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.service_prices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quote_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quote_request_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.system_settings ENABLE ROW LEVEL SECURITY;

CREATE POLICY profiles_read_self_or_authorized ON public.profiles
FOR SELECT TO authenticated
USING (id = (SELECT auth.uid()) OR app_private.has_permission('users.read'));
CREATE POLICY profiles_update_self_or_authorized ON public.profiles
FOR UPDATE TO authenticated
USING (id = (SELECT auth.uid()) OR app_private.has_permission('users.manage'))
WITH CHECK (id = (SELECT auth.uid()) OR app_private.has_permission('users.manage'));

CREATE POLICY roles_read_authorized ON public.roles
FOR SELECT TO authenticated USING (app_private.has_permission('users.roles.manage'));
CREATE POLICY roles_manage_authorized ON public.roles
FOR ALL TO authenticated
USING (app_private.has_permission('users.roles.manage'))
WITH CHECK (app_private.has_permission('users.roles.manage'));

CREATE POLICY permissions_read_authorized ON public.permissions
FOR SELECT TO authenticated USING (app_private.has_permission('users.roles.manage'));
CREATE POLICY role_permissions_read_authorized ON public.role_permissions
FOR SELECT TO authenticated USING (app_private.has_permission('users.roles.manage'));
CREATE POLICY role_permissions_manage_authorized ON public.role_permissions
FOR ALL TO authenticated
USING (app_private.has_permission('users.roles.manage'))
WITH CHECK (app_private.has_permission('users.roles.manage'));

CREATE POLICY user_role_assignments_read_self_or_authorized ON public.user_role_assignments
FOR SELECT TO authenticated
USING (user_id = (SELECT auth.uid()) OR app_private.has_permission('users.roles.manage'));
CREATE POLICY user_role_assignments_manage_authorized ON public.user_role_assignments
FOR ALL TO authenticated
USING (app_private.has_permission('users.roles.manage'))
WITH CHECK (app_private.has_permission('users.roles.manage'));

CREATE POLICY organizations_read_member_or_authorized ON public.customer_organizations
FOR SELECT TO authenticated
USING (
  app_private.is_organization_member(id)
  OR app_private.has_permission('crm.organizations.read')
);
CREATE POLICY organizations_create_self ON public.customer_organizations
FOR INSERT TO authenticated
WITH CHECK (created_by = (SELECT auth.uid()));
CREATE POLICY organizations_update_authorized ON public.customer_organizations
FOR UPDATE TO authenticated
USING (
  app_private.is_organization_admin(id)
  OR app_private.has_permission('crm.organizations.manage')
)
WITH CHECK (
  app_private.is_organization_admin(id)
  OR app_private.has_permission('crm.organizations.manage')
);

CREATE POLICY organization_memberships_read_member_or_authorized ON public.organization_memberships
FOR SELECT TO authenticated
USING (
  user_id = (SELECT auth.uid())
  OR app_private.is_organization_member(organization_id)
  OR app_private.has_permission('crm.organizations.read')
);
CREATE POLICY organization_memberships_manage_admin ON public.organization_memberships
FOR ALL TO authenticated
USING (
  app_private.is_organization_admin(organization_id)
  OR app_private.has_permission('crm.organizations.manage')
)
WITH CHECK (
  app_private.is_organization_admin(organization_id)
  OR app_private.has_permission('crm.organizations.manage')
);

CREATE POLICY currencies_read_active ON public.currencies
FOR SELECT TO anon, authenticated
USING (is_active);
CREATE POLICY currencies_manage_authorized ON public.currencies
FOR ALL TO authenticated
USING (app_private.has_permission('settings.manage'))
WITH CHECK (app_private.has_permission('settings.manage'));

CREATE POLICY categories_read_active ON public.service_categories
FOR SELECT TO anon, authenticated
USING (is_active);
CREATE POLICY categories_manage_authorized ON public.service_categories
FOR ALL TO authenticated
USING (app_private.has_permission('catalog.services.manage'))
WITH CHECK (app_private.has_permission('catalog.services.manage'));

CREATE POLICY category_translations_read_active ON public.service_category_translations
FOR SELECT TO anon, authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.service_categories c
    WHERE c.id = category_id AND c.is_active
  )
);
CREATE POLICY category_translations_manage_authorized ON public.service_category_translations
FOR ALL TO authenticated
USING (app_private.has_permission('catalog.services.manage'))
WITH CHECK (app_private.has_permission('catalog.services.manage'));

CREATE POLICY services_read_published_or_authorized ON public.services
FOR SELECT TO anon, authenticated
USING (status = 'published' OR app_private.has_permission('catalog.services.read'));
CREATE POLICY services_manage_authorized ON public.services
FOR ALL TO authenticated
USING (app_private.has_permission('catalog.services.manage'))
WITH CHECK (app_private.has_permission('catalog.services.manage'));

CREATE POLICY service_translations_read_published_or_authorized ON public.service_translations
FOR SELECT TO anon, authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.services s
    WHERE s.id = service_id
      AND (s.status = 'published' OR app_private.has_permission('catalog.services.read'))
  )
);
CREATE POLICY service_translations_manage_authorized ON public.service_translations
FOR ALL TO authenticated
USING (app_private.has_permission('catalog.services.manage'))
WITH CHECK (app_private.has_permission('catalog.services.manage'));

CREATE POLICY service_prices_read_active_published ON public.service_prices
FOR SELECT TO anon, authenticated
USING (
  is_active
  AND valid_from <= now()
  AND (valid_until IS NULL OR valid_until > now())
  AND EXISTS (
    SELECT 1 FROM public.services s
    WHERE s.id = service_id
      AND (s.status = 'published' OR app_private.has_permission('catalog.pricing.manage'))
  )
);
CREATE POLICY service_prices_manage_authorized ON public.service_prices
FOR ALL TO authenticated
USING (app_private.has_permission('catalog.pricing.manage'))
WITH CHECK (app_private.has_permission('catalog.pricing.manage'));

CREATE POLICY quote_requests_submit_public ON public.quote_requests
FOR INSERT TO anon, authenticated
WITH CHECK (
  status = 'new'
  AND assigned_to IS NULL
  AND internal_notes IS NULL
  AND (
    customer_user_id IS NULL
    OR customer_user_id = (SELECT auth.uid())
  )
);
CREATE POLICY quote_requests_read_owner_or_sales ON public.quote_requests
FOR SELECT TO authenticated
USING (
  customer_user_id = (SELECT auth.uid())
  OR (
    organization_id IS NOT NULL
    AND app_private.is_organization_member(organization_id)
  )
  OR app_private.has_permission('sales.quotes.read')
);
CREATE POLICY quote_requests_update_sales ON public.quote_requests
FOR UPDATE TO authenticated
USING (app_private.has_permission('sales.quotes.manage'))
WITH CHECK (app_private.has_permission('sales.quotes.manage'));

CREATE POLICY quote_request_status_history_read_owner_or_sales ON public.quote_request_status_history
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.quote_requests qr
    WHERE qr.id = quote_request_id
      AND (
        qr.customer_user_id = (SELECT auth.uid())
        OR (qr.organization_id IS NOT NULL AND app_private.is_organization_member(qr.organization_id))
        OR app_private.has_permission('sales.quotes.read')
      )
  )
);

CREATE POLICY audit_logs_read_authorized ON public.audit_logs
FOR SELECT TO authenticated
USING (app_private.has_permission('audit.read'));

CREATE POLICY system_settings_read_public_or_authorized ON public.system_settings
FOR SELECT TO anon, authenticated
USING (is_public OR app_private.has_permission('settings.manage'));
CREATE POLICY system_settings_manage_authorized ON public.system_settings
FOR ALL TO authenticated
USING (app_private.has_permission('settings.manage'))
WITH CHECK (app_private.has_permission('settings.manage'));

GRANT SELECT ON public.service_categories, public.service_category_translations,
  public.services, public.service_translations, public.currencies, public.service_prices,
  public.system_settings TO anon, authenticated;
GRANT INSERT ON public.quote_requests TO anon, authenticated;
GRANT SELECT, UPDATE ON public.profiles TO authenticated;
GRANT SELECT ON public.roles, public.permissions, public.role_permissions,
  public.user_role_assignments, public.customer_organizations, public.organization_memberships,
  public.quote_requests, public.quote_request_status_history, public.audit_logs TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.roles, public.role_permissions,
  public.user_role_assignments, public.customer_organizations, public.organization_memberships,
  public.currencies, public.service_categories, public.service_category_translations,
  public.services, public.service_translations, public.service_prices,
  public.system_settings TO authenticated;
GRANT UPDATE ON public.quote_requests TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.quote_request_reference_seq TO authenticated;

INSERT INTO public.roles (key, name_ar, name_en, description) VALUES
  ('super_admin','المدير الأعلى','Super Admin','Full platform authority'),
  ('system_admin','مدير النظام','System Admin','Platform administration'),
  ('general_manager','المدير العام','General Manager','Company-wide operations'),
  ('sales_manager','مدير المبيعات','Sales Manager','Sales and customer pipeline'),
  ('sales_employee','موظف مبيعات','Sales Employee','Sales operations'),
  ('project_manager','مدير المشاريع','Project Manager','Project delivery management'),
  ('project_employee','موظف مشاريع','Project Employee','Assigned project work'),
  ('finance_manager','مدير المالية','Finance Manager','Financial operations'),
  ('finance_employee','موظف مالية','Finance Employee','Finance processing'),
  ('support_manager','مدير الدعم الفني','Technical Support Manager','Support operations'),
  ('support_employee','موظف دعم فني','Technical Support Employee','Support ticket operations'),
  ('engineer','مهندس / فني','Engineer / Technician','Technical delivery'),
  ('content_manager','مدير المحتوى','Content Manager','Content publishing management'),
  ('content_editor','محرر محتوى','Content Editor','Content editing')
ON CONFLICT (key) DO NOTHING;

INSERT INTO public.permissions (key, module, action, description) VALUES
  ('dashboard.view','dashboard','view','View dashboard metrics'),
  ('users.read','users','read','Read user profiles'),
  ('users.manage','users','manage','Manage user profiles'),
  ('users.roles.manage','users.roles','manage','Assign roles and manage RBAC'),
  ('crm.organizations.read','crm.organizations','read','Read customer organizations'),
  ('crm.organizations.manage','crm.organizations','manage','Manage customer organizations'),
  ('catalog.services.read','catalog.services','read','Read unpublished service catalog'),
  ('catalog.services.manage','catalog.services','manage','Manage services and categories'),
  ('catalog.pricing.manage','catalog.pricing','manage','Manage service pricing'),
  ('sales.quotes.read','sales.quotes','read','Read incoming quote requests'),
  ('sales.quotes.manage','sales.quotes','manage','Process quote requests'),
  ('sales.quotes.approve','sales.quotes','approve','Approve quotations'),
  ('projects.read','projects','read','Read projects'),
  ('projects.manage','projects','manage','Manage projects and tasks'),
  ('finance.read','finance','read','Read finance records'),
  ('finance.manage','finance','manage','Manage finance records'),
  ('support.read','support','read','Read support tickets'),
  ('support.manage','support','manage','Manage support tickets'),
  ('content.manage','content','manage','Manage website content'),
  ('settings.manage','settings','manage','Manage platform settings'),
  ('audit.read','audit','read','Read audit trail')
ON CONFLICT (key) DO NOTHING;

INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r CROSS JOIN public.permissions p
WHERE r.key IN ('super_admin','system_admin')
ON CONFLICT DO NOTHING;

WITH grants(role_key, permission_key) AS (
  VALUES
  ('general_manager','dashboard.view'),
  ('general_manager','users.read'),
  ('general_manager','crm.organizations.read'),
  ('general_manager','crm.organizations.manage'),
  ('general_manager','catalog.services.read'),
  ('general_manager','catalog.services.manage'),
  ('general_manager','catalog.pricing.manage'),
  ('general_manager','sales.quotes.read'),
  ('general_manager','sales.quotes.manage'),
  ('general_manager','sales.quotes.approve'),
  ('general_manager','projects.read'),
  ('general_manager','projects.manage'),
  ('general_manager','finance.read'),
  ('general_manager','support.read'),
  ('general_manager','support.manage'),
  ('general_manager','content.manage'),
  ('general_manager','settings.manage'),
  ('general_manager','audit.read'),
  ('sales_manager','dashboard.view'),
  ('sales_manager','crm.organizations.read'),
  ('sales_manager','crm.organizations.manage'),
  ('sales_manager','catalog.services.read'),
  ('sales_manager','catalog.pricing.manage'),
  ('sales_manager','sales.quotes.read'),
  ('sales_manager','sales.quotes.manage'),
  ('sales_manager','sales.quotes.approve'),
  ('sales_employee','crm.organizations.read'),
  ('sales_employee','sales.quotes.read'),
  ('sales_employee','sales.quotes.manage'),
  ('sales_employee','catalog.services.read'),
  ('project_manager','projects.read'),
  ('project_manager','projects.manage'),
  ('project_manager','support.read'),
  ('project_employee','projects.read'),
  ('finance_manager','dashboard.view'),
  ('finance_manager','finance.read'),
  ('finance_manager','finance.manage'),
  ('finance_manager','sales.quotes.read'),
  ('finance_employee','finance.read'),
  ('finance_employee','finance.manage'),
  ('support_manager','support.read'),
  ('support_manager','support.manage'),
  ('support_employee','support.read'),
  ('support_employee','support.manage'),
  ('engineer','projects.read'),
  ('engineer','support.read'),
  ('content_manager','content.manage'),
  ('content_manager','catalog.services.read'),
  ('content_editor','content.manage')
)
INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM grants g
JOIN public.roles r ON r.key = g.role_key
JOIN public.permissions p ON p.key = g.permission_key
ON CONFLICT DO NOTHING;

INSERT INTO public.currencies (code, name_ar, name_en, is_active) VALUES
  ('YER','الريال اليمني','Yemeni Rial',true),
  ('USD','الدولار الأمريكي','US Dollar',true),
  ('SAR','الريال السعودي','Saudi Riyal',true),
  ('AED','الدرهم الإماراتي','UAE Dirham',true)
ON CONFLICT (code) DO NOTHING;

WITH categories(slug, sort_order, name_ar, name_en) AS (
  VALUES
  ('enterprise-systems',10,'الأنظمة والبرمجيات المؤسسية','Enterprise Systems & Software'),
  ('education-systems',20,'الأنظمة التعليمية والتدريبية','Education & Training Systems'),
  ('healthcare-systems',30,'الأنظمة الطبية والصحية','Medical & Healthcare Systems'),
  ('hospitality-systems',40,'أنظمة الفنادق والسياحة والمطاعم','Hospitality, Tourism & Restaurant Systems'),
  ('retail-systems',50,'الأنظمة التجارية والتجزئة','Commerce & Retail Systems'),
  ('digital-solutions',60,'تطوير الحلول الرقمية','Digital Solutions Development'),
  ('datacenter-infrastructure',70,'البنية التحتية ومراكز البيانات','Infrastructure & Data Centers'),
  ('networks-communications',80,'الشبكات والاتصالات','Networks & Communications'),
  ('cybersecurity-physical-security',90,'الأمن السيبراني والأمن المادي','Cybersecurity & Physical Security'),
  ('maintenance-support',100,'الصيانة والدعم الفني','Maintenance & Technical Support')
),
upserted AS (
  INSERT INTO public.service_categories (slug, sort_order, is_active)
  SELECT slug, sort_order, true FROM categories
  ON CONFLICT (slug) DO UPDATE SET sort_order = EXCLUDED.sort_order
  RETURNING id, slug
)
INSERT INTO public.service_category_translations (category_id, locale, name)
SELECT u.id, l.locale, CASE WHEN l.locale='ar' THEN c.name_ar ELSE c.name_en END
FROM upserted u
JOIN categories c ON c.slug=u.slug
CROSS JOIN (VALUES ('ar'::text),('en'::text)) AS l(locale)
ON CONFLICT (category_id, locale) DO NOTHING;

INSERT INTO public.system_settings (key, value, is_public, description) VALUES
  ('company.identity', '{"name_ar":"حُلول للتقنية","name_en":"HOLOOL TECHNOLOGY","legal_name":"شركة أبو محمد للحلول التقنية والهندسية","tagline_ar":"الأنظمة والبرمجيات | الحلول الرقمية | المشاريع التقنية والهندسية","tagline_en":"Systems & Software | Digital Solutions | Technical & Engineering Projects"}'::jsonb, true, 'Initial company identity supplied in the project specification'),
  ('platform.default_locale', '{"value":"ar"}'::jsonb, true, 'Default platform locale'),
  ('platform.supported_locales', '{"values":["ar","en"]}'::jsonb, true, 'Supported platform locales')
ON CONFLICT (key) DO NOTHING;
