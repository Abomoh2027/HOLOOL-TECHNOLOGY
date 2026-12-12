CREATE TABLE IF NOT EXISTS public.quotes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_number text NOT NULL UNIQUE,
  quote_request_id uuid REFERENCES public.quote_requests(id) ON DELETE SET NULL,
  customer_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE SET NULL,
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','pending_approval','sent','revision_requested','accepted','rejected','expired','cancelled')),
  current_version integer NOT NULL DEFAULT 1 CHECK (current_version > 0),
  sent_at timestamptz,
  accepted_at timestamptz,
  rejected_at timestamptz,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  archived_at timestamptz,
  CHECK (customer_user_id IS NOT NULL OR organization_id IS NOT NULL OR quote_request_id IS NOT NULL)
);

CREATE SEQUENCE IF NOT EXISTS public.quote_number_seq;

CREATE TABLE IF NOT EXISTS public.quote_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_id uuid NOT NULL REFERENCES public.quotes(id) ON DELETE RESTRICT,
  version_number integer NOT NULL CHECK (version_number > 0),
  currency_code text NOT NULL REFERENCES public.currencies(code) ON DELETE RESTRICT,
  valid_until date,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','sent','superseded')),
  subtotal numeric(18,4) NOT NULL DEFAULT 0 CHECK (subtotal >= 0),
  discount_total numeric(18,4) NOT NULL DEFAULT 0 CHECK (discount_total >= 0),
  tax_total numeric(18,4) NOT NULL DEFAULT 0 CHECK (tax_total >= 0),
  total_amount numeric(18,4) NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
  terms text,
  customer_notes text,
  internal_notes text,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  sent_at timestamptz,
  UNIQUE (quote_id, version_number),
  CHECK (discount_total <= subtotal)
);

CREATE TABLE IF NOT EXISTS public.quote_version_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_version_id uuid NOT NULL REFERENCES public.quote_versions(id) ON DELETE RESTRICT,
  service_id uuid REFERENCES public.services(id) ON DELETE SET NULL,
  item_code text,
  description text NOT NULL,
  quantity numeric(18,4) NOT NULL CHECK (quantity > 0),
  unit_label text,
  unit_price numeric(18,4) NOT NULL CHECK (unit_price >= 0),
  discount_amount numeric(18,4) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
  tax_amount numeric(18,4) NOT NULL DEFAULT 0 CHECK (tax_amount >= 0),
  gross_amount numeric(18,4) GENERATED ALWAYS AS (round(quantity * unit_price, 4)) STORED,
  line_total numeric(18,4) GENERATED ALWAYS AS (round(quantity * unit_price - discount_amount + tax_amount, 4)) STORED,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT quote_item_description_not_blank CHECK (length(trim(description)) > 0),
  CONSTRAINT quote_item_discount_limit CHECK (discount_amount <= quantity * unit_price)
);

CREATE TABLE IF NOT EXISTS public.quote_responses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_id uuid NOT NULL REFERENCES public.quotes(id) ON DELETE RESTRICT,
  quote_version_id uuid NOT NULL REFERENCES public.quote_versions(id) ON DELETE RESTRICT,
  customer_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  decision text NOT NULL CHECK (decision IN ('accepted','rejected','revision_requested')),
  comment text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (quote_version_id, customer_user_id)
);

