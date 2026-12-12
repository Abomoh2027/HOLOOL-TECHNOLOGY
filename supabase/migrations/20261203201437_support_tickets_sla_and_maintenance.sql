INSERT INTO public.permissions (key,module,action,description) VALUES
 ('support.contracts.read','support.contracts','read','Read maintenance contracts and assets'),
 ('support.contracts.manage','support.contracts','manage','Manage maintenance contracts, assets, and visits')
ON CONFLICT (key) DO NOTHING;

INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id
FROM public.roles r CROSS JOIN public.permissions p
WHERE r.key IN ('super_admin','system_admin','general_manager','support_manager')
  AND p.key IN ('support.contracts.read','support.contracts.manage')
ON CONFLICT DO NOTHING;

CREATE TABLE IF NOT EXISTS public.sla_policies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  priority text NOT NULL CHECK (priority IN ('low','normal','high','urgent')),
  first_response_minutes integer CHECK (first_response_minutes IS NULL OR first_response_minutes > 0),
  resolution_minutes integer CHECK (resolution_minutes IS NULL OR resolution_minutes > 0),
  business_hours_only boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT false,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(trim(name)) > 0)
);

CREATE TABLE IF NOT EXISTS public.support_tickets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_number text NOT NULL UNIQUE,
  requester_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE RESTRICT,
  project_id uuid REFERENCES public.projects(id) ON DELETE SET NULL,
  subject text NOT NULL,
  description text NOT NULL,
  category text,
  priority text NOT NULL DEFAULT 'normal'
    CHECK (priority IN ('low','normal','high','urgent')),
  status text NOT NULL DEFAULT 'new'
    CHECK (status IN ('new','open','in_progress','waiting_customer','waiting_vendor','resolved','closed','cancelled')),
  sla_policy_id uuid REFERENCES public.sla_policies(id) ON DELETE SET NULL,
  assigned_to uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  first_response_due_at timestamptz,
  resolution_due_at timestamptz,
  first_response_at timestamptz,
  resolved_at timestamptz,
  closed_at timestamptz,
  source text NOT NULL DEFAULT 'website'
    CHECK (source IN ('website','android','admin')),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  archived_at timestamptz,
  CHECK (length(trim(subject)) >= 3),
  CHECK (length(trim(description)) >= 10),
  CHECK (organization_id IS NOT NULL OR project_id IS NULL)
);

CREATE SEQUENCE IF NOT EXISTS public.support_ticket_number_seq;

CREATE TABLE IF NOT EXISTS public.ticket_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_id uuid NOT NULL REFERENCES public.support_tickets(id) ON DELETE CASCADE,
  sender_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  body text NOT NULL,
  is_internal boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(trim(body)) > 0)
);

CREATE TABLE IF NOT EXISTS public.ticket_status_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_id uuid NOT NULL REFERENCES public.support_tickets(id) ON DELETE RESTRICT,
  from_status text,
  to_status text NOT NULL,
  changed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  changed_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.ticket_ratings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_id uuid NOT NULL REFERENCES public.support_tickets(id) ON DELETE RESTRICT,
  customer_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  rating smallint NOT NULL CHECK (rating BETWEEN 1 AND 5),
  feedback text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (ticket_id,customer_user_id)
);

CREATE TABLE IF NOT EXISTS public.maintenance_contracts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  contract_number text NOT NULL UNIQUE,
  customer_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE RESTRICT,
  name text NOT NULL,
  scope_of_work text,
  coverage text,
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','pending','active','suspended','expired','cancelled')),
  start_date date,
  end_date date,
  renewal_mode text NOT NULL DEFAULT 'manual'
    CHECK (renewal_mode IN ('manual','automatic')),
  price_amount numeric(18,4) CHECK (price_amount IS NULL OR price_amount >= 0),
  currency_code text REFERENCES public.currencies(code) ON DELETE RESTRICT,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (customer_user_id IS NOT NULL OR organization_id IS NOT NULL),
  CHECK (end_date IS NULL OR start_date IS NULL OR end_date >= start_date),
  CHECK (length(trim(name)) > 0)
);

CREATE SEQUENCE IF NOT EXISTS public.maintenance_contract_number_seq;

