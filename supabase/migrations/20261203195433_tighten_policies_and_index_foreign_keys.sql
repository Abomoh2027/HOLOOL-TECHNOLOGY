DROP POLICY IF EXISTS currencies_manage_authorized ON public.currencies;
CREATE POLICY currencies_read_active_anon ON public.currencies
  FOR SELECT TO anon USING (is_active);
DROP POLICY IF EXISTS currencies_read_active ON public.currencies;
CREATE POLICY currencies_read_active_authenticated ON public.currencies
  FOR SELECT TO authenticated
  USING (is_active OR app_private.has_permission('settings.manage'));
CREATE POLICY currencies_insert_authorized ON public.currencies
  FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('settings.manage'));
CREATE POLICY currencies_update_authorized ON public.currencies
  FOR UPDATE TO authenticated USING (app_private.has_permission('settings.manage'))
  WITH CHECK (app_private.has_permission('settings.manage'));
CREATE POLICY currencies_delete_authorized ON public.currencies
  FOR DELETE TO authenticated USING (app_private.has_permission('settings.manage'));

DROP POLICY IF EXISTS organization_memberships_manage_admin ON public.organization_memberships;
CREATE POLICY organization_memberships_insert_admin ON public.organization_memberships
  FOR INSERT TO authenticated
  WITH CHECK (app_private.is_organization_admin(organization_id) OR app_private.has_permission('crm.organizations.manage'));
CREATE POLICY organization_memberships_update_admin ON public.organization_memberships
  FOR UPDATE TO authenticated
  USING (app_private.is_organization_admin(organization_id) OR app_private.has_permission('crm.organizations.manage'))
  WITH CHECK (app_private.is_organization_admin(organization_id) OR app_private.has_permission('crm.organizations.manage'));
CREATE POLICY organization_memberships_delete_admin ON public.organization_memberships
  FOR DELETE TO authenticated
  USING (app_private.is_organization_admin(organization_id) OR app_private.has_permission('crm.organizations.manage'));

DROP POLICY IF EXISTS role_permissions_manage_authorized ON public.role_permissions;
CREATE POLICY role_permissions_insert_authorized ON public.role_permissions
  FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('users.roles.manage'));
CREATE POLICY role_permissions_update_authorized ON public.role_permissions
  FOR UPDATE TO authenticated USING (app_private.has_permission('users.roles.manage'))
  WITH CHECK (app_private.has_permission('users.roles.manage'));
CREATE POLICY role_permissions_delete_authorized ON public.role_permissions
  FOR DELETE TO authenticated USING (app_private.has_permission('users.roles.manage'));

DROP POLICY IF EXISTS roles_manage_authorized ON public.roles;
CREATE POLICY roles_insert_authorized ON public.roles
  FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('users.roles.manage'));
CREATE POLICY roles_update_authorized ON public.roles
  FOR UPDATE TO authenticated USING (app_private.has_permission('users.roles.manage'))
  WITH CHECK (app_private.has_permission('users.roles.manage'));
CREATE POLICY roles_delete_authorized ON public.roles
  FOR DELETE TO authenticated USING (app_private.has_permission('users.roles.manage'));

DROP POLICY IF EXISTS categories_manage_authorized ON public.service_categories;
CREATE POLICY categories_insert_authorized ON public.service_categories
  FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('catalog.services.manage'));
CREATE POLICY categories_update_authorized ON public.service_categories
  FOR UPDATE TO authenticated USING (app_private.has_permission('catalog.services.manage'))
  WITH CHECK (app_private.has_permission('catalog.services.manage'));
CREATE POLICY categories_delete_authorized ON public.service_categories
  FOR DELETE TO authenticated USING (app_private.has_permission('catalog.services.manage'));

DROP POLICY IF EXISTS category_translations_manage_authorized ON public.service_category_translations;
CREATE POLICY category_translations_insert_authorized ON public.service_category_translations
  FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('catalog.services.manage'));
CREATE POLICY category_translations_update_authorized ON public.service_category_translations
  FOR UPDATE TO authenticated USING (app_private.has_permission('catalog.services.manage'))
  WITH CHECK (app_private.has_permission('catalog.services.manage'));