CREATE TABLE IF NOT EXISTS public.quote_status_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_id uuid NOT NULL REFERENCES public.quotes(id) ON DELETE RESTRICT,
  from_status text,
  to_status text NOT NULL,
  changed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  changed_at timestamptz NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION app_private.assign_quote_number()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  NEW.quote_number := 'QT-' || to_char(now(), 'YYYYMMDD') || '-' ||
    lpad(nextval('public.quote_number_seq')::text, 6, '0');
  NEW.created_at := now();
  NEW.updated_at := now();
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.recalculate_quote_version_totals()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  target_version uuid;
BEGIN
  target_version := COALESCE(NEW.quote_version_id, OLD.quote_version_id);
  UPDATE public.quote_versions qv
  SET
    subtotal = COALESCE(x.subtotal, 0),
    discount_total = COALESCE(x.discount_total, 0),
    tax_total = COALESCE(x.tax_total, 0),
    total_amount = COALESCE(x.total_amount, 0)
  FROM (
    SELECT
      COALESCE(sum(gross_amount),0) AS subtotal,
      COALESCE(sum(discount_amount),0) AS discount_total,
      COALESCE(sum(tax_amount),0) AS tax_total,
      COALESCE(sum(line_total),0) AS total_amount
    FROM public.quote_version_items
    WHERE quote_version_id = target_version
  ) x
  WHERE qv.id = target_version AND qv.status = 'draft';
  RETURN COALESCE(NEW, OLD);
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.apply_quote_response()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  new_status text;
BEGIN
  new_status := CASE NEW.decision
    WHEN 'accepted' THEN 'accepted'
    WHEN 'rejected' THEN 'rejected'
    ELSE 'revision_requested'
  END;

  UPDATE public.quotes q
  SET status = new_status,
      accepted_at = CASE WHEN NEW.decision='accepted' THEN now() ELSE q.accepted_at END,
      rejected_at = CASE WHEN NEW.decision='rejected' THEN now() ELSE q.rejected_at END,
      updated_at = now()
  WHERE q.id = NEW.quote_id
    AND q.current_version = (
      SELECT qv.version_number FROM public.quote_versions qv WHERE qv.id=NEW.quote_version_id
    )
    AND q.status = 'sent';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Quote is no longer awaiting a response';
  END IF;

  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.track_quote_header_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF TG_OP='INSERT' THEN
    INSERT INTO public.quote_status_history(quote_id,from_status,to_status,changed_by)
    VALUES(NEW.id,NULL,NEW.status,auth.uid());
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    INSERT INTO public.quote_status_history(quote_id,from_status,to_status,changed_by)
    VALUES(NEW.id,OLD.status,NEW.status,auth.uid());
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION app_private.assign_quote_number() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.recalculate_quote_version_totals() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.apply_quote_response() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.track_quote_header_status() FROM PUBLIC, anon, authenticated, service_role;

CREATE INDEX IF NOT EXISTS idx_quotes_customer_created ON public.quotes(customer_user_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_quotes_organization_created ON public.quotes(organization_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_quotes_status_created ON public.quotes(status,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_quote_versions_quote_version ON public.quote_versions(quote_id,version_number DESC);
CREATE INDEX IF NOT EXISTS idx_quote_version_items_version_sort ON public.quote_version_items(quote_version_id,sort_order);
CREATE INDEX IF NOT EXISTS idx_quote_responses_quote ON public.quote_responses(quote_id,created_at DESC);

ALTER TABLE public.quotes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quote_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quote_version_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quote_responses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quote_status_history ENABLE ROW LEVEL SECURITY;

CREATE POLICY quotes_read_authorized_or_customer ON public.quotes
FOR SELECT TO authenticated
USING (
  app_private.has_permission('sales.quotes.read')
  OR customer_user_id = (SELECT auth.uid())
  OR (organization_id IS NOT NULL AND app_private.is_organization_member(organization_id))
  OR (
    quote_request_id IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.quote_requests qr
      WHERE qr.id=quote_request_id AND (
        qr.customer_user_id=(SELECT auth.uid())
        OR (qr.organization_id IS NOT NULL AND app_private.is_organization_member(qr.organization_id))
      )
    )
  )
);
CREATE POLICY quotes_insert_sales ON public.quotes
FOR INSERT TO authenticated
WITH CHECK (app_private.has_permission('sales.quotes.manage') AND created_by=(SELECT auth.uid()));
CREATE POLICY quotes_update_sales ON public.quotes
FOR UPDATE TO authenticated
USING (app_private.has_permission('sales.quotes.manage'))
WITH CHECK (app_private.has_permission('sales.quotes.manage'));

CREATE POLICY quote_versions_read_authorized_or_customer ON public.quote_versions
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.quotes q
    WHERE q.id=quote_id
      AND (q.status <> 'draft' OR app_private.has_permission('sales.quotes.read'))
  )
);
CREATE POLICY quote_versions_insert_sales ON public.quote_versions
FOR INSERT TO authenticated
WITH CHECK (
  app_private.has_permission('sales.quotes.manage')
  AND created_by=(SELECT auth.uid())
  AND EXISTS (SELECT 1 FROM public.quotes q WHERE q.id=quote_id)
);
CREATE POLICY quote_versions_update_draft_sales ON public.quote_versions
FOR UPDATE TO authenticated
USING (app_private.has_permission('sales.quotes.manage') AND status='draft')
WITH CHECK (app_private.has_permission('sales.quotes.manage') AND status IN ('draft','sent','superseded'));

