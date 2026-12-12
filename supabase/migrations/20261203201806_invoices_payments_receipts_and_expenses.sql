INSERT INTO public.permissions (key,module,action,description) VALUES
 ('finance.payments.review','finance.payments','review','Approve, reject, or reverse payment submissions')
ON CONFLICT (key) DO NOTHING;

INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id
FROM public.roles r CROSS JOIN public.permissions p
WHERE r.key IN ('super_admin','system_admin','general_manager','finance_manager')
  AND p.key='finance.payments.review'
ON CONFLICT DO NOTHING;

CREATE TABLE IF NOT EXISTS public.invoices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_number text NOT NULL UNIQUE,
  quote_id uuid REFERENCES public.quotes(id) ON DELETE SET NULL,
  quote_version_id uuid REFERENCES public.quote_versions(id) ON DELETE SET NULL,
  customer_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','issued','partially_paid','paid','overdue','cancelled','void')),
  invoice_date date,
  due_date date,
  currency_code text NOT NULL REFERENCES public.currencies(code) ON DELETE RESTRICT,
  subtotal numeric(18,4) NOT NULL DEFAULT 0 CHECK (subtotal >= 0),
  discount_total numeric(18,4) NOT NULL DEFAULT 0 CHECK (discount_total >= 0),
  tax_total numeric(18,4) NOT NULL DEFAULT 0 CHECK (tax_total >= 0),
  total_amount numeric(18,4) NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
  amount_paid numeric(18,4) NOT NULL DEFAULT 0 CHECK (amount_paid >= 0),
  balance_due numeric(18,4) GENERATED ALWAYS AS (greatest(total_amount-amount_paid,0)) STORED,
  notes text,
  terms text,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  issued_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  archived_at timestamptz,
  CHECK (customer_user_id IS NOT NULL OR organization_id IS NOT NULL OR quote_id IS NOT NULL),
  CHECK (discount_total <= subtotal)
);

CREATE SEQUENCE IF NOT EXISTS public.invoice_number_seq;

CREATE TABLE IF NOT EXISTS public.invoice_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_id uuid NOT NULL REFERENCES public.invoices(id) ON DELETE RESTRICT,
  service_id uuid REFERENCES public.services(id) ON DELETE SET NULL,
  item_code text,
  description text NOT NULL,
  quantity numeric(18,4) NOT NULL CHECK (quantity > 0),
  unit_label text,
  unit_price numeric(18,4) NOT NULL CHECK (unit_price >= 0),
  discount_amount numeric(18,4) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
  tax_amount numeric(18,4) NOT NULL DEFAULT 0 CHECK (tax_amount >= 0),
  gross_amount numeric(18,4) GENERATED ALWAYS AS (round(quantity*unit_price,4)) STORED,
  line_total numeric(18,4) GENERATED ALWAYS AS (round(quantity*unit_price-discount_amount+tax_amount,4)) STORED,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (length(trim(description)) > 0),
  CHECK (discount_amount <= quantity*unit_price)
);

CREATE TABLE IF NOT EXISTS public.payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  payment_number text NOT NULL UNIQUE,
  invoice_id uuid NOT NULL REFERENCES public.invoices(id) ON DELETE RESTRICT,
  customer_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE RESTRICT,
  amount numeric(18,4) NOT NULL CHECK (amount > 0),
  currency_code text NOT NULL REFERENCES public.currencies(code) ON DELETE RESTRICT,
  method text NOT NULL
    CHECK (method IN ('bank_transfer','cash','wallet','card','manual','other')),
  status text NOT NULL DEFAULT 'pending_review'
    CHECK (status IN ('pending_review','confirmed','rejected','reversed')),
  provider text,
  provider_reference text,
  idempotency_key text UNIQUE,
  proof_file_metadata_id uuid REFERENCES public.files_metadata(id) ON DELETE RESTRICT,
  payer_reference text,
  submitted_at timestamptz NOT NULL DEFAULT now(),
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  review_note text,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE SEQUENCE IF NOT EXISTS public.payment_number_seq;

