CREATE OR REPLACE FUNCTION app_private.assign_invoice_number()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  quote_row public.quotes%ROWTYPE;
  version_row public.quote_versions%ROWTYPE;
BEGIN
  IF NEW.quote_version_id IS NOT NULL THEN
    SELECT q.* INTO quote_row
    FROM public.quotes q
    JOIN public.quote_versions qv ON qv.quote_id=q.id
    WHERE qv.id=NEW.quote_version_id;

    IF NOT FOUND OR quote_row.status <> 'accepted' THEN
      RAISE EXCEPTION 'An invoice can only be created from an accepted quote';
    END IF;

    SELECT * INTO version_row
    FROM public.quote_versions
    WHERE id=NEW.quote_version_id
      AND quote_id=quote_row.id
      AND version_number=quote_row.current_version
      AND status='sent';

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Invoice source must be the current accepted quote version';
    END IF;

    IF NEW.quote_id IS NOT NULL AND NEW.quote_id <> quote_row.id THEN
      RAISE EXCEPTION 'Quote and quote version do not match';
    END IF;

    NEW.quote_id := quote_row.id;
    NEW.customer_user_id := COALESCE(NEW.customer_user_id,quote_row.customer_user_id);
    NEW.organization_id := COALESCE(NEW.organization_id,quote_row.organization_id);
    IF NEW.customer_user_id IS DISTINCT FROM quote_row.customer_user_id
      OR NEW.organization_id IS DISTINCT FROM quote_row.organization_id THEN
      RAISE EXCEPTION 'Invoice customer must match accepted quote customer';
    END IF;
    NEW.currency_code := version_row.currency_code;
  ELSIF NEW.quote_id IS NOT NULL THEN
    RAISE EXCEPTION 'quote_version_id is required when invoice references a quote';
  END IF;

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
REVOKE ALL ON FUNCTION app_private.assign_invoice_number() FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION app_private.copy_accepted_quote_to_invoice()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NEW.quote_version_id IS NOT NULL THEN
    INSERT INTO public.invoice_items(
      invoice_id,service_id,item_code,description,quantity,unit_label,
      unit_price,discount_amount,tax_amount,sort_order
    )
    SELECT
      NEW.id,service_id,item_code,description,quantity,unit_label,
      unit_price,discount_amount,tax_amount,sort_order
    FROM public.quote_version_items
    WHERE quote_version_id=NEW.quote_version_id;

    IF NOT EXISTS (SELECT 1 FROM public.invoice_items WHERE invoice_id=NEW.id) THEN
      RAISE EXCEPTION 'Accepted quote version contains no invoiceable items';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.copy_accepted_quote_to_invoice() FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS copy_accepted_quote_to_invoice_after_insert ON public.invoices;
CREATE TRIGGER copy_accepted_quote_to_invoice_after_insert
AFTER INSERT ON public.invoices
FOR EACH ROW EXECUTE FUNCTION app_private.copy_accepted_quote_to_invoice();

CREATE OR REPLACE FUNCTION app_private.assign_payment_number()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  invoice_row public.invoices%ROWTYPE;
  proof_row public.files_metadata%ROWTYPE;
  is_finance boolean;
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
  NEW.organization_id := invoice_row.organization_id;

  is_finance := app_private.has_permission('finance.manage');
  IF NOT is_finance THEN
    IF invoice_row.customer_user_id IS NOT NULL
       AND invoice_row.customer_user_id <> (SELECT auth.uid())
       AND NOT (invoice_row.organization_id IS NOT NULL AND app_private.is_organization_member(invoice_row.organization_id)) THEN
      RAISE EXCEPTION 'Payment user does not belong to invoice customer';
    END IF;
    IF invoice_row.customer_user_id IS NULL
       AND NOT (invoice_row.organization_id IS NOT NULL AND app_private.is_organization_member(invoice_row.organization_id)) THEN
      RAISE EXCEPTION 'Payment user is not a member of invoice organization';
    END IF;
    NEW.customer_user_id := (SELECT auth.uid());
  ELSE
    IF invoice_row.customer_user_id IS NOT NULL
       AND NEW.customer_user_id IS DISTINCT FROM invoice_row.customer_user_id THEN
      RAISE EXCEPTION 'Payment customer must match invoice customer';
    END IF;
    IF NEW.customer_user_id IS NULL THEN
      RAISE EXCEPTION 'A payment customer is required';
    END IF;
  END IF;

  IF NEW.proof_file_metadata_id IS NOT NULL THEN
    SELECT * INTO proof_row
    FROM public.files_metadata
    WHERE id=NEW.proof_file_metadata_id;
    IF NOT FOUND OR proof_row.bucket_id <> 'payment-proofs' THEN
      RAISE EXCEPTION 'Payment proof must be stored in the payment-proofs bucket';
    END IF;
    IF NOT is_finance AND (
      proof_row.uploaded_by <> (SELECT auth.uid())
      OR proof_row.owner_user_id IS DISTINCT FROM (SELECT auth.uid())
    ) THEN
      RAISE EXCEPTION 'Payment proof must belong to the submitting customer';
    END IF;
    IF proof_row.organization_id IS DISTINCT FROM invoice_row.organization_id THEN
      RAISE EXCEPTION 'Payment proof organization does not match invoice organization';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.assign_payment_number() FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION app_private.refresh_invoice_collection()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  new_invoice uuid;
  old_invoice uuid;
BEGIN
  IF TG_OP <> 'DELETE' THEN
    new_invoice := NEW.invoice_id;
    PERFORM app_private.recalculate_invoice_collection(new_invoice);
  END IF;
  IF TG_OP <> 'INSERT' THEN
    old_invoice := OLD.invoice_id;
    IF old_invoice IS DISTINCT FROM new_invoice THEN
      PERFORM app_private.recalculate_invoice_collection(old_invoice);
    END IF;
  END IF;
  RETURN COALESCE(NEW,OLD);
END;
$function$;
REVOKE ALL ON FUNCTION app_private.refresh_invoice_collection() FROM PUBLIC, anon, authenticated, service_role;