CREATE POLICY quote_items_read_authorized_or_customer ON public.quote_version_items
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.quote_versions qv
    JOIN public.quotes q ON q.id=qv.quote_id
    WHERE qv.id=quote_version_id
      AND (q.status <> 'draft' OR app_private.has_permission('sales.quotes.read'))
  )
);
CREATE POLICY quote_items_insert_draft_sales ON public.quote_version_items
FOR INSERT TO authenticated
WITH CHECK (
  app_private.has_permission('sales.quotes.manage')
  AND EXISTS (SELECT 1 FROM public.quote_versions qv WHERE qv.id=quote_version_id AND qv.status='draft')
);
CREATE POLICY quote_items_update_draft_sales ON public.quote_version_items
FOR UPDATE TO authenticated
USING (
  app_private.has_permission('sales.quotes.manage')
  AND EXISTS (SELECT 1 FROM public.quote_versions qv WHERE qv.id=quote_version_id AND qv.status='draft')
)
WITH CHECK (
  app_private.has_permission('sales.quotes.manage')
  AND EXISTS (SELECT 1 FROM public.quote_versions qv WHERE qv.id=quote_version_id AND qv.status='draft')
);
CREATE POLICY quote_items_delete_draft_sales ON public.quote_version_items
FOR DELETE TO authenticated
USING (
  app_private.has_permission('sales.quotes.manage')
  AND EXISTS (SELECT 1 FROM public.quote_versions qv WHERE qv.id=quote_version_id AND qv.status='draft')
);

CREATE POLICY quote_responses_read_self_or_sales ON public.quote_responses
FOR SELECT TO authenticated
USING (
  customer_user_id=(SELECT auth.uid())
  OR app_private.has_permission('sales.quotes.read')
);
CREATE POLICY quote_responses_insert_customer ON public.quote_responses
FOR INSERT TO authenticated
WITH CHECK (
  customer_user_id=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.quotes q
    JOIN public.quote_versions qv ON qv.quote_id=q.id
    WHERE q.id=quote_id
      AND qv.id=quote_version_id
      AND qv.version_number=q.current_version
      AND q.status='sent'
      AND qv.status='sent'
      AND (
        q.customer_user_id=(SELECT auth.uid())
        OR (q.organization_id IS NOT NULL AND app_private.is_organization_member(q.organization_id))
      )
  )
);

CREATE POLICY quote_status_history_read_customer_or_sales ON public.quote_status_history
FOR SELECT TO authenticated
USING (
  app_private.has_permission('sales.quotes.read')
  OR EXISTS (
    SELECT 1 FROM public.quotes q WHERE q.id=quote_id
      AND (q.customer_user_id=(SELECT auth.uid())
        OR (q.organization_id IS NOT NULL AND app_private.is_organization_member(q.organization_id)))
  )
);

GRANT SELECT ON public.quotes, public.quote_versions, public.quote_version_items,
  public.quote_responses, public.quote_status_history TO authenticated;
GRANT INSERT, UPDATE ON public.quotes TO authenticated;
GRANT INSERT, UPDATE ON public.quote_versions TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.quote_version_items TO authenticated;
GRANT INSERT ON public.quote_responses TO authenticated;

DROP TRIGGER IF EXISTS assign_quote_number_before_insert ON public.quotes;
CREATE TRIGGER assign_quote_number_before_insert BEFORE INSERT ON public.quotes
FOR EACH ROW EXECUTE FUNCTION app_private.assign_quote_number();
DROP TRIGGER IF EXISTS recalculate_quote_totals_after_item_change ON public.quote_version_items;
CREATE TRIGGER recalculate_quote_totals_after_item_change
AFTER INSERT OR UPDATE OR DELETE ON public.quote_version_items
FOR EACH ROW EXECUTE FUNCTION app_private.recalculate_quote_version_totals();
DROP TRIGGER IF EXISTS apply_quote_response_after_insert ON public.quote_responses;
CREATE TRIGGER apply_quote_response_after_insert AFTER INSERT ON public.quote_responses
FOR EACH ROW EXECUTE FUNCTION app_private.apply_quote_response();
DROP TRIGGER IF EXISTS track_quote_header_status_changes ON public.quotes;
CREATE TRIGGER track_quote_header_status_changes AFTER INSERT OR UPDATE OF status ON public.quotes
FOR EACH ROW EXECUTE FUNCTION app_private.track_quote_header_status();

DROP TRIGGER IF EXISTS set_quotes_updated_at ON public.quotes;
CREATE TRIGGER set_quotes_updated_at BEFORE UPDATE ON public.quotes
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS audit_quotes ON public.quotes;
CREATE TRIGGER audit_quotes AFTER INSERT OR UPDATE OR DELETE ON public.quotes
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
