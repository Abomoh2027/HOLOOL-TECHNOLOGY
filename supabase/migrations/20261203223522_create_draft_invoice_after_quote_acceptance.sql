CREATE UNIQUE INDEX IF NOT EXISTS invoices_quote_version_unique
  ON public.invoices(quote_version_id)
  WHERE quote_version_id IS NOT NULL;

CREATE OR REPLACE FUNCTION app_private.create_draft_invoice_from_accepted_quote()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_version public.quote_versions%ROWTYPE;
  v_invoice_id uuid;
BEGIN
  IF NEW.status IS DISTINCT FROM 'accepted' OR OLD.status IS NOT DISTINCT FROM 'accepted' THEN
    RETURN NEW;
  END IF;

  SELECT qv.* INTO v_version
  FROM public.quote_versions qv
  WHERE qv.quote_id=NEW.id
    AND qv.version_number=NEW.current_version
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Accepted quote has no current quote version';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.invoices i
    WHERE i.quote_version_id=v_version.id
  ) THEN
    RETURN NEW;
  END IF;

  INSERT INTO public.invoices(
    quote_id,quote_version_id,customer_user_id,organization_id,status,
    invoice_date,due_date,currency_code,subtotal,discount_total,tax_total,
    total_amount,amount_paid,notes,terms,created_by
  )
  VALUES(
    NEW.id,v_version.id,NEW.customer_user_id,NEW.organization_id,'draft',
    current_date,v_version.valid_until,v_version.currency_code,
    v_version.subtotal,v_version.discount_total,v_version.tax_total,
    v_version.total_amount,0,v_version.customer_notes,v_version.terms,NEW.created_by
  )
  ON CONFLICT (quote_version_id) WHERE quote_version_id IS NOT NULL DO NOTHING
  RETURNING id INTO v_invoice_id;

  IF v_invoice_id IS NULL THEN
    SELECT id INTO v_invoice_id FROM public.invoices WHERE quote_version_id=v_version.id;
  END IF;

  IF v_invoice_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.invoice_items WHERE invoice_id=v_invoice_id
  ) THEN
    RAISE EXCEPTION 'Accepted quote must contain at least one invoiceable line item';
  END IF;

  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.create_draft_invoice_from_accepted_quote() FROM PUBLIC,anon,authenticated;

DROP TRIGGER IF EXISTS create_draft_invoice_on_quote_acceptance ON public.quotes;
CREATE TRIGGER create_draft_invoice_on_quote_acceptance
AFTER UPDATE OF status ON public.quotes
FOR EACH ROW
WHEN (NEW.status='accepted' AND OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION app_private.create_draft_invoice_from_accepted_quote();