CREATE TABLE IF NOT EXISTS public.maintenance_assets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  contract_id uuid NOT NULL REFERENCES public.maintenance_contracts(id) ON DELETE CASCADE,
  asset_type text NOT NULL,
  name text NOT NULL,
  manufacturer text,
  model text,
  serial_number text,
  location text,
  installed_at date,
  status text NOT NULL DEFAULT 'active'
    CHECK (status IN ('active','inactive','under_repair','retired')),
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(trim(asset_type)) > 0),
  CHECK (length(trim(name)) > 0)
);

CREATE TABLE IF NOT EXISTS public.maintenance_visits (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  contract_id uuid NOT NULL REFERENCES public.maintenance_contracts(id) ON DELETE RESTRICT,
  asset_id uuid REFERENCES public.maintenance_assets(id) ON DELETE SET NULL,
  visit_number text NOT NULL UNIQUE,
  visit_type text NOT NULL DEFAULT 'preventive'
    CHECK (visit_type IN ('preventive','corrective','inspection','installation','remote_support')),
  status text NOT NULL DEFAULT 'scheduled'
    CHECK (status IN ('scheduled','confirmed','in_progress','completed','cancelled','missed')),
  scheduled_at timestamptz NOT NULL,
  started_at timestamptz,
  completed_at timestamptz,
  assigned_to uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  customer_contact_name text,
  location text,
  summary text,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE SEQUENCE IF NOT EXISTS public.maintenance_visit_number_seq;

CREATE TABLE IF NOT EXISTS public.maintenance_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  visit_id uuid NOT NULL REFERENCES public.maintenance_visits(id) ON DELETE RESTRICT,
  file_metadata_id uuid REFERENCES public.files_metadata(id) ON DELETE RESTRICT,
  performed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  work_performed text NOT NULL,
  findings text,
  recommendations text,
  parts_used jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(parts_used)='array'),
  customer_acknowledged boolean NOT NULL DEFAULT false,
  customer_acknowledged_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(trim(work_performed)) > 0)
);

CREATE TABLE IF NOT EXISTS public.ticket_attachments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_id uuid NOT NULL REFERENCES public.support_tickets(id) ON DELETE CASCADE,
  file_metadata_id uuid NOT NULL REFERENCES public.files_metadata(id) ON DELETE RESTRICT,
  uploaded_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (ticket_id,file_metadata_id)
);

CREATE SEQUENCE IF NOT EXISTS public.maintenance_visit_number_seq;

CREATE OR REPLACE FUNCTION app_private.can_access_ticket(target_ticket_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.support_tickets t
    WHERE t.id=target_ticket_id
      AND (
        t.requester_user_id=(SELECT auth.uid())
        OR (t.organization_id IS NOT NULL AND app_private.is_organization_member(t.organization_id))
        OR (t.project_id IS NOT NULL AND app_private.can_access_project(t.project_id))
        OR t.assigned_to=(SELECT auth.uid())
        OR app_private.has_permission('support.read')
        OR app_private.has_permission('support.manage')
      )
  );
$function$;

CREATE OR REPLACE FUNCTION app_private.can_manage_ticket(target_ticket_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.support_tickets t
    WHERE t.id=target_ticket_id
      AND (
        t.assigned_to=(SELECT auth.uid())
        OR app_private.has_permission('support.manage')
      )
  );
$function$;

