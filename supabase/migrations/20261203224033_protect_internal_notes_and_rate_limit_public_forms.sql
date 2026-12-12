CREATE TABLE IF NOT EXISTS public.order_internal_notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  note text NOT NULL,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_order_internal_notes_order_created
  ON public.order_internal_notes(order_id,created_at DESC);

CREATE TABLE IF NOT EXISTS public.quote_request_internal_notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_request_id uuid NOT NULL REFERENCES public.quote_requests(id) ON DELETE CASCADE,
  note text NOT NULL,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_quote_request_internal_notes_request
  ON public.quote_request_internal_notes(quote_request_id,created_at DESC);

CREATE TABLE IF NOT EXISTS public.customer_contact_internal_notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  contact_id uuid NOT NULL REFERENCES public.customer_contacts(id) ON DELETE CASCADE,
  note text NOT NULL,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_customer_contact_internal_notes_contact
  ON public.customer_contact_internal_notes(contact_id,created_at DESC);

ALTER TABLE public.order_internal_notes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quote_request_internal_notes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_contact_internal_notes ENABLE ROW LEVEL SECURITY;

CREATE POLICY order_internal_notes_staff_read ON public.order_internal_notes
FOR SELECT TO authenticated USING (
  app_private.has_permission('sales.quotes.read')
  OR app_private.has_permission('sales.quotes.manage')
  OR app_private.has_permission('finance.read')
  OR app_private.has_permission('finance.manage')
);
CREATE POLICY order_internal_notes_staff_insert ON public.order_internal_notes
FOR INSERT TO authenticated WITH CHECK (
  created_by=(SELECT auth.uid())
  AND (app_private.has_permission('sales.quotes.manage') OR app_private.has_permission('finance.manage'))
);
CREATE POLICY order_internal_notes_staff_update ON public.order_internal_notes
FOR UPDATE TO authenticated
USING (app_private.has_permission('sales.quotes.manage') OR app_private.has_permission('finance.manage'))
WITH CHECK (app_private.has_permission('sales.quotes.manage') OR app_private.has_permission('finance.manage'));
CREATE POLICY order_internal_notes_staff_delete ON public.order_internal_notes
FOR DELETE TO authenticated
USING (app_private.has_permission('sales.quotes.manage') OR app_private.has_permission('finance.manage'));

CREATE POLICY quote_request_internal_notes_staff_read ON public.quote_request_internal_notes
FOR SELECT TO authenticated USING (
  app_private.has_permission('sales.quotes.read') OR app_private.has_permission('sales.quotes.manage')
);
CREATE POLICY quote_request_internal_notes_staff_insert ON public.quote_request_internal_notes
FOR INSERT TO authenticated WITH CHECK (
  created_by=(SELECT auth.uid()) AND app_private.has_permission('sales.quotes.manage')
);
CREATE POLICY quote_request_internal_notes_staff_update ON public.quote_request_internal_notes
FOR UPDATE TO authenticated USING (app_private.has_permission('sales.quotes.manage'))
WITH CHECK (app_private.has_permission('sales.quotes.manage'));
CREATE POLICY quote_request_internal_notes_staff_delete ON public.quote_request_internal_notes
FOR DELETE TO authenticated USING (app_private.has_permission('sales.quotes.manage'));

CREATE POLICY customer_contact_internal_notes_staff_read ON public.customer_contact_internal_notes
FOR SELECT TO authenticated USING (
  app_private.has_permission('crm.contacts.read') OR app_private.has_permission('crm.contacts.manage')
);
CREATE POLICY customer_contact_internal_notes_staff_insert ON public.customer_contact_internal_notes
FOR INSERT TO authenticated WITH CHECK (
  created_by=(SELECT auth.uid()) AND app_private.has_permission('crm.contacts.manage')
);
CREATE POLICY customer_contact_internal_notes_staff_update ON public.customer_contact_internal_notes
FOR UPDATE TO authenticated USING (app_private.has_permission('crm.contacts.manage'))
WITH CHECK (app_private.has_permission('crm.contacts.manage'));
CREATE POLICY customer_contact_internal_notes_staff_delete ON public.customer_contact_internal_notes
FOR DELETE TO authenticated USING (app_private.has_permission('crm.contacts.manage'));

