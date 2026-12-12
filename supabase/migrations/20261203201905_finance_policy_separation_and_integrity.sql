INSERT INTO public.permissions (key,module,action,description)
VALUES ('finance.expenses.approve','finance.expenses','approve','Approve and pay submitted expenses')
ON CONFLICT (key) DO NOTHING;

INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id
FROM public.roles r CROSS JOIN public.permissions p
WHERE r.key IN ('super_admin','system_admin','general_manager','finance_manager')
  AND p.key='finance.expenses.approve'
ON CONFLICT DO NOTHING;

DROP POLICY IF EXISTS expense_categories_manage ON public.expense_categories;
CREATE POLICY expense_categories_insert_manage ON public.expense_categories
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('finance.manage'));
CREATE POLICY expense_categories_update_manage ON public.expense_categories
FOR UPDATE TO authenticated
USING (app_private.has_permission('finance.manage'))
WITH CHECK (app_private.has_permission('finance.manage'));
CREATE POLICY expense_categories_delete_manage ON public.expense_categories
FOR DELETE TO authenticated USING (app_private.has_permission('finance.manage'));

DROP POLICY IF EXISTS payment_allocations_manage_reviewer ON public.payment_allocations;
CREATE POLICY payment_allocations_insert_reviewer ON public.payment_allocations
FOR INSERT TO authenticated
WITH CHECK (
  app_private.has_permission('finance.payments.review')
  AND EXISTS (SELECT 1 FROM public.payments p WHERE p.id=payment_id AND p.status='pending_review')
);
CREATE POLICY payment_allocations_update_reviewer ON public.payment_allocations
FOR UPDATE TO authenticated
USING (
  app_private.has_permission('finance.payments.review')
  AND EXISTS (SELECT 1 FROM public.payments p WHERE p.id=payment_id AND p.status='pending_review')
)
WITH CHECK (
  app_private.has_permission('finance.payments.review')
  AND EXISTS (SELECT 1 FROM public.payments p WHERE p.id=payment_id AND p.status='pending_review')
);
CREATE POLICY payment_allocations_delete_reviewer ON public.payment_allocations
FOR DELETE TO authenticated
USING (
  app_private.has_permission('finance.payments.review')
  AND EXISTS (SELECT 1 FROM public.payments p WHERE p.id=payment_id AND p.status='pending_review')
);

CREATE OR REPLACE FUNCTION app_private.assign_payment_number()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  invoice_row public.invoices%ROWTYPE;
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

  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.assign_payment_number() FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION app_private.guard_expense_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF OLD.status <> 'draft' THEN
    IF NEW.expense_number IS DISTINCT FROM OLD.expense_number
      OR NEW.category_id IS DISTINCT FROM OLD.category_id
      OR NEW.project_id IS DISTINCT FROM OLD.project_id
      OR NEW.description IS DISTINCT FROM OLD.description
      OR NEW.amount IS DISTINCT FROM OLD.amount
      OR NEW.currency_code IS DISTINCT FROM OLD.currency_code
      OR NEW.expense_date IS DISTINCT FROM OLD.expense_date
      OR NEW.vendor_name IS DISTINCT FROM OLD.vendor_name
      OR NEW.proof_file_metadata_id IS DISTINCT FROM OLD.proof_file_metadata_id
      OR NEW.created_by IS DISTINCT FROM OLD.created_by THEN
      RAISE EXCEPTION 'Submitted expense details are immutable';
    END IF;
  END IF;

  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF OLD.status='draft' AND NEW.status='submitted' THEN
      NULL;
    ELSIF OLD.status='submitted' AND NEW.status IN ('approved','rejected') THEN
      IF NOT app_private.has_permission('finance.expenses.approve') THEN
        RAISE EXCEPTION 'Expense approval requires finance approval permission';
      END IF;
      IF NEW.status='approved' THEN
        NEW.approved_by := (SELECT auth.uid());
        NEW.approved_at := now();
      END IF;
    ELSIF OLD.status='approved' AND NEW.status='paid' THEN
      IF NOT app_private.has_permission('finance.expenses.approve') THEN
        RAISE EXCEPTION 'Expense payment requires finance approval permission';
      END IF;
      NEW.paid_at := now();
    ELSE
      RAISE EXCEPTION 'Invalid expense status transition';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.guard_expense_update() FROM PUBLIC, anon, authenticated, service_role;
DROP TRIGGER IF EXISTS guard_expense_before_update ON public.expenses;
CREATE TRIGGER guard_expense_before_update BEFORE UPDATE ON public.expenses
FOR EACH ROW EXECUTE FUNCTION app_private.guard_expense_update();

CREATE INDEX IF NOT EXISTS idx_expense_status_history_changed_by ON public.expense_status_history(changed_by);
CREATE INDEX IF NOT EXISTS idx_expenses_approved_by ON public.expenses(approved_by);
CREATE INDEX IF NOT EXISTS idx_expenses_created_by ON public.expenses(created_by);
CREATE INDEX IF NOT EXISTS idx_expenses_currency_code ON public.expenses(currency_code);
CREATE INDEX IF NOT EXISTS idx_expenses_proof_file_metadata ON public.expenses(proof_file_metadata_id);
CREATE INDEX IF NOT EXISTS idx_invoice_items_service_id ON public.invoice_items(service_id);
CREATE INDEX IF NOT EXISTS idx_invoices_created_by ON public.invoices(created_by);
CREATE INDEX IF NOT EXISTS idx_invoices_currency_code ON public.invoices(currency_code);
CREATE INDEX IF NOT EXISTS idx_invoices_quote_id ON public.invoices(quote_id);
CREATE INDEX IF NOT EXISTS idx_invoices_quote_version_id ON public.invoices(quote_version_id);
CREATE INDEX IF NOT EXISTS idx_payment_receipts_created_by ON public.payment_receipts(created_by);
CREATE INDEX IF NOT EXISTS idx_payment_receipts_currency_code ON public.payment_receipts(currency_code);
CREATE INDEX IF NOT EXISTS idx_payment_status_history_changed_by ON public.payment_status_history(changed_by);
CREATE INDEX IF NOT EXISTS idx_payments_created_by ON public.payments(created_by);
CREATE INDEX IF NOT EXISTS idx_payments_currency_code ON public.payments(currency_code);
CREATE INDEX IF NOT EXISTS idx_payments_organization_id ON public.payments(organization_id);
CREATE INDEX IF NOT EXISTS idx_payments_proof_file_metadata ON public.payments(proof_file_metadata_id);
CREATE INDEX IF NOT EXISTS idx_payments_reviewed_by ON public.payments(reviewed_by);