CREATE OR REPLACE FUNCTION app_private.assign_support_ticket_number()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  policy_row public.sla_policies%ROWTYPE;
BEGIN
  NEW.ticket_number := 'TK-' || to_char(now(),'YYYYMMDD') || '-' ||
    lpad(nextval('public.support_ticket_number_seq')::text,6,'0');
  NEW.requester_user_id := (SELECT auth.uid());
  NEW.created_by := (SELECT auth.uid());
  NEW.status := 'new';
  NEW.priority := 'normal';
  NEW.assigned_to := NULL;
  NEW.created_at := now();
  NEW.updated_at := now();

  SELECT * INTO policy_row
  FROM public.sla_policies
  WHERE priority='normal' AND is_active
  ORDER BY created_at DESC LIMIT 1;

  IF FOUND THEN
    NEW.sla_policy_id := policy_row.id;
    IF policy_row.first_response_minutes IS NOT NULL THEN
      NEW.first_response_due_at := now() + make_interval(mins => policy_row.first_response_minutes);
    END IF;
    IF policy_row.resolution_minutes IS NOT NULL THEN
      NEW.resolution_due_at := now() + make_interval(mins => policy_row.resolution_minutes);
    END IF;
  ELSE
    NEW.sla_policy_id := NULL;
    NEW.first_response_due_at := NULL;
    NEW.resolution_due_at := NULL;
  END IF;

  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.track_ticket_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF TG_OP='INSERT' THEN
    INSERT INTO public.ticket_status_history(ticket_id,from_status,to_status,changed_by)
    VALUES(NEW.id,NULL,NEW.status,auth.uid());
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    INSERT INTO public.ticket_status_history(ticket_id,from_status,to_status,changed_by)
    VALUES(NEW.id,OLD.status,NEW.status,auth.uid());
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.enforce_ticket_message_rules()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
DECLARE
  is_support_staff boolean;
BEGIN
  NEW.sender_user_id := (SELECT auth.uid());
  is_support_staff := app_private.has_permission('support.manage');

  IF NOT is_support_staff THEN
    NEW.is_internal := false;
  END IF;

  IF NOT app_private.can_access_ticket(NEW.ticket_id) THEN
    RAISE EXCEPTION 'Ticket is not accessible';
  END IF;

  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.apply_ticket_message_response()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  is_staff boolean;