CREATE TRIGGER audit_order_internal_notes
AFTER INSERT OR UPDATE OR DELETE ON public.order_internal_notes
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
CREATE TRIGGER audit_quote_request_internal_notes
AFTER INSERT OR UPDATE OR DELETE ON public.quote_request_internal_notes
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
CREATE TRIGGER audit_customer_contact_internal_notes
AFTER INSERT OR UPDATE OR DELETE ON public.customer_contact_internal_notes
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();

-- Customers see only the non-internal order projection.
REVOKE SELECT ON public.orders FROM PUBLIC,anon,authenticated;
GRANT SELECT (
  id,order_number,user_id,organization_id,status,currency_code,coupon_id,
  subtotal,discount_total,tax_total,total_amount,customer_note,created_at,updated_at
) ON public.orders TO authenticated;
REVOKE UPDATE(internal_note) ON public.orders FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE VIEW public.orders_api
WITH (security_invoker=true)
AS
SELECT
  id,order_number,user_id,organization_id,status,currency_code,coupon_id,
  subtotal,discount_total,tax_total,total_amount,customer_note,created_at,updated_at
FROM public.orders;
GRANT SELECT ON public.orders_api TO authenticated;

-- Remove the internal quote-request notes from all customer-visible grants.
REVOKE SELECT ON public.quote_requests FROM anon;
REVOKE SELECT (internal_notes) ON public.quote_requests FROM PUBLIC,anon,authenticated;
GRANT SELECT (
  id,reference_code,customer_user_id,organization_id,requester_name,organization_name,
  sector,phone,whatsapp,email,country_code,city,service_id,description,estimated_budget,
  budget_currency,expected_timeline,preferred_contact_method,dynamic_answers,source,
  status,priority,assigned_to,created_at,updated_at
) ON public.quote_requests TO authenticated;

CREATE OR REPLACE VIEW public.quote_requests_api
WITH (security_invoker=true)
AS
SELECT
  id,reference_code,requester_name,organization_name,sector,phone,whatsapp,email,
  country_code,city,service_id,description,estimated_budget,budget_currency,
  expected_timeline,preferred_contact_method,dynamic_answers,source,status,created_at,updated_at
FROM public.quote_requests;
GRANT SELECT ON public.quote_requests_api TO authenticated;

-- Organization contacts expose business contact details, not staff notes.
REVOKE SELECT ON public.customer_contacts FROM PUBLIC,anon,authenticated;
GRANT SELECT (
  id,organization_id,user_id,full_name,job_title,email,phone,whatsapp,
  preferred_contact_method,is_primary,is_billing_contact,is_technical_contact,
  created_by,updated_by,created_at,updated_at
) ON public.customer_contacts TO authenticated;
REVOKE INSERT,UPDATE ON public.customer_contacts FROM PUBLIC,anon,authenticated;
GRANT INSERT (
  organization_id,user_id,full_name,job_title,email,phone,whatsapp,
  preferred_contact_method,is_primary,is_billing_contact,is_technical_contact,
  created_by,updated_by
) ON public.customer_contacts TO authenticated;
GRANT UPDATE (
  user_id,full_name,job_title,email,phone,whatsapp,preferred_contact_method,
  is_primary,is_billing_contact,is_technical_contact,updated_by
) ON public.customer_contacts TO authenticated;

CREATE OR REPLACE VIEW public.customer_contacts_api
WITH (security_invoker=true)
AS
SELECT
  id,organization_id,user_id,full_name,job_title,email,phone,whatsapp,
  preferred_contact_method,is_primary,is_billing_contact,is_technical_contact,
  created_at,updated_at
FROM public.customer_contacts;
GRANT SELECT ON public.customer_contacts_api TO authenticated;

REVOKE SELECT ON public.order_internal_notes,public.quote_request_internal_notes,
  public.customer_contact_internal_notes FROM PUBLIC,anon;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.order_internal_notes,
  public.quote_request_internal_notes,public.customer_contact_internal_notes TO authenticated;
GRANT ALL ON public.order_internal_notes,public.quote_request_internal_notes,
  public.customer_contact_internal_notes TO service_role;