CREATE TABLE IF NOT EXISTS public.payment_allocations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  payment_id uuid NOT NULL REFERENCES public.payments(id) ON DELETE RESTRICT,
  invoice_id uuid NOT NULL REFERENCES public.invoices(id) ON DELETE RESTRICT,
  amount numeric(18,4) NOT NULL CHECK (amount > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (payment_id,invoice_id)
);

CREATE TABLE IF NOT EXISTS public.payment_status_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  payment_id uuid NOT NULL REFERENCES public.payments(id) ON DELETE RESTRICT,
  from_status text,
  to_status text NOT NULL,
  changed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  changed_at timestamptz NOT NULL DEFAULT now(),
  note text
);

CREATE TABLE IF NOT EXISTS public.payment_receipts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  receipt_number text NOT NULL UNIQUE,
  payment_id uuid NOT NULL UNIQUE REFERENCES public.payments(id) ON DELETE RESTRICT,
  amount numeric(18,4) NOT NULL CHECK (amount > 0),
  currency_code text NOT NULL REFERENCES public.currencies(code) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'issued' CHECK (status IN ('issued','void')),
  issued_at timestamptz NOT NULL DEFAULT now(),
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL
);

CREATE SEQUENCE IF NOT EXISTS public.payment_receipt_number_seq;

CREATE TABLE IF NOT EXISTS public.expense_categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  key text NOT NULL UNIQUE,
  name_ar text NOT NULL,
  name_en text NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.expenses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  expense_number text NOT NULL UNIQUE,
  category_id uuid REFERENCES public.expense_categories(id) ON DELETE RESTRICT,
  project_id uuid REFERENCES public.projects(id) ON DELETE SET NULL,
  description text NOT NULL,
  amount numeric(18,4) NOT NULL CHECK (amount > 0),
  currency_code text NOT NULL REFERENCES public.currencies(code) ON DELETE RESTRICT,
  expense_date date NOT NULL DEFAULT current_date,
  vendor_name text,
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','submitted','approved','paid','rejected','cancelled')),
  proof_file_metadata_id uuid REFERENCES public.files_metadata(id) ON DELETE RESTRICT,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  approved_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  approved_at timestamptz,
  paid_at timestamptz,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE SEQUENCE IF NOT EXISTS public.expense_number_seq;

CREATE TABLE IF NOT EXISTS public.expense_status_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  expense_id uuid NOT NULL REFERENCES public.expenses(id) ON DELETE RESTRICT,
  from_status text,
  to_status text NOT NULL,
  changed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  changed_at timestamptz NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION app_private.assign_invoice_number()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  NEW.invoice_number := 'INV-' || to_char(now(),'YYYYMMDD') || '-' ||
    lpad(nextval('public.invoice_number_seq')::text,6,'0');
  NEW.created_at := now();
  NEW.updated_at := now();
  NEW.status := 'draft';
  NEW.amount_paid := 0;
  NEW.issued_at := NULL;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.recalculate_invoice_totals()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  target_invoice uuid;