BEGIN
  is_staff := app_private.has_permission('support.manage');
  IF is_staff THEN
    UPDATE public.support_tickets
    SET first_response_at=COALESCE(first_response_at,now()),
        status=CASE WHEN status IN ('new','waiting_customer') THEN 'in_progress' ELSE status END,
        updated_at=now()
    WHERE id=NEW.ticket_id;
  ELSE
    UPDATE public.support_tickets
    SET status=CASE WHEN status IN ('waiting_customer','resolved') THEN 'open' ELSE status END,
        resolved_at=CASE WHEN status='resolved' THEN NULL ELSE resolved_at END,
        updated_at=now()
    WHERE id=NEW.ticket_id;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.assign_maintenance_contract_number()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  NEW.contract_number := 'MC-' || to_char(now(),'YYYYMMDD') || '-' ||
    lpad(nextval('public.maintenance_contract_number_seq')::text,6,'0');
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.assign_maintenance_visit_number()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  NEW.visit_number := 'MV-' || to_char(now(),'YYYYMMDD') || '-' ||
    lpad(nextval('public.maintenance_visit_number_seq')::text,6,'0');
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION app_private.can_access_ticket(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION app_private.can_manage_ticket(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION app_private.assign_support_ticket_number() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.track_ticket_status() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.enforce_ticket_message_rules() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.apply_ticket_message_response() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.assign_maintenance_contract_number() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.assign_maintenance_visit_number() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_private.can_access_ticket(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.can_manage_ticket(uuid) TO authenticated;

CREATE INDEX IF NOT EXISTS idx_support_tickets_requester_created ON public.support_tickets(requester_user_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_support_tickets_org_created ON public.support_tickets(organization_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_support_tickets_project_created ON public.support_tickets(project_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_support_tickets_status_priority_created ON public.support_tickets(status,priority,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_support_tickets_assigned_status ON public.support_tickets(assigned_to,status);
CREATE INDEX IF NOT EXISTS idx_ticket_messages_ticket_created ON public.ticket_messages(ticket_id,created_at);
CREATE INDEX IF NOT EXISTS idx_ticket_status_history_ticket ON public.ticket_status_history(ticket_id,changed_at DESC);
CREATE INDEX IF NOT EXISTS idx_ticket_ratings_ticket ON public.ticket_ratings(ticket_id);
CREATE INDEX IF NOT EXISTS idx_maintenance_contracts_org_status ON public.maintenance_contracts(organization_id,status);
CREATE INDEX IF NOT EXISTS idx_maintenance_contracts_customer_status ON public.maintenance_contracts(customer_user_id,status);
CREATE INDEX IF NOT EXISTS idx_maintenance_assets_contract ON public.maintenance_assets(contract_id,status);
CREATE INDEX IF NOT EXISTS idx_maintenance_visits_contract_schedule ON public.maintenance_visits(contract_id,scheduled_at);
CREATE INDEX IF NOT EXISTS idx_maintenance_visits_assigned_schedule ON public.maintenance_visits(assigned_to,scheduled_at);
CREATE INDEX IF NOT EXISTS idx_maintenance_reports_visit ON public.maintenance_reports(visit_id);
CREATE INDEX IF NOT EXISTS idx_ticket_attachments_ticket ON public.ticket_attachments(ticket_id);

ALTER TABLE public.sla_policies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ticket_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ticket_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ticket_ratings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.maintenance_contracts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.maintenance_assets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.maintenance_visits ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.maintenance_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ticket_attachments ENABLE ROW LEVEL SECURITY;

CREATE POLICY sla_policies_read_support ON public.sla_policies
FOR SELECT TO authenticated
USING (app_private.has_permission('support.manage'));
CREATE POLICY sla_policies_manage ON public.sla_policies
FOR ALL TO authenticated
USING (app_private.has_permission('support.manage'))
WITH CHECK (app_private.has_permission('support.manage'));

CREATE POLICY support_tickets_read_customer_or_staff ON public.support_tickets
FOR SELECT TO authenticated
USING (app_private.can_access_ticket(id));
CREATE POLICY support_tickets_insert_customer ON public.support_tickets
FOR INSERT TO authenticated
WITH CHECK (
  requester_user_id=(SELECT auth.uid())
  AND created_by=(SELECT auth.uid())
  AND status='new'
  AND priority='normal'
  AND assigned_to IS NULL
  AND (
    (organization_id IS NULL AND project_id IS NULL)
    OR (organization_id IS NOT NULL AND app_private.is_organization_member(organization_id))
  )
  AND (project_id IS NULL OR app_private.can_access_project(project_id))
);
CREATE POLICY support_tickets_update_staff ON public.support_tickets
FOR UPDATE TO authenticated
USING (app_private.has_permission('support.manage'))
WITH CHECK (app_private.has_permission('support.manage'));

CREATE POLICY ticket_messages_read_customer_or_staff ON public.ticket_messages
FOR SELECT TO authenticated
USING (
  app_private.can_access_ticket(ticket_id)
  AND (NOT is_internal OR app_private.has_permission('support.manage'))
);
CREATE POLICY ticket_messages_insert_customer_or_staff ON public.ticket_messages
FOR INSERT TO authenticated
WITH CHECK (
  sender_user_id=(SELECT auth.uid())
  AND app_private.can_access_ticket(ticket_id)
  AND (NOT is_internal OR app_private.has_permission('support.manage'))
);
CREATE POLICY ticket_messages_update_author_or_staff ON public.ticket_messages
FOR UPDATE TO authenticated
USING (sender_user_id=(SELECT auth.uid()) OR app_private.has_permission('support.manage'))
WITH CHECK (sender_user_id=(SELECT auth.uid()) OR app_private.has_permission('support.manage'));
CREATE POLICY ticket_messages_delete_staff ON public.ticket_messages
FOR DELETE TO authenticated
USING (app_private.has_permission('support.manage'));

CREATE POLICY ticket_status_history_read ON public.ticket_status_history
FOR SELECT TO authenticated
USING (app_private.can_access_ticket(ticket_id));

CREATE POLICY ticket_ratings_read_customer_or_staff ON public.ticket_ratings
FOR SELECT TO authenticated
USING (customer_user_id=(SELECT auth.uid()) OR app_private.has_permission('support.read'));
CREATE POLICY ticket_ratings_insert_customer ON public.ticket_ratings
FOR INSERT TO authenticated
WITH CHECK (
  customer_user_id=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.support_tickets t
    WHERE t.id=ticket_id
      AND t.requester_user_id=(SELECT auth.uid())
      AND t.status IN ('resolved','closed')
  )
);

CREATE POLICY maintenance_contracts_read_customer_or_staff ON public.maintenance_contracts
FOR SELECT TO authenticated
USING (
  customer_user_id=(SELECT auth.uid())
  OR (organization_id IS NOT NULL AND app_private.is_organization_member(organization_id))
  OR app_private.has_permission('support.contracts.read')
  OR app_private.has_permission('support.contracts.manage')
);
CREATE POLICY maintenance_contracts_insert_staff ON public.maintenance_contracts
FOR INSERT TO authenticated
WITH CHECK (
  app_private.has_permission('support.contracts.manage')
  AND created_by=(SELECT auth.uid())
);
CREATE POLICY maintenance_contracts_update_staff ON public.maintenance_contracts
FOR UPDATE TO authenticated
USING (app_private.has_permission('support.contracts.manage'))
WITH CHECK (app_private.has_permission('support.contracts.manage'));

CREATE POLICY maintenance_assets_read_customer_or_staff ON public.maintenance_assets
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.maintenance_contracts c
    WHERE c.id=contract_id
      AND (
        c.customer_user_id=(SELECT auth.uid())
        OR (c.organization_id IS NOT NULL AND app_private.is_organization_member(c.organization_id))
        OR app_private.has_permission('support.contracts.read')
        OR app_private.has_permission('support.contracts.manage')
      )
  )
);
CREATE POLICY maintenance_assets_manage_staff ON public.maintenance_assets
FOR ALL TO authenticated
USING (app_private.has_permission('support.contracts.manage'))
WITH CHECK (app_private.has_permission('support.contracts.manage'));

CREATE POLICY maintenance_visits_read_customer_or_staff ON public.maintenance_visits
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.maintenance_contracts c
    WHERE c.id=contract_id
      AND (
        c.customer_user_id=(SELECT auth.uid())
        OR (c.organization_id IS NOT NULL AND app_private.is_organization_member(c.organization_id))
        OR app_private.has_permission('support.contracts.read')
        OR app_private.has_permission('support.contracts.manage')
        OR assigned_to=(SELECT auth.uid())
      )
  )
);
CREATE POLICY maintenance_visits_manage_staff ON public.maintenance_visits
FOR ALL TO authenticated
USING (app_private.has_permission('support.contracts.manage'))
WITH CHECK (app_private.has_permission('support.contracts.manage'));

CREATE POLICY maintenance_reports_read_customer_or_staff ON public.maintenance_reports
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.maintenance_visits v
    JOIN public.maintenance_contracts c ON c.id=v.contract_id
    WHERE v.id=visit_id
      AND (
        c.customer_user_id=(SELECT auth.uid())
        OR (c.organization_id IS NOT NULL AND app_private.is_organization_member(c.organization_id))
        OR app_private.has_permission('support.contracts.read')
        OR app_private.has_permission('support.contracts.manage')
      )
  )
);
CREATE POLICY maintenance_reports_manage_staff ON public.maintenance_reports
FOR ALL TO authenticated
USING (app_private.has_permission('support.contracts.manage'))
WITH CHECK (app_private.has_permission('support.contracts.manage'));