CREATE POLICY category_translations_delete_authorized ON public.service_category_translations
  FOR DELETE TO authenticated USING (app_private.has_permission('catalog.services.manage'));

DROP POLICY IF EXISTS services_read_published_or_authorized ON public.services;
CREATE POLICY services_read_published_anon ON public.services
  FOR SELECT TO anon USING (status = 'published');
CREATE POLICY services_read_published_or_authorized ON public.services
  FOR SELECT TO authenticated
  USING (status = 'published' OR app_private.has_permission('catalog.services.read'));
DROP POLICY IF EXISTS services_manage_authorized ON public.services;
CREATE POLICY services_insert_authorized ON public.services
  FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('catalog.services.manage'));
CREATE POLICY services_update_authorized ON public.services
  FOR UPDATE TO authenticated USING (app_private.has_permission('catalog.services.manage'))
  WITH CHECK (app_private.has_permission('catalog.services.manage'));
CREATE POLICY services_delete_authorized ON public.services
  FOR DELETE TO authenticated USING (app_private.has_permission('catalog.services.manage'));

DROP POLICY IF EXISTS service_translations_read_published_or_authorized ON public.service_translations;
CREATE POLICY service_translations_read_published_anon ON public.service_translations
  FOR SELECT TO anon
  USING (EXISTS (SELECT 1 FROM public.services s WHERE s.id = service_id AND s.status = 'published'));
CREATE POLICY service_translations_read_published_or_authorized ON public.service_translations
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.services s
      WHERE s.id = service_id
        AND (s.status = 'published' OR app_private.has_permission('catalog.services.read'))
    )
  );
DROP POLICY IF EXISTS service_translations_manage_authorized ON public.service_translations;
CREATE POLICY service_translations_insert_authorized ON public.service_translations
  FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('catalog.services.manage'));
CREATE POLICY service_translations_update_authorized ON public.service_translations
  FOR UPDATE TO authenticated USING (app_private.has_permission('catalog.services.manage'))
  WITH CHECK (app_private.has_permission('catalog.services.manage'));
CREATE POLICY service_translations_delete_authorized ON public.service_translations
  FOR DELETE TO authenticated USING (app_private.has_permission('catalog.services.manage'));

DROP POLICY IF EXISTS service_prices_read_active_published ON public.service_prices;
CREATE POLICY service_prices_read_active_anon ON public.service_prices
  FOR SELECT TO anon
  USING (
    is_active AND valid_from <= now() AND (valid_until IS NULL OR valid_until > now())
    AND EXISTS (SELECT 1 FROM public.services s WHERE s.id = service_id AND s.status = 'published')
  );
CREATE POLICY service_prices_read_active_authenticated ON public.service_prices
  FOR SELECT TO authenticated
  USING (
    (
      is_active AND valid_from <= now() AND (valid_until IS NULL OR valid_until > now())
      AND EXISTS (SELECT 1 FROM public.services s WHERE s.id = service_id AND s.status = 'published')
    )
    OR app_private.has_permission('catalog.pricing.manage')
    OR app_private.has_permission('catalog.services.read')
  );
DROP POLICY IF EXISTS service_prices_manage_authorized ON public.service_prices;
CREATE POLICY service_prices_insert_authorized ON public.service_prices
  FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('catalog.pricing.manage'));
CREATE POLICY service_prices_update_authorized ON public.service_prices
  FOR UPDATE TO authenticated USING (app_private.has_permission('catalog.pricing.manage'))
  WITH CHECK (app_private.has_permission('catalog.pricing.manage'));
CREATE POLICY service_prices_delete_authorized ON public.service_prices
  FOR DELETE TO authenticated USING (app_private.has_permission('catalog.pricing.manage'));

DROP POLICY IF EXISTS quote_requests_submit_public ON public.quote_requests;
CREATE POLICY quote_requests_submit_public_anon ON public.quote_requests
  FOR INSERT TO anon
  WITH CHECK (
    customer_user_id IS NULL AND organization_id IS NULL
    AND status = 'new' AND assigned_to IS NULL AND internal_notes IS NULL
    AND priority = 'normal' AND source IN ('website','android','other')
  );