BEGIN
  target_invoice := COALESCE(NEW.invoice_id,OLD.invoice_id);
  UPDATE public.invoices i
  SET subtotal=x.subtotal,
      discount_total=x.discount_total,
      tax_total=x.tax_total,
      total_amount=x.total_amount,
      updated_at=now()
  FROM (
    SELECT COALESCE(sum(gross_amount),0) subtotal,
           COALESCE(sum(discount_amount),0) discount_total,
           COALESCE(sum(tax_amount),0) tax_total,
           COALESCE(sum(line_total),0) total_amount
    FROM public.invoice_items
    WHERE invoice_id=target_invoice
  ) x
  WHERE i.id=target_invoice AND i.status='draft';
  RETURN COALESCE(NEW,OLD);
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.guard_invoice_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF OLD.status <> 'draft' THEN
    IF NEW.invoice_number IS DISTINCT FROM OLD.invoice_number
      OR NEW.quote_id IS DISTINCT FROM OLD.quote_id
      OR NEW.quote_version_id IS DISTINCT FROM OLD.quote_version_id
      OR NEW.customer_user_id IS DISTINCT FROM OLD.customer_user_id
      OR NEW.organization_id IS DISTINCT FROM OLD.organization_id
      OR NEW.currency_code IS DISTINCT FROM OLD.currency_code
      OR NEW.subtotal IS DISTINCT FROM OLD.subtotal
      OR NEW.discount_total IS DISTINCT FROM OLD.discount_total
      OR NEW.tax_total IS DISTINCT FROM OLD.tax_total
      OR NEW.total_amount IS DISTINCT FROM OLD.total_amount
      OR NEW.notes IS DISTINCT FROM OLD.notes
      OR NEW.terms IS DISTINCT FROM OLD.terms THEN
      RAISE EXCEPTION 'Issued invoice contents are immutable';
    END IF;
  END IF;

  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF NEW.status='issued' AND OLD.status='draft' THEN
      IF NOT EXISTS (SELECT 1 FROM public.invoice_items it WHERE it.invoice_id=OLD.id) THEN
        RAISE EXCEPTION 'An invoice requires at least one line item before issue';
      END IF;
      NEW.issued_at := now();
      NEW.invoice_date := COALESCE(NEW.invoice_date,current_date);
    ELSIF NEW.status='cancelled' AND OLD.status IN ('draft','issued') THEN
      IF EXISTS (
        SELECT 1 FROM public.payment_allocations pa
        JOIN public.payments p ON p.id=pa.payment_id
        WHERE pa.invoice_id=OLD.id AND p.status='confirmed'
      ) THEN
        RAISE EXCEPTION 'An invoice with confirmed payments cannot be cancelled';
      END IF;
    ELSIF NEW.status NOT IN ('partially_paid','paid','issued','cancelled','void') THEN
      RAISE EXCEPTION 'Invalid invoice status transition';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.assign_payment_number()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  invoice_row public.invoices%ROWTYPE;
BEGIN
  SELECT * INTO invoice_row FROM public.invoices WHERE id=NEW.invoice_id;
  IF NOT FOUND OR invoice_row.status NOT IN ('issued','partially_paid') THEN
    RAISE EXCEPTION 'Invoice is not payable';
  END IF;
  IF NEW.currency_code <> invoice_row.currency_code THEN
    RAISE EXCEPTION 'Payment currency must match invoice currency';
  END IF;
  IF NEW.amount > invoice_row.balance_due THEN
    RAISE EXCEPTION 'Payment amount exceeds invoice balance';
  END IF;

  NEW.payment_number := 'PAY-' || to_char(now(),'YYYYMMDD') || '-' ||
    lpad(nextval('public.payment_number_seq')::text,6,'0');
  NEW.created_by := (SELECT auth.uid());
  NEW.submitted_at := now();
  NEW.updated_at := now();
  NEW.status := 'pending_review';
  NEW.reviewed_by := NULL;
  NEW.reviewed_at := NULL;
  NEW.review_note := NULL;

  IF NOT app_private.has_permission('finance.manage') THEN
    NEW.customer_user_id := (SELECT auth.uid());
  END IF;

  IF NEW.customer_user_id IS NULL THEN
    RAISE EXCEPTION 'A payment customer is required';
  END IF;
  IF invoice_row.customer_user_id IS DISTINCT FROM NEW.customer_user_id
     AND invoice_row.organization_id IS DISTINCT FROM NEW.organization_id THEN
    RAISE EXCEPTION 'Payment customer does not match invoice customer';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.create_payment_allocation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  INSERT INTO public.payment_allocations(payment_id,invoice_id,amount)
  VALUES(NEW.id,NEW.invoice_id,NEW.amount);
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.validate_payment_allocation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  payment_row public.payments%ROWTYPE;
  invoice_row public.invoices%ROWTYPE;
  current_total numeric(18,4);