CREATE POLICY ticket_attachments_read_customer_or_staff ON public.ticket_attachments
FOR SELECT TO authenticated
USING (app_private.can_access_ticket(ticket_id));
CREATE POLICY ticket_attachments_insert_customer_or_staff ON public.ticket_attachments
FOR INSERT TO authenticated
WITH CHECK (
  uploaded_by=(SELECT auth.uid())
  AND app_private.can_access_ticket(ticket_id)
);

GRANT SELECT ON public.sla_policies, public.support_tickets, public.ticket_messages,
  public.ticket_status_history, public.ticket_ratings, public.maintenance_contracts,
  public.maintenance_assets, public.maintenance_visits, public.maintenance_reports,
  public.ticket_attachments TO authenticated;
GRANT INSERT ON public.support_tickets, public.ticket_messages, public.ticket_ratings,
  public.ticket_attachments TO authenticated;
GRANT UPDATE ON public.support_tickets, public.ticket_messages TO authenticated;
GRANT INSERT,UPDATE,DELETE ON public.sla_policies, public.maintenance_contracts,
  public.maintenance_assets, public.maintenance_visits, public.maintenance_reports TO authenticated;
GRANT UPDATE,DELETE ON public.ticket_attachments TO authenticated;
GRANT USAGE,SELECT ON SEQUENCE public.support_ticket_number_seq TO authenticated;
GRANT USAGE,SELECT ON SEQUENCE public.maintenance_contract_number_seq TO authenticated;
GRANT USAGE,SELECT ON SEQUENCE public.maintenance_visit_number_seq TO authenticated;