CREATE POLICY quote_requests_submit_authenticated ON public.quote_requests
  FOR INSERT TO authenticated
  WITH CHECK (
    (customer_user_id IS NULL OR customer_user_id = (SELECT auth.uid()))
    AND (organization_id IS NULL OR app_private.is_organization_member(organization_id))
    AND status = 'new' AND assigned_to IS NULL AND internal_notes IS NULL
    AND priority = 'normal' AND source IN ('website','android','other')
  );

DROP POLICY IF EXISTS system_settings_read_public_or_authorized ON public.system_settings;
CREATE POLICY system_settings_read_public_anon ON public.system_settings
  FOR SELECT TO anon USING (is_public);
CREATE POLICY system_settings_read_public_authenticated ON public.system_settings
  FOR SELECT TO authenticated
  USING (is_public OR app_private.has_permission('settings.manage'));
DROP POLICY IF EXISTS system_settings_manage_authorized ON public.system_settings;
CREATE POLICY system_settings_insert_authorized ON public.system_settings
  FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('settings.manage'));
CREATE POLICY system_settings_update_authorized ON public.system_settings
  FOR UPDATE TO authenticated USING (app_private.has_permission('settings.manage'))
  WITH CHECK (app_private.has_permission('settings.manage'));
CREATE POLICY system_settings_delete_authorized ON public.system_settings
  FOR DELETE TO authenticated USING (app_private.has_permission('settings.manage'));

DROP POLICY IF EXISTS user_role_assignments_manage_authorized ON public.user_role_assignments;
CREATE POLICY user_role_assignments_insert_authorized ON public.user_role_assignments
  FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('users.roles.manage'));
CREATE POLICY user_role_assignments_update_authorized ON public.user_role_assignments
  FOR UPDATE TO authenticated USING (app_private.has_permission('users.roles.manage'))
  WITH CHECK (app_private.has_permission('users.roles.manage'));
CREATE POLICY user_role_assignments_delete_authorized ON public.user_role_assignments
  FOR DELETE TO authenticated USING (app_private.has_permission('users.roles.manage'));

CREATE OR REPLACE FUNCTION app_private.assign_quote_reference()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  NEW.reference_code := 'QR-' || to_char(now(), 'YYYYMMDD') || '-' ||
    lpad(nextval('public.quote_request_reference_seq')::text, 6, '0');
  NEW.created_at := now();
  NEW.updated_at := now();
  NEW.status := 'new';
  NEW.priority := 'normal';
  NEW.assigned_to := NULL;
  NEW.internal_notes := NULL;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.assign_quote_reference() FROM PUBLIC, anon, authenticated, service_role;

CREATE INDEX IF NOT EXISTS idx_audit_logs_actor_user_id ON public.audit_logs(actor_user_id);
CREATE INDEX IF NOT EXISTS idx_customer_organizations_created_by ON public.customer_organizations(created_by);
CREATE INDEX IF NOT EXISTS idx_organization_memberships_invited_by ON public.organization_memberships(invited_by);
CREATE INDEX IF NOT EXISTS idx_quote_status_history_changed_by ON public.quote_request_status_history(changed_by);
CREATE INDEX IF NOT EXISTS idx_quote_requests_budget_currency ON public.quote_requests(budget_currency);
CREATE INDEX IF NOT EXISTS idx_quote_requests_service_id ON public.quote_requests(service_id);
CREATE INDEX IF NOT EXISTS idx_role_permissions_permission_id ON public.role_permissions(permission_id);
CREATE INDEX IF NOT EXISTS idx_service_prices_created_by ON public.service_prices(created_by);
CREATE INDEX IF NOT EXISTS idx_service_prices_currency_code ON public.service_prices(currency_code);
CREATE INDEX IF NOT EXISTS idx_services_created_by ON public.services(created_by);
CREATE INDEX IF NOT EXISTS idx_system_settings_updated_by ON public.system_settings(updated_by);
CREATE INDEX IF NOT EXISTS idx_user_role_assignments_assigned_by ON public.user_role_assignments(assigned_by);
CREATE INDEX IF NOT EXISTS idx_user_role_assignments_role_id ON public.user_role_assignments(role_id);