BEGIN
  SELECT * INTO payment_row FROM public.payments WHERE id=NEW.payment_id;
  SELECT * INTO invoice_row FROM public.invoices WHERE id=NEW.invoice_id;
  IF NOT FOUND OR payment_row.id IS NULL OR invoice_row.id IS NULL THEN
    RAISE EXCEPTION 'Payment and invoice must exist';
  END IF;
  IF payment_row.currency_code <> invoice_row.currency_code THEN
    RAISE EXCEPTION 'Allocation currency must match payment and invoice currency';
  END IF;
  IF payment_row.status NOT IN ('pending_review') THEN
    RAISE EXCEPTION 'Allocations can only be changed while payment is pending review';
  END IF;
  SELECT COALESCE(sum(amount),0) INTO current_total
  FROM public.payment_allocations
  WHERE payment_id=NEW.payment_id AND id IS DISTINCT FROM NEW.id;
  IF current_total + NEW.amount > payment_row.amount THEN
    RAISE EXCEPTION 'Total allocations cannot exceed payment amount';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.recalculate_invoice_collection(target_invoice_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  paid numeric(18,4);
  total numeric(18,4);
BEGIN
  SELECT COALESCE(sum(pa.amount),0) INTO paid
  FROM public.payment_allocations pa
  JOIN public.payments p ON p.id=pa.payment_id
  WHERE pa.invoice_id=target_invoice_id AND p.status='confirmed';

  SELECT total_amount INTO total FROM public.invoices WHERE id=target_invoice_id;

  UPDATE public.invoices
  SET amount_paid=paid,
      status=CASE
        WHEN status IN ('draft','cancelled','void') THEN status
        WHEN paid <= 0 THEN 'issued'
        WHEN paid < total THEN 'partially_paid'
        ELSE 'paid'
      END,
      updated_at=now()
  WHERE id=target_invoice_id;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.refresh_invoice_collection()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  target_invoice uuid;
BEGIN
  target_invoice := COALESCE(NEW.invoice_id,OLD.invoice_id);
  PERFORM app_private.recalculate_invoice_collection(target_invoice);
  RETURN COALESCE(NEW,OLD);
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.guard_payment_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF NEW.invoice_id IS DISTINCT FROM OLD.invoice_id
    OR NEW.customer_user_id IS DISTINCT FROM OLD.customer_user_id
    OR NEW.organization_id IS DISTINCT FROM OLD.organization_id
    OR NEW.amount IS DISTINCT FROM OLD.amount
    OR NEW.currency_code IS DISTINCT FROM OLD.currency_code
    OR NEW.method IS DISTINCT FROM OLD.method
    OR NEW.provider IS DISTINCT FROM OLD.provider
    OR NEW.provider_reference IS DISTINCT FROM OLD.provider_reference
    OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
    OR NEW.proof_file_metadata_id IS DISTINCT FROM OLD.proof_file_metadata_id
    OR NEW.payer_reference IS DISTINCT FROM OLD.payer_reference
    OR NEW.created_by IS DISTINCT FROM OLD.created_by
    OR NEW.payment_number IS DISTINCT FROM OLD.payment_number THEN
    RAISE EXCEPTION 'Payment financial details are immutable after submission';
  END IF;

  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF NOT app_private.has_permission('finance.payments.review') THEN
      RAISE EXCEPTION 'Only authorized finance reviewers can change payment status';
    END IF;
    IF NOT (
      (OLD.status='pending_review' AND NEW.status IN ('confirmed','rejected'))
      OR (OLD.status='confirmed' AND NEW.status='reversed')
    ) THEN
      RAISE EXCEPTION 'Invalid payment status transition';
    END IF;
    NEW.reviewed_by := (SELECT auth.uid());
    NEW.reviewed_at := now();
  END IF;

  NEW.updated_at := now();
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.issue_payment_receipt()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NEW.status='confirmed' AND OLD.status IS DISTINCT FROM NEW.status THEN
    INSERT INTO public.payment_receipts(receipt_number,payment_id,amount,currency_code,created_by)
    VALUES (
      'RC-' || to_char(now(),'YYYYMMDD') || '-' ||
      lpad(nextval('public.payment_receipt_number_seq')::text,6,'0'),
      NEW.id,NEW.amount,NEW.currency_code,NEW.reviewed_by
    )
    ON CONFLICT (payment_id) DO NOTHING;
  ELSIF NEW.status='reversed' AND OLD.status='confirmed' THEN
    UPDATE public.payment_receipts SET status='void' WHERE payment_id=NEW.id;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.track_payment_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF TG_OP='INSERT' THEN
    INSERT INTO public.payment_status_history(payment_id,from_status,to_status,changed_by)
    VALUES(NEW.id,NULL,NEW.status,auth.uid());
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    INSERT INTO public.payment_status_history(payment_id,from_status,to_status,changed_by,note)
    VALUES(NEW.id,OLD.status,NEW.status,auth.uid(),NEW.review_note);
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.assign_expense_number()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  NEW.expense_number := 'EXP-' || to_char(now(),'YYYYMMDD') || '-' ||
    lpad(nextval('public.expense_number_seq')::text,6,'0');
  NEW.created_by := (SELECT auth.uid());
  NEW.created_at := now();
  NEW.updated_at := now();
  NEW.status := 'draft';
  NEW.approved_by := NULL;
  NEW.approved_at := NULL;
  NEW.paid_at := NULL;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION app_private.track_expense_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF TG_OP='INSERT' THEN
    INSERT INTO public.expense_status_history(expense_id,from_status,to_status,changed_by)
    VALUES(NEW.id,NULL,NEW.status,auth.uid());
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    INSERT INTO public.expense_status_history(expense_id,from_status,to_status,changed_by)
    VALUES(NEW.id,OLD.status,NEW.status,auth.uid());
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION app_private.assign_invoice_number() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.recalculate_invoice_totals() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.guard_invoice_update() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.assign_payment_number() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.create_payment_allocation() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.validate_payment_allocation() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.recalculate_invoice_collection(uuid) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.refresh_invoice_collection() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.guard_payment_update() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.issue_payment_receipt() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.track_payment_status() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.assign_expense_number() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION app_private.track_expense_status() FROM PUBLIC, anon, authenticated, service_role;

CREATE INDEX IF NOT EXISTS idx_invoices_customer_created ON public.invoices(customer_user_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_invoices_org_created ON public.invoices(organization_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_invoices_status_due ON public.invoices(status,due_date);
CREATE INDEX IF NOT EXISTS idx_invoice_items_invoice_sort ON public.invoice_items(invoice_id,sort_order);
CREATE INDEX IF NOT EXISTS idx_payments_customer_created ON public.payments(customer_user_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_payments_invoice_status ON public.payments(invoice_id,status);
CREATE INDEX IF NOT EXISTS idx_payment_allocations_invoice ON public.payment_allocations(invoice_id);
CREATE INDEX IF NOT EXISTS idx_payment_status_history_payment ON public.payment_status_history(payment_id,changed_at DESC);
CREATE INDEX IF NOT EXISTS idx_payment_receipts_payment ON public.payment_receipts(payment_id);
CREATE INDEX IF NOT EXISTS idx_expenses_date_status ON public.expenses(expense_date,status);
CREATE INDEX IF NOT EXISTS idx_expenses_category ON public.expenses(category_id);
CREATE INDEX IF NOT EXISTS idx_expenses_project ON public.expenses(project_id);
CREATE INDEX IF NOT EXISTS idx_expense_status_history_expense ON public.expense_status_history(expense_id,changed_at DESC);

ALTER TABLE public.invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoice_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_allocations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expense_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expense_status_history ENABLE ROW LEVEL SECURITY;

CREATE POLICY invoices_read_customer_or_finance ON public.invoices
FOR SELECT TO authenticated
USING (
  app_private.has_permission('finance.read')
  OR (status <> 'draft' AND customer_user_id=(SELECT auth.uid()))
  OR (status <> 'draft' AND organization_id IS NOT NULL AND app_private.is_organization_member(organization_id))
);
CREATE POLICY invoices_insert_finance ON public.invoices
FOR INSERT TO authenticated
WITH CHECK (app_private.has_permission('finance.manage') AND created_by=(SELECT auth.uid()) AND status='draft');
CREATE POLICY invoices_update_draft_finance ON public.invoices
FOR UPDATE TO authenticated
USING (app_private.has_permission('finance.manage') AND status='draft')
WITH CHECK (app_private.has_permission('finance.manage'));

CREATE POLICY invoice_items_read_customer_or_finance ON public.invoice_items
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.invoices i
    WHERE i.id=invoice_id AND (
      app_private.has_permission('finance.read')
      OR (i.status <> 'draft' AND i.customer_user_id=(SELECT auth.uid()))
      OR (i.status <> 'draft' AND i.organization_id IS NOT NULL AND app_private.is_organization_member(i.organization_id))
    )
  )
);
CREATE POLICY invoice_items_insert_draft_finance ON public.invoice_items
FOR INSERT TO authenticated
WITH CHECK (
  app_private.has_permission('finance.manage')
  AND EXISTS (SELECT 1 FROM public.invoices i WHERE i.id=invoice_id AND i.status='draft')
);
CREATE POLICY invoice_items_update_draft_finance ON public.invoice_items
FOR UPDATE TO authenticated
USING (app_private.has_permission('finance.manage') AND EXISTS (SELECT 1 FROM public.invoices i WHERE i.id=invoice_id AND i.status='draft'))
WITH CHECK (app_private.has_permission('finance.manage') AND EXISTS (SELECT 1 FROM public.invoices i WHERE i.id=invoice_id AND i.status='draft'));
CREATE POLICY invoice_items_delete_draft_finance ON public.invoice_items
FOR DELETE TO authenticated
USING (app_private.has_permission('finance.manage') AND EXISTS (SELECT 1 FROM public.invoices i WHERE i.id=invoice_id AND i.status='draft'));

CREATE POLICY payments_read_customer_or_finance ON public.payments
FOR SELECT TO authenticated
USING (
  app_private.has_permission('finance.read')
  OR customer_user_id=(SELECT auth.uid())
  OR (organization_id IS NOT NULL AND app_private.is_organization_member(organization_id))
);
CREATE POLICY payments_insert_customer_or_finance ON public.payments
FOR INSERT TO authenticated
WITH CHECK (
  created_by=(SELECT auth.uid())
  AND (
    app_private.has_permission('finance.manage')
    OR (
      customer_user_id=(SELECT auth.uid())
      AND EXISTS (
        SELECT 1 FROM public.invoices i
        WHERE i.id=invoice_id
          AND i.status IN ('issued','partially_paid')
          AND (
            i.customer_user_id=(SELECT auth.uid())
            OR (i.organization_id IS NOT NULL AND app_private.is_organization_member(i.organization_id))
          )
      )
    )
  )
);
CREATE POLICY payments_update_finance_reviewer ON public.payments
FOR UPDATE TO authenticated
USING (app_private.has_permission('finance.payments.review'))
WITH CHECK (app_private.has_permission('finance.payments.review'));

CREATE POLICY payment_allocations_read_customer_or_finance ON public.payment_allocations
FOR SELECT TO authenticated
USING (
  app_private.has_permission('finance.read')
  OR EXISTS (
    SELECT 1 FROM public.invoices i
    WHERE i.id=invoice_id
      AND (
        i.customer_user_id=(SELECT auth.uid())
        OR (i.organization_id IS NOT NULL AND app_private.is_organization_member(i.organization_id))
      )
  )
);
CREATE POLICY payment_allocations_manage_reviewer ON public.payment_allocations
FOR ALL TO authenticated
USING (
  app_private.has_permission('finance.payments.review')
  AND EXISTS (SELECT 1 FROM public.payments p WHERE p.id=payment_id AND p.status='pending_review')
)
WITH CHECK (
  app_private.has_permission('finance.payments.review')
  AND EXISTS (SELECT 1 FROM public.payments p WHERE p.id=payment_id AND p.status='pending_review')
);

CREATE POLICY payment_status_history_read_customer_or_finance ON public.payment_status_history
FOR SELECT TO authenticated
USING (
  app_private.has_permission('finance.read')
  OR EXISTS (
    SELECT 1 FROM public.payments p
    WHERE p.id=payment_id AND (
      p.customer_user_id=(SELECT auth.uid())
      OR (p.organization_id IS NOT NULL AND app_private.is_organization_member(p.organization_id))
    )
  )
);

CREATE POLICY payment_receipts_read_customer_or_finance ON public.payment_receipts
FOR SELECT TO authenticated
USING (
  app_private.has_permission('finance.read')
  OR EXISTS (
    SELECT 1 FROM public.payments p
    WHERE p.id=payment_id AND (
      p.customer_user_id=(SELECT auth.uid())
      OR (p.organization_id IS NOT NULL AND app_private.is_organization_member(p.organization_id))
    )
  )
);

CREATE POLICY expense_categories_read_active_or_finance ON public.expense_categories
FOR SELECT TO authenticated
USING (is_active OR app_private.has_permission('finance.manage'));
CREATE POLICY expense_categories_manage ON public.expense_categories
FOR ALL TO authenticated
USING (app_private.has_permission('finance.manage'))
WITH CHECK (app_private.has_permission('finance.manage'));

CREATE POLICY expenses_read_finance ON public.expenses
FOR SELECT TO authenticated USING (app_private.has_permission('finance.read'));
CREATE POLICY expenses_insert_finance ON public.expenses
FOR INSERT TO authenticated
WITH CHECK (app_private.has_permission('finance.manage') AND created_by=(SELECT auth.uid()));
CREATE POLICY expenses_update_finance ON public.expenses
FOR UPDATE TO authenticated
USING (app_private.has_permission('finance.manage'))
WITH CHECK (app_private.has_permission('finance.manage'));
CREATE POLICY expenses_delete_draft_finance ON public.expenses
FOR DELETE TO authenticated
USING (app_private.has_permission('finance.manage') AND status='draft');

CREATE POLICY expense_status_history_read_finance ON public.expense_status_history
FOR SELECT TO authenticated USING (app_private.has_permission('finance.read'));

GRANT SELECT ON public.invoices, public.invoice_items, public.payments,
  public.payment_allocations, public.payment_status_history, public.payment_receipts,
  public.expense_categories, public.expenses, public.expense_status_history TO authenticated;
GRANT INSERT,UPDATE ON public.invoices, public.invoice_items TO authenticated;
GRANT INSERT ON public.payments TO authenticated;
GRANT UPDATE ON public.payments TO authenticated;
GRANT INSERT,UPDATE,DELETE ON public.payment_allocations TO authenticated;
GRANT INSERT,UPDATE,DELETE ON public.expense_categories TO authenticated;
GRANT INSERT,UPDATE,DELETE ON public.expenses TO authenticated;

DROP TRIGGER IF EXISTS assign_invoice_number_before_insert ON public.invoices;
CREATE TRIGGER assign_invoice_number_before_insert BEFORE INSERT ON public.invoices
FOR EACH ROW EXECUTE FUNCTION app_private.assign_invoice_number();
DROP TRIGGER IF EXISTS recalculate_invoice_totals_after_item_change ON public.invoice_items;
CREATE TRIGGER recalculate_invoice_totals_after_item_change
AFTER INSERT OR UPDATE OR DELETE ON public.invoice_items
FOR EACH ROW EXECUTE FUNCTION app_private.recalculate_invoice_totals();
DROP TRIGGER IF EXISTS guard_invoice_before_update ON public.invoices;
CREATE TRIGGER guard_invoice_before_update BEFORE UPDATE ON public.invoices
FOR EACH ROW EXECUTE FUNCTION app_private.guard_invoice_update();

DROP TRIGGER IF EXISTS assign_payment_number_before_insert ON public.payments;
CREATE TRIGGER assign_payment_number_before_insert BEFORE INSERT ON public.payments
FOR EACH ROW EXECUTE FUNCTION app_private.assign_payment_number();
DROP TRIGGER IF EXISTS create_payment_allocation_after_insert ON public.payments;
CREATE TRIGGER create_payment_allocation_after_insert AFTER INSERT ON public.payments
FOR EACH ROW EXECUTE FUNCTION app_private.create_payment_allocation();
DROP TRIGGER IF EXISTS validate_payment_allocation_before_write ON public.payment_allocations;
CREATE TRIGGER validate_payment_allocation_before_write BEFORE INSERT OR UPDATE ON public.payment_allocations
FOR EACH ROW EXECUTE FUNCTION app_private.validate_payment_allocation();
DROP TRIGGER IF EXISTS refresh_invoice_collection_after_allocation ON public.payment_allocations;
CREATE TRIGGER refresh_invoice_collection_after_allocation
AFTER INSERT OR UPDATE OR DELETE ON public.payment_allocations
FOR EACH ROW EXECUTE FUNCTION app_private.refresh_invoice_collection();
DROP TRIGGER IF EXISTS refresh_invoice_collection_after_payment_status ON public.payments;
CREATE TRIGGER refresh_invoice_collection_after_payment_status
AFTER UPDATE OF status ON public.payments
FOR EACH ROW WHEN (OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION app_private.refresh_invoice_collection();
DROP TRIGGER IF EXISTS guard_payment_before_update ON public.payments;
CREATE TRIGGER guard_payment_before_update BEFORE UPDATE ON public.payments
FOR EACH ROW EXECUTE FUNCTION app_private.guard_payment_update();
DROP TRIGGER IF EXISTS issue_payment_receipt_after_status_update ON public.payments;
CREATE TRIGGER issue_payment_receipt_after_status_update AFTER UPDATE OF status ON public.payments
FOR EACH ROW WHEN (OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION app_private.issue_payment_receipt();
DROP TRIGGER IF EXISTS track_payment_status_changes ON public.payments;
CREATE TRIGGER track_payment_status_changes AFTER INSERT OR UPDATE OF status ON public.payments
FOR EACH ROW EXECUTE FUNCTION app_private.track_payment_status();

DROP TRIGGER IF EXISTS assign_expense_number_before_insert ON public.expenses;
CREATE TRIGGER assign_expense_number_before_insert BEFORE INSERT ON public.expenses
FOR EACH ROW EXECUTE FUNCTION app_private.assign_expense_number();
DROP TRIGGER IF EXISTS track_expense_status_changes ON public.expenses;
CREATE TRIGGER track_expense_status_changes AFTER INSERT OR UPDATE OF status ON public.expenses
FOR EACH ROW EXECUTE FUNCTION app_private.track_expense_status();
DROP TRIGGER IF EXISTS set_invoices_updated_at ON public.invoices;
CREATE TRIGGER set_invoices_updated_at BEFORE UPDATE ON public.invoices
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_payments_updated_at ON public.payments;
CREATE TRIGGER set_payments_updated_at BEFORE UPDATE ON public.payments
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
DROP TRIGGER IF EXISTS set_expenses_updated_at ON public.expenses;
CREATE TRIGGER set_expenses_updated_at BEFORE UPDATE ON public.expenses
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

DROP TRIGGER IF EXISTS audit_invoices ON public.invoices;
CREATE TRIGGER audit_invoices AFTER INSERT OR UPDATE OR DELETE ON public.invoices
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
DROP TRIGGER IF EXISTS audit_payments ON public.payments;
CREATE TRIGGER audit_payments AFTER INSERT OR UPDATE OR DELETE ON public.payments
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
DROP TRIGGER IF EXISTS audit_expenses ON public.expenses;
CREATE TRIGGER audit_expenses AFTER INSERT OR UPDATE OR DELETE ON public.expenses
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();

INSERT INTO public.expense_categories(key,name_ar,name_en,sort_order) VALUES
 ('infrastructure','البنية التحتية','Infrastructure',10),
 ('supplies','المستلزمات','Supplies',20),
 ('travel','السفر والتنقل','Travel & Transportation',30),
 ('services','الخدمات والتعاقدات','Services & Contractors',40),
 ('operations','التشغيل','Operations',50),
 ('other','أخرى','Other',90)
ON CONFLICT (key) DO NOTHING;