DROP TRIGGER IF EXISTS assign_support_ticket_number_before_insert ON public.support_tickets;
CREATE TRIGGER assign_support_ticket_number_before_insert BEFORE INSERT ON public.support_tickets
FOR EACH ROW EXECUTE FUNCTION app_private.assign_support_ticket_number();
DROP TRIGGER IF EXISTS track_support_ticket_status_changes ON public.support_tickets;
CREATE TRIGGER track_support_ticket_status_changes AFTER INSERT OR UPDATE OF status ON public.support_tickets
FOR EACH ROW EXECUTE FUNCTION app_private.track_ticket_status();
DROP TRIGGER IF EXISTS enforce_ticket_message_rules_before_insert ON public.ticket_messages;
CREATE TRIGGER enforce_ticket_message_rules_before_insert BEFORE INSERT ON public.ticket_messages
FOR EACH ROW EXECUTE FUNCTION app_private.enforce_ticket_message_rules();
DROP TRIGGER IF EXISTS apply_ticket_message_after_insert ON public.ticket_messages;
CREATE TRIGGER apply_ticket_message_after_insert AFTER INSERT ON public.ticket_messages
FOR EACH ROW EXECUTE FUNCTION app_private.apply_ticket_message_response();

DROP TRIGGER IF EXISTS assign_maintenance_contract_number_before_insert ON public.maintenance_contracts;
CREATE TRIGGER assign_maintenance_contract_number_before_insert BEFORE INSERT ON public.maintenance_contracts
FOR EACH ROW EXECUTE FUNCTION app_private.assign_maintenance_contract_number();
DROP TRIGGER IF EXISTS assign_maintenance_visit_number_before_insert ON public.maintenance_visits;
CREATE TRIGGER assign_maintenance_visit_number_before_insert BEFORE INSERT ON public.maintenance_visits
FOR EACH ROW EXECUTE FUNCTION app_private.assign_maintenance_visit_number();

DROP TRIGGER IF EXISTS set_sla_policies_updated_at ON public.sla_policies;
CREATE TRIGGER set_sla_policies_updated_at BEFORE UPDATE ON public.sla_policies
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_support_tickets_updated_at ON public.support_tickets;
CREATE TRIGGER set_support_tickets_updated_at BEFORE UPDATE ON public.support_tickets
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_ticket_messages_updated_at ON public.ticket_messages;
CREATE TRIGGER set_ticket_messages_updated_at BEFORE UPDATE ON public.ticket_messages
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_maintenance_contracts_updated_at ON public.maintenance_contracts;
CREATE TRIGGER set_maintenance_contracts_updated_at BEFORE UPDATE ON public.maintenance_contracts
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_maintenance_assets_updated_at ON public.maintenance_assets;
CREATE TRIGGER set_maintenance_assets_updated_at BEFORE UPDATE ON public.maintenance_assets
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_maintenance_visits_updated_at ON public.maintenance_visits;
CREATE TRIGGER set_maintenance_visits_updated_at BEFORE UPDATE ON public.maintenance_visits
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_maintenance_reports_updated_at ON public.maintenance_reports;
CREATE TRIGGER set_maintenance_reports_updated_at BEFORE UPDATE ON public.maintenance_reports
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

DROP TRIGGER IF EXISTS audit_support_tickets ON public.support_tickets;
CREATE TRIGGER audit_support_tickets AFTER INSERT OR UPDATE OR DELETE ON public.support_tickets
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
DROP TRIGGER IF EXISTS audit_maintenance_contracts ON public.maintenance_contracts;
CREATE TRIGGER audit_maintenance_contracts AFTER INSERT OR UPDATE OR DELETE ON public.maintenance_contracts
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