-- These tables are internal; do not expose them to anonymous API consumers.
REVOKE SELECT ON public.orders,public.order_items,public.order_status_history,
  public.contracts,public.contract_documents,public.subscriptions,public.subscription_cycles,
  public.opportunities,public.customer_interactions,public.notifications,
  public.user_notification_preferences,public.device_tokens,
  public.departments,public.staff_members,public.teams,public.team_memberships,public.staff_skills,
  public.customer_contacts,public.lead_sources,public.market_segments,public.competitors,
  public.competitor_services,public.report_sources,public.market_observations,
  public.market_trends,public.market_reports,public.market_report_sources,public.api_integrations
FROM anon;
REVOKE ALL ON public.api_integrations FROM anon;

-- Private per-IP rate limiting for the public contact and quotation forms.
CREATE TABLE IF NOT EXISTS app_private.public_form_rate_limits (
  form_key text NOT NULL,
  bucket_hash text NOT NULL CHECK (bucket_hash ~ '^[a-f0-9]{64}$'),
  request_count integer NOT NULL DEFAULT 0 CHECK (request_count>=0),
  window_started_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(form_key,bucket_hash)
);
CREATE INDEX IF NOT EXISTS idx_public_form_rate_limits_updated
  ON app_private.public_form_rate_limits(updated_at);
ALTER TABLE app_private.public_form_rate_limits ENABLE ROW LEVEL SECURITY;
CREATE POLICY public_form_rate_limits_service_only
ON app_private.public_form_rate_limits FOR ALL TO service_role USING (true) WITH CHECK (true);
REVOKE ALL ON app_private.public_form_rate_limits FROM PUBLIC,anon,authenticated;
GRANT ALL ON app_private.public_form_rate_limits TO service_role;

CREATE OR REPLACE FUNCTION public.check_public_form_rate_limit(
  p_form_key text,
  p_bucket_hash text,
  p_limit integer DEFAULT 8,
  p_window_seconds integer DEFAULT 900
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_count integer;
BEGIN
  IF coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role'
     AND current_user<>'postgres' THEN
    RAISE EXCEPTION 'Service role required' USING ERRCODE='42501';
  END IF;
  IF p_form_key NOT IN ('contact','quote')
     OR p_bucket_hash !~ '^[a-f0-9]{64}$'
     OR p_limit NOT BETWEEN 1 AND 100
     OR p_window_seconds NOT BETWEEN 60 AND 86400 THEN
    RAISE EXCEPTION 'Invalid rate limit parameters' USING ERRCODE='22023';
  END IF;

  INSERT INTO app_private.public_form_rate_limits(form_key,bucket_hash,request_count,window_started_at,updated_at)
  VALUES(p_form_key,p_bucket_hash,1,now(),now())
  ON CONFLICT(form_key,bucket_hash) DO UPDATE
  SET request_count=CASE
        WHEN app_private.public_form_rate_limits.window_started_at <= now()-make_interval(secs=>p_window_seconds)
          THEN 1
        ELSE app_private.public_form_rate_limits.request_count+1
      END,
      window_started_at=CASE
        WHEN app_private.public_form_rate_limits.window_started_at <= now()-make_interval(secs=>p_window_seconds)
          THEN now()
        ELSE app_private.public_form_rate_limits.window_started_at
      END,
      updated_at=now()
  WHERE app_private.public_form_rate_limits.window_started_at <= now()-make_interval(secs=>p_window_seconds)
     OR app_private.public_form_rate_limits.request_count < p_limit
  RETURNING request_count INTO v_count;

  RETURN v_count IS NOT NULL;
END;
$function$;
REVOKE ALL ON FUNCTION public.check_public_form_rate_limit(text,text,integer,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.check_public_form_rate_limit(text,text,integer,integer) TO service_role;

DO $cron$
BEGIN
  IF EXISTS (SELECT 1 FROM cron.job WHERE jobname='holool-clean-public-form-rate-limits') THEN
    PERFORM cron.unschedule(jobid) FROM cron.job WHERE jobname='holool-clean-public-form-rate-limits';
  END IF;
  PERFORM cron.schedule(
    'holool-clean-public-form-rate-limits',
    '15 3 * * *',
    'DELETE FROM app_private.public_form_rate_limits WHERE updated_at < now() - interval ''2 days'';'
  );
END;
$cron$;
