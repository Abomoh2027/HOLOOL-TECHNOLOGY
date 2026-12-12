-- Coupon redemption ledger is an internal implementation detail; move it out of the exposed public schema.
ALTER TABLE public.coupon_redemptions SET SCHEMA app_private;
REVOKE ALL ON app_private.coupon_redemptions FROM PUBLIC,anon,authenticated;
GRANT ALL ON app_private.coupon_redemptions TO service_role;

-- Update the privileged checkout function to use the private ledger.
DO $$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef(
    'app_private.create_order_internal(text,jsonb,uuid,text,text)'::regprocedure
  ) INTO v_definition;
  IF position('public.coupon_redemptions' in v_definition)=0 THEN
    RAISE EXCEPTION 'Expected public coupon redemption references were not found';
  END IF;
  v_definition := replace(v_definition,'public.coupon_redemptions','app_private.coupon_redemptions');
  EXECUTE v_definition;
END $$;

-- Remove table-level access defaults from the commerce tables and grant only intended operations.
REVOKE ALL ON public.orders,public.order_items,public.order_status_history,
  public.contracts,public.contract_documents,public.subscriptions,public.subscription_cycles
FROM PUBLIC,anon,authenticated;

GRANT SELECT ON public.orders TO authenticated;
GRANT UPDATE(status,internal_note,updated_by) ON public.orders TO authenticated;
GRANT SELECT ON public.order_items,public.order_status_history TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.contracts TO authenticated;
GRANT SELECT,INSERT,DELETE ON public.contract_documents TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.subscriptions,public.subscription_cycles TO authenticated;

GRANT ALL ON public.orders,public.order_items,public.order_status_history,
  public.contracts,public.contract_documents,public.subscriptions,public.subscription_cycles
TO service_role;

-- A read policy and three write policies keep SELECT from inheriting a permissive FOR ALL policy.
DROP POLICY IF EXISTS subscription_cycles_staff_manage ON public.subscription_cycles;
CREATE POLICY subscription_cycles_staff_insert ON public.subscription_cycles
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('finance.manage'));
CREATE POLICY subscription_cycles_staff_update ON public.subscription_cycles
FOR UPDATE TO authenticated USING (app_private.has_permission('finance.manage'))
WITH CHECK (app_private.has_permission('finance.manage'));
CREATE POLICY subscription_cycles_staff_delete ON public.subscription_cycles
FOR DELETE TO authenticated USING (app_private.has_permission('finance.manage'));

-- Cover all remaining foreign keys called out by the project linter.
CREATE INDEX IF NOT EXISTS idx_contract_documents_created_by ON public.contract_documents(created_by);
CREATE INDEX IF NOT EXISTS idx_contract_documents_file_metadata_id ON public.contract_documents(file_metadata_id);
CREATE INDEX IF NOT EXISTS idx_contracts_created_by ON public.contracts(created_by);
CREATE INDEX IF NOT EXISTS idx_contracts_currency_code ON public.contracts(currency_code);
CREATE INDEX IF NOT EXISTS idx_contracts_order_id ON public.contracts(order_id);
CREATE INDEX IF NOT EXISTS idx_contracts_project_id ON public.contracts(project_id);
CREATE INDEX IF NOT EXISTS idx_contracts_quote_id ON public.contracts(quote_id);
CREATE INDEX IF NOT EXISTS idx_contracts_updated_by ON public.contracts(updated_by);
CREATE INDEX IF NOT EXISTS idx_coupon_redemptions_currency_code ON app_private.coupon_redemptions(currency_code);
CREATE INDEX IF NOT EXISTS idx_order_status_history_changed_by ON public.order_status_history(changed_by);
CREATE INDEX IF NOT EXISTS idx_orders_created_by ON public.orders(created_by);
CREATE INDEX IF NOT EXISTS idx_orders_currency_code ON public.orders(currency_code);
CREATE INDEX IF NOT EXISTS idx_orders_updated_by ON public.orders(updated_by);
CREATE INDEX IF NOT EXISTS idx_subscription_cycles_currency_code ON public.subscription_cycles(currency_code);
CREATE INDEX IF NOT EXISTS idx_subscription_cycles_invoice_id ON public.subscription_cycles(invoice_id);
CREATE INDEX IF NOT EXISTS idx_subscriptions_contract_id ON public.subscriptions(contract_id);
CREATE INDEX IF NOT EXISTS idx_subscriptions_created_by ON public.subscriptions(created_by);
CREATE INDEX IF NOT EXISTS idx_subscriptions_currency_code ON public.subscriptions(currency_code);
CREATE INDEX IF NOT EXISTS idx_subscriptions_package_id ON public.subscriptions(package_id);
CREATE INDEX IF NOT EXISTS idx_subscriptions_product_id ON public.subscriptions(product_id);
CREATE INDEX IF NOT EXISTS idx_subscriptions_service_id ON public.subscriptions(service_id);
