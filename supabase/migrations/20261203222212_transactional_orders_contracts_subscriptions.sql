-- Holool transactional commerce, contracts and recurring billing foundation.
-- Additive only: existing quotation/invoice/payment flows are preserved.

CREATE SEQUENCE IF NOT EXISTS app_private.order_number_seq;
CREATE SEQUENCE IF NOT EXISTS app_private.contract_number_seq;

CREATE TABLE IF NOT EXISTS public.orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_number text NOT NULL UNIQUE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'pending_payment'
    CHECK (status IN ('pending_payment','confirmed','processing','completed','cancelled','refunded')),
  currency_code text NOT NULL REFERENCES public.currencies(code),
  coupon_id uuid REFERENCES public.coupons(id) ON DELETE SET NULL,
  subtotal numeric(18,4) NOT NULL DEFAULT 0 CHECK (subtotal >= 0),
  discount_total numeric(18,4) NOT NULL DEFAULT 0 CHECK (discount_total >= 0),
  tax_total numeric(18,4) NOT NULL DEFAULT 0 CHECK (tax_total >= 0),
  total_amount numeric(18,4) NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
  idempotency_key text NOT NULL,
  request_fingerprint text NOT NULL,
  stock_reserved boolean NOT NULL DEFAULT false,
  reservation_expires_at timestamptz,
  customer_note text,
  internal_note text,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (discount_total <= subtotal),
  CHECK (length(idempotency_key) BETWEEN 8 AND 120)
);

CREATE UNIQUE INDEX IF NOT EXISTS orders_user_idempotency_unique
  ON public.orders(user_id,idempotency_key);
CREATE INDEX IF NOT EXISTS idx_orders_user_created ON public.orders(user_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_orders_organization_created ON public.orders(organization_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_orders_status_created ON public.orders(status,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_orders_coupon ON public.orders(coupon_id);

CREATE TABLE IF NOT EXISTS public.order_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT,
  item_type text NOT NULL CHECK (item_type IN ('service','product','package')),
  service_id uuid REFERENCES public.services(id) ON DELETE RESTRICT,
  product_id uuid REFERENCES public.products(id) ON DELETE RESTRICT,
  package_id uuid REFERENCES public.packages(id) ON DELETE RESTRICT,
  source_price_id uuid NOT NULL,
  item_name_snapshot text NOT NULL,
  item_code_snapshot text,
  price_type_snapshot text NOT NULL,
  billing_period_snapshot text,
  quantity numeric(12,3) NOT NULL CHECK (quantity > 0),
  unit_price numeric(18,4) NOT NULL CHECK (unit_price >= 0),
  line_subtotal numeric(18,4) NOT NULL CHECK (line_subtotal >= 0),
  discount_amount numeric(18,4) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
  tax_amount numeric(18,4) NOT NULL DEFAULT 0 CHECK (tax_amount >= 0),
  line_total numeric(18,4) NOT NULL CHECK (line_total >= 0),
  reserved_quantity numeric(12,3) NOT NULL DEFAULT 0 CHECK (reserved_quantity >= 0),
  item_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (num_nonnulls(service_id,product_id,package_id)=1),
  CHECK (discount_amount <= line_subtotal),
  CHECK (reserved_quantity <= quantity),
  CHECK (
    (item_type='service' AND service_id IS NOT NULL AND product_id IS NULL AND package_id IS NULL)
    OR (item_type='product' AND product_id IS NOT NULL AND service_id IS NULL AND package_id IS NULL)
    OR (item_type='package' AND package_id IS NOT NULL AND service_id IS NULL AND product_id IS NULL)
  )
);

CREATE INDEX IF NOT EXISTS idx_order_items_order ON public.order_items(order_id,sort_order);
CREATE INDEX IF NOT EXISTS idx_order_items_service ON public.order_items(service_id);
CREATE INDEX IF NOT EXISTS idx_order_items_product ON public.order_items(product_id);
CREATE INDEX IF NOT EXISTS idx_order_items_package ON public.order_items(package_id);

CREATE TABLE IF NOT EXISTS public.order_status_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT,
  old_status text,
  new_status text NOT NULL,
  note text,
  changed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_order_status_history_order ON public.order_status_history(order_id,created_at DESC);

CREATE TABLE IF NOT EXISTS public.coupon_redemptions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  coupon_id uuid NOT NULL REFERENCES public.coupons(id) ON DELETE RESTRICT,
  campaign_id uuid NOT NULL REFERENCES public.discount_campaigns(id) ON DELETE RESTRICT,
  order_id uuid NOT NULL UNIQUE REFERENCES public.orders(id) ON DELETE RESTRICT,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  discount_amount numeric(18,4) NOT NULL CHECK (discount_amount >= 0),
  currency_code text NOT NULL REFERENCES public.currencies(code),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(coupon_id,order_id)
);
CREATE INDEX IF NOT EXISTS idx_coupon_redemptions_coupon ON public.coupon_redemptions(coupon_id,created_at);
CREATE INDEX IF NOT EXISTS idx_coupon_redemptions_campaign ON public.coupon_redemptions(campaign_id,created_at);
CREATE INDEX IF NOT EXISTS idx_coupon_redemptions_user ON public.coupon_redemptions(user_id,coupon_id);

-- Tie a commerce order to its draft invoice; quote-generated invoices remain unchanged.
ALTER TABLE public.invoices
  ADD COLUMN IF NOT EXISTS order_id uuid REFERENCES public.orders(id) ON DELETE RESTRICT;
CREATE UNIQUE INDEX IF NOT EXISTS invoices_order_id_unique
  ON public.invoices(order_id) WHERE order_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_invoices_order_id ON public.invoices(order_id);

CREATE TABLE IF NOT EXISTS public.contracts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  contract_number text NOT NULL UNIQUE,
  contract_type text NOT NULL CHECK (contract_type IN ('service','development','maintenance','operation','license','other')),
  quote_id uuid REFERENCES public.quotes(id) ON DELETE SET NULL,
  order_id uuid REFERENCES public.orders(id) ON DELETE SET NULL,
  project_id uuid REFERENCES public.projects(id) ON DELETE SET NULL,
  customer_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE RESTRICT,
  title text NOT NULL,
  description text,
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','pending_signature','active','completed','expired','cancelled')),
  currency_code text NOT NULL REFERENCES public.currencies(code),
  contract_value numeric(18,4) NOT NULL DEFAULT 0 CHECK (contract_value >= 0),
  starts_on date,
  ends_on date,
  auto_renewal_requested boolean NOT NULL DEFAULT false,
  renewal_notice_days integer NOT NULL DEFAULT 30 CHECK (renewal_notice_days BETWEEN 0 AND 365),
  terms text,
  signed_at timestamptz,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (customer_user_id IS NOT NULL OR organization_id IS NOT NULL),
  CHECK (ends_on IS NULL OR starts_on IS NULL OR ends_on >= starts_on)
);
CREATE INDEX IF NOT EXISTS idx_contracts_customer ON public.contracts(customer_user_id,status);
CREATE INDEX IF NOT EXISTS idx_contracts_organization ON public.contracts(organization_id,status);
CREATE INDEX IF NOT EXISTS idx_contracts_dates ON public.contracts(status,ends_on);

CREATE TABLE IF NOT EXISTS public.contract_documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  contract_id uuid NOT NULL REFERENCES public.contracts(id) ON DELETE RESTRICT,
  file_metadata_id uuid NOT NULL REFERENCES public.files_metadata(id) ON DELETE RESTRICT,
  document_type text NOT NULL DEFAULT 'contract'
    CHECK (document_type IN ('contract','amendment','appendix','certificate','other')),
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(contract_id,file_metadata_id)
);
CREATE INDEX IF NOT EXISTS idx_contract_documents_contract ON public.contract_documents(contract_id);

CREATE TABLE IF NOT EXISTS public.subscriptions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  subscription_number text NOT NULL UNIQUE,
  customer_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  organization_id uuid REFERENCES public.customer_organizations(id) ON DELETE RESTRICT,
  product_id uuid REFERENCES public.products(id) ON DELETE RESTRICT,
  service_id uuid REFERENCES public.services(id) ON DELETE RESTRICT,
  package_id uuid REFERENCES public.packages(id) ON DELETE RESTRICT,
  contract_id uuid REFERENCES public.contracts(id) ON DELETE SET NULL,
  source_price_id uuid,
  title_snapshot text NOT NULL,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','trialing','active','past_due','paused','cancelled','expired')),
  currency_code text NOT NULL REFERENCES public.currencies(code),
  amount_per_cycle numeric(18,4) NOT NULL CHECK (amount_per_cycle >= 0),
  billing_period text NOT NULL CHECK (billing_period IN ('monthly','yearly')),
  starts_at timestamptz,
  current_period_start timestamptz,
  current_period_end timestamptz,
  next_billing_at timestamptz,
  auto_renew boolean NOT NULL DEFAULT false,
  cancel_at_period_end boolean NOT NULL DEFAULT false,
  cancelled_at timestamptz,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (customer_user_id IS NOT NULL OR organization_id IS NOT NULL),
  CHECK (num_nonnulls(product_id,service_id,package_id)=1)
);
CREATE INDEX IF NOT EXISTS idx_subscriptions_customer_status ON public.subscriptions(customer_user_id,status);
CREATE INDEX IF NOT EXISTS idx_subscriptions_organization_status ON public.subscriptions(organization_id,status);
CREATE INDEX IF NOT EXISTS idx_subscriptions_due ON public.subscriptions(status,next_billing_at);

CREATE TABLE IF NOT EXISTS public.subscription_cycles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  subscription_id uuid NOT NULL REFERENCES public.subscriptions(id) ON DELETE RESTRICT,
  cycle_number integer NOT NULL CHECK (cycle_number > 0),
  period_start timestamptz NOT NULL,
  period_end timestamptz NOT NULL,
  due_at timestamptz,
  invoice_id uuid REFERENCES public.invoices(id) ON DELETE SET NULL,
  amount_due numeric(18,4) NOT NULL CHECK (amount_due >= 0),
  currency_code text NOT NULL REFERENCES public.currencies(code),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','invoiced','paid','failed','skipped','cancelled')),
  paid_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (period_end > period_start),
  UNIQUE(subscription_id,cycle_number)
);
CREATE INDEX IF NOT EXISTS idx_subscription_cycles_subscription_period ON public.subscription_cycles(subscription_id,period_start DESC);
CREATE INDEX IF NOT EXISTS idx_subscription_cycles_due ON public.subscription_cycles(status,due_at);

-- Contract numbers are generated by the database, never supplied by clients.
CREATE OR REPLACE FUNCTION app_private.assign_contract_number()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.contract_number IS NULL OR NEW.contract_number = '' THEN
    NEW.contract_number := 'CTR-' || to_char(current_date,'YYYY') || '-' ||
      lpad(nextval('app_private.contract_number_seq'::regclass)::text,7,'0');
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.assign_contract_number() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS assign_contract_number_before_insert ON public.contracts;
CREATE TRIGGER assign_contract_number_before_insert
BEFORE INSERT ON public.contracts
FOR EACH ROW EXECUTE FUNCTION app_private.assign_contract_number();

-- Order status transitions are centrally constrained.
CREATE OR REPLACE FUNCTION app_private.guard_order_status_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_staff boolean;
  v_customer_cancel boolean;
  v_transition_allowed boolean;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
    RETURN NEW;
  END IF;

  v_staff :=
    app_private.has_permission('sales.quotes.manage')
    OR app_private.has_permission('finance.manage')
    OR coalesce(current_setting('request.jwt.claim.role',true),'') = 'service_role';

  v_customer_cancel :=
    auth.uid() IS NOT NULL
    AND auth.uid() = OLD.user_id
    AND OLD.status = 'pending_payment'
    AND NEW.status = 'cancelled';

  IF NOT v_staff AND NOT v_customer_cancel THEN
    RAISE EXCEPTION 'Not authorized to change this order status' USING ERRCODE='42501';
  END IF;

  v_transition_allowed :=
    (OLD.status='pending_payment' AND NEW.status IN ('confirmed','cancelled'))
    OR (OLD.status='confirmed' AND NEW.status IN ('processing','cancelled'))
    OR (OLD.status='processing' AND NEW.status IN ('completed','cancelled'))
    OR (OLD.status='completed' AND NEW.status='refunded');

  IF NOT v_transition_allowed THEN
    RAISE EXCEPTION 'Invalid order status transition: % -> %',OLD.status,NEW.status USING ERRCODE='23514';
  END IF;

  NEW.updated_by := auth.uid();
  NEW.updated_at := now();
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.guard_order_status_update() FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION app_private.record_order_status_history()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF TG_OP='INSERT' THEN
    INSERT INTO public.order_status_history(order_id,old_status,new_status,note,changed_by)
    VALUES(NEW.id,NULL,NEW.status,'Order created',auth.uid());
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    INSERT INTO public.order_status_history(order_id,old_status,new_status,note,changed_by)
    VALUES(NEW.id,OLD.status,NEW.status,NULL,auth.uid());
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.record_order_status_history() FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION app_private.release_order_inventory_on_cancel()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_item record;
BEGIN
  IF NEW.status='cancelled' AND OLD.status IS DISTINCT FROM NEW.status AND OLD.stock_reserved THEN
    FOR v_item IN
      SELECT product_id,reserved_quantity
      FROM public.order_items
      WHERE order_id=NEW.id AND product_id IS NOT NULL AND reserved_quantity>0
    LOOP
      UPDATE public.products
      SET stock_quantity=stock_quantity+v_item.reserved_quantity::integer
      WHERE id=v_item.product_id;
    END LOOP;
    UPDATE public.orders SET stock_reserved=false WHERE id=NEW.id;
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.release_order_inventory_on_cancel() FROM PUBLIC,anon,authenticated;

CREATE TRIGGER guard_order_status_before_update
BEFORE UPDATE OF status ON public.orders
FOR EACH ROW EXECUTE FUNCTION app_private.guard_order_status_update();
CREATE TRIGGER record_order_status_after_insert
AFTER INSERT ON public.orders
FOR EACH ROW EXECUTE FUNCTION app_private.record_order_status_history();
CREATE TRIGGER record_order_status_after_update
AFTER UPDATE OF status ON public.orders
FOR EACH ROW EXECUTE FUNCTION app_private.record_order_status_history();
CREATE TRIGGER release_order_inventory_after_cancel
AFTER UPDATE OF status ON public.orders
FOR EACH ROW EXECUTE FUNCTION app_private.release_order_inventory_on_cancel();
CREATE TRIGGER set_orders_updated_at
BEFORE UPDATE ON public.orders
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

-- Transactional checkout. Prices, publication, stock, discounts and totals are read/calculated server-side.
CREATE OR REPLACE FUNCTION app_private.create_order_internal(
  p_currency_code text,
  p_items jsonb,
  p_organization_id uuid,
  p_coupon_code text,
  p_idempotency_key text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_locale text;
  v_fingerprint text;
  v_existing public.orders%ROWTYPE;
  v_order_id uuid;
  v_order_number text;
  v_invoice_id uuid;
  v_invoice_number text;
  v_currency_active boolean;
  v_item jsonb;
  v_lines jsonb := '[]'::jsonb;
  v_line record;
  v_type text;
  v_item_id uuid;
  v_quantity numeric(12,3);
  v_name text;
  v_code text;
  v_price_type text;
  v_billing_period text;
  v_source_price_id uuid;
  v_unit_price numeric(18,4);
  v_line_subtotal numeric(18,4);
  v_reserved numeric(12,3);
  v_stock integer;
  v_track_inventory boolean;
  v_allow_backorder boolean;
  v_price_model text;
  v_subtotal numeric(18,4) := 0;
  v_discount numeric(18,4) := 0;
  v_applied_discount numeric(18,4) := 0;
  v_line_discount numeric(18,4);
  v_eligible_subtotal numeric(18,4) := 0;
  v_eligible_count integer := 0;
  v_eligible_seen integer := 0;
  v_target_count integer := 0;
  v_coupon_id uuid;
  v_campaign_id uuid;
  v_campaign_discount_type text;
  v_campaign_discount_value numeric(18,4);
  v_campaign_currency text;
  v_minimum_order numeric(18,4);
  v_maximum_discount numeric(18,4);
  v_campaign_max_redemptions integer;
  v_campaign_customer_limit integer;
  v_coupon_max_redemptions integer;
  v_coupon_customer_limit integer;
  v_campaign_starts_at timestamptz;
  v_campaign_ends_at timestamptz;
  v_coupon_starts_at timestamptz;
  v_coupon_ends_at timestamptz;
  v_used_count integer;
  v_customer_used_count integer;
  v_stock_reserved boolean := false;
  v_status text;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required' USING ERRCODE='28000';
  END IF;
  IF p_currency_code IS NULL OR p_currency_code !~ '^[A-Z]{3}$' THEN
    RAISE EXCEPTION 'A valid ISO currency code is required' USING ERRCODE='22023';
  END IF;
  SELECT is_active INTO v_currency_active
  FROM public.currencies WHERE code=p_currency_code;
  IF coalesce(v_currency_active,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'The selected currency is not active' USING ERRCODE='22023';
  END IF;
  IF p_items IS NULL OR jsonb_typeof(p_items)<>'array'
     OR jsonb_array_length(p_items)<1 OR jsonb_array_length(p_items)>50 THEN
    RAISE EXCEPTION 'Provide between 1 and 50 order items' USING ERRCODE='22023';
  END IF;
  IF p_idempotency_key IS NULL OR length(p_idempotency_key) NOT BETWEEN 8 AND 120 THEN
    RAISE EXCEPTION 'A valid idempotency key is required' USING ERRCODE='22023';
  END IF;
  IF p_organization_id IS NOT NULL
     AND NOT app_private.is_organization_member(p_organization_id) THEN
    RAISE EXCEPTION 'You are not an active member of the selected organization' USING ERRCODE='42501';
  END IF;

  v_fingerprint := md5(
    p_currency_code || '|' || p_items::text || '|' ||
    coalesce(p_organization_id::text,'') || '|' || coalesce(upper(trim(p_coupon_code)),'')
  );
  PERFORM pg_advisory_xact_lock(hashtext(v_user_id::text),hashtext(p_idempotency_key));

  SELECT * INTO v_existing
  FROM public.orders
  WHERE user_id=v_user_id AND idempotency_key=p_idempotency_key;
  IF FOUND THEN
    IF v_existing.request_fingerprint<>v_fingerprint THEN
      RAISE EXCEPTION 'Idempotency key was already used for a different order request' USING ERRCODE='23505';
    END IF;
    SELECT id,invoice_number INTO v_invoice_id,v_invoice_number
    FROM public.invoices WHERE order_id=v_existing.id;
    RETURN jsonb_build_object(
      'ok',true,'reused',true,'order_id',v_existing.id,'order_number',v_existing.order_number,
      'status',v_existing.status,'invoice_id',v_invoice_id,'invoice_number',v_invoice_number,
      'currency_code',v_existing.currency_code,'subtotal',v_existing.subtotal,
      'discount_total',v_existing.discount_total,'tax_total',v_existing.tax_total,
      'total_amount',v_existing.total_amount
    );
  END IF;

  SELECT coalesce(locale,'ar') INTO v_locale FROM public.profiles WHERE id=v_user_id;
  v_locale := coalesce(v_locale,'ar');

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items)
  LOOP
    v_type := lower(coalesce(v_item->>'type',''));
    BEGIN
      v_item_id := (v_item->>'id')::uuid;
      v_quantity := (v_item->>'quantity')::numeric;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Each item must contain a valid UUID id and numeric quantity' USING ERRCODE='22023';
    END;
    IF v_quantity IS NULL OR v_quantity<=0 OR v_quantity>100000 THEN
      RAISE EXCEPTION 'Item quantity must be greater than zero and within the supported limit' USING ERRCODE='22023';
    END IF;

    v_reserved := 0;
    v_source_price_id := NULL;
    v_unit_price := NULL;
    v_name := NULL;
    v_code := NULL;
    v_price_type := 'fixed';
    v_billing_period := NULL;

    IF v_type='service' THEN
      SELECT s.pricing_model,
        coalesce(
          (SELECT st.name FROM public.service_translations st WHERE st.service_id=s.id AND st.locale=v_locale LIMIT 1),
          (SELECT st.name FROM public.service_translations st WHERE st.service_id=s.id AND st.locale='ar' LIMIT 1),
          s.slug
        ),
        s.code, sp.id, sp.amount, sp.price_type, sp.billing_period
      INTO v_price_model,v_name,v_code,v_source_price_id,v_unit_price,v_price_type,v_billing_period
      FROM public.services s
      JOIN LATERAL (
        SELECT id,amount,price_type,billing_period
        FROM public.service_prices
        WHERE service_id=s.id AND currency_code=p_currency_code
          AND is_active AND valid_from<=now() AND (valid_until IS NULL OR valid_until>now())
          AND price_type='fixed'
        ORDER BY valid_from DESC,created_at DESC LIMIT 1
      ) sp ON true
      WHERE s.id=v_item_id AND s.status='published' AND s.archived_at IS NULL
        AND s.published_at IS NOT NULL AND s.published_at<=now();
      IF NOT FOUND THEN
        RAISE EXCEPTION 'Service % is unavailable for online purchase in currency %',v_item_id,p_currency_code USING ERRCODE='22023';
      END IF;

    ELSIF v_type='product' THEN
      SELECT p.pricing_model,
        coalesce(
          (SELECT pt.name FROM public.product_translations pt WHERE pt.product_id=p.id AND pt.locale=v_locale LIMIT 1),
          (SELECT pt.name FROM public.product_translations pt WHERE pt.product_id=p.id AND pt.locale='ar' LIMIT 1),
          p.slug
        ),
        p.sku, p.track_inventory, p.stock_quantity, p.allow_backorder,
        pr.id, pr.amount, pr.price_type, pr.billing_period
      INTO v_price_model,v_name,v_code,v_track_inventory,v_stock,v_allow_backorder,
        v_source_price_id,v_unit_price,v_price_type,v_billing_period
      FROM public.products p
      JOIN LATERAL (
        SELECT id,amount,price_type,billing_period
        FROM public.product_prices
        WHERE product_id=p.id AND variant_id IS NULL AND currency_code=p_currency_code
          AND is_active AND valid_from<=now() AND (valid_until IS NULL OR valid_until>now())
          AND price_type IN ('fixed','per_user','per_branch')
        ORDER BY CASE price_type WHEN p.pricing_model THEN 0 WHEN 'fixed' THEN 1 ELSE 2 END,
          valid_from DESC,created_at DESC LIMIT 1
      ) pr ON true
      WHERE p.id=v_item_id AND p.status='published' AND p.archived_at IS NULL
        AND p.published_at IS NOT NULL AND p.published_at<=now()
      FOR UPDATE OF p;
      IF NOT FOUND THEN
        RAISE EXCEPTION 'Product % is unavailable for online purchase in currency %',v_item_id,p_currency_code USING ERRCODE='22023';
      END IF;
      IF v_price_model='subscription' THEN
        RAISE EXCEPTION 'Recurring product subscriptions must be provisioned through the subscription workflow' USING ERRCODE='22023';
      END IF;
      IF coalesce(v_track_inventory,false) THEN
        IF v_stock<v_quantity AND NOT coalesce(v_allow_backorder,false) THEN
          RAISE EXCEPTION 'Insufficient stock for product %',v_item_id USING ERRCODE='23514';
        END IF;
        v_reserved := least(v_stock::numeric,v_quantity);
        IF v_reserved>0 THEN
          UPDATE public.products
          SET stock_quantity=stock_quantity-v_reserved::integer
          WHERE id=v_item_id;
          v_stock_reserved := true;
        END IF;
      END IF;

    ELSIF v_type='package' THEN
      SELECT p.slug,p.id
      INTO v_code,v_item_id
      FROM public.packages p
      WHERE p.id=v_item_id AND p.status='published' AND p.archived_at IS NULL
        AND p.published_at IS NOT NULL AND p.published_at<=now();
      IF NOT FOUND THEN
        RAISE EXCEPTION 'Package % is unavailable',v_item_id USING ERRCODE='22023';
      END IF;
      SELECT coalesce(
          (SELECT pt.name FROM public.package_translations pt WHERE pt.package_id=v_item_id AND pt.locale=v_locale LIMIT 1),
          (SELECT pt.name FROM public.package_translations pt WHERE pt.package_id=v_item_id AND pt.locale='ar' LIMIT 1),
          v_code
        )
      INTO v_name;
      SELECT pp.id,pp.amount,pp.price_type,pp.billing_period
      INTO v_source_price_id,v_unit_price,v_price_type,v_billing_period
      FROM public.package_prices pp
      WHERE pp.package_id=v_item_id AND pp.currency_code=p_currency_code
        AND pp.is_active AND pp.valid_from<=now() AND (pp.valid_until IS NULL OR pp.valid_until>now())
        AND pp.price_type='fixed'
      ORDER BY pp.valid_from DESC,pp.created_at DESC LIMIT 1;
      IF NOT FOUND THEN
        RAISE EXCEPTION 'Package % has no active fixed price for currency %',v_item_id,p_currency_code USING ERRCODE='22023';
      END IF;
    ELSE
      RAISE EXCEPTION 'Unsupported order item type: %',v_type USING ERRCODE='22023';
    END IF;

    v_line_subtotal := round(v_unit_price*v_quantity,4);
    v_subtotal := v_subtotal+v_line_subtotal;
    v_lines := v_lines || jsonb_build_array(jsonb_build_object(
      'type',v_type,'id',v_item_id,'name',v_name,'code',v_code,
      'source_price_id',v_source_price_id,'price_type',v_price_type,
      'billing_period',v_billing_period,'quantity',v_quantity,
      'unit_price',v_unit_price,'line_subtotal',v_line_subtotal,
      'reserved_quantity',v_reserved
    ));
  END LOOP;

  IF v_subtotal<=0 THEN
    RAISE EXCEPTION 'An order with zero total is not eligible for checkout' USING ERRCODE='22023';
  END IF;

  IF p_coupon_code IS NOT NULL AND trim(p_coupon_code)<>'' THEN
    SELECT c.id,c.campaign_id,c.maximum_redemptions,c.per_customer_limit,c.starts_at,c.ends_at,
      d.discount_type,d.discount_value,d.currency_code,d.minimum_order_amount,d.maximum_discount_amount,
      d.maximum_redemptions,d.per_customer_limit,d.starts_at,d.ends_at
    INTO v_coupon_id,v_campaign_id,v_coupon_max_redemptions,v_coupon_customer_limit,
      v_coupon_starts_at,v_coupon_ends_at,v_campaign_discount_type,v_campaign_discount_value,
      v_campaign_currency,v_minimum_order,v_maximum_discount,v_campaign_max_redemptions,
      v_campaign_customer_limit,v_campaign_starts_at,v_campaign_ends_at
    FROM public.coupons c
    JOIN public.discount_campaigns d ON d.id=c.campaign_id
    WHERE upper(c.code)=upper(trim(p_coupon_code))
    FOR UPDATE OF c;
    IF NOT FOUND THEN RAISE EXCEPTION 'Coupon code is invalid' USING ERRCODE='22023'; END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.coupons c
      JOIN public.discount_campaigns d ON d.id=c.campaign_id
      WHERE c.id=v_coupon_id AND c.is_active AND d.status='active'
    ) THEN
      RAISE EXCEPTION 'Coupon or campaign is not active' USING ERRCODE='22023';
    END IF;
    IF (v_coupon_starts_at IS NOT NULL AND v_coupon_starts_at>now())
       OR (v_coupon_ends_at IS NOT NULL AND v_coupon_ends_at<=now())
       OR (v_campaign_starts_at IS NOT NULL AND v_campaign_starts_at>now())
       OR (v_campaign_ends_at IS NOT NULL AND v_campaign_ends_at<=now()) THEN
      RAISE EXCEPTION 'Coupon is outside its validity period' USING ERRCODE='22023';
    END IF;
    IF v_minimum_order IS NOT NULL AND v_subtotal<v_minimum_order THEN
      RAISE EXCEPTION 'The order does not meet the coupon minimum amount' USING ERRCODE='22023';
    END IF;
    IF v_campaign_discount_type='fixed' AND v_campaign_currency IS DISTINCT FROM p_currency_code THEN
      RAISE EXCEPTION 'Coupon fixed discount currency does not match order currency' USING ERRCODE='22023';
    END IF;

    SELECT count(*) INTO v_used_count FROM public.coupon_redemptions WHERE coupon_id=v_coupon_id;
    IF v_coupon_max_redemptions IS NOT NULL AND v_used_count>=v_coupon_max_redemptions THEN
      RAISE EXCEPTION 'Coupon redemption limit has been reached' USING ERRCODE='22023';
    END IF;
    SELECT count(*) INTO v_used_count FROM public.coupon_redemptions WHERE campaign_id=v_campaign_id;
    IF v_campaign_max_redemptions IS NOT NULL AND v_used_count>=v_campaign_max_redemptions THEN
      RAISE EXCEPTION 'Campaign redemption limit has been reached' USING ERRCODE='22023';
    END IF;
    SELECT count(*) INTO v_customer_used_count FROM public.coupon_redemptions
      WHERE coupon_id=v_coupon_id AND user_id=v_user_id;
    IF v_coupon_customer_limit IS NOT NULL AND v_customer_used_count>=v_coupon_customer_limit THEN
      RAISE EXCEPTION 'Customer coupon usage limit has been reached' USING ERRCODE='22023';
    END IF;
    SELECT count(*) INTO v_customer_used_count FROM public.coupon_redemptions
      WHERE campaign_id=v_campaign_id AND user_id=v_user_id;
    IF v_campaign_customer_limit IS NOT NULL AND v_customer_used_count>=v_campaign_customer_limit THEN
      RAISE EXCEPTION 'Customer campaign usage limit has been reached' USING ERRCODE='22023';
    END IF;

    SELECT count(*) INTO v_target_count FROM public.discount_campaign_targets WHERE campaign_id=v_campaign_id;
    IF v_target_count=0 THEN
      v_eligible_subtotal:=v_subtotal;
      v_eligible_count:=jsonb_array_length(v_lines);
    ELSE
      FOR v_line IN SELECT value FROM jsonb_array_elements(v_lines)
      LOOP
        IF EXISTS (
          SELECT 1 FROM public.discount_campaign_targets t
          WHERE t.campaign_id=v_campaign_id
            AND ((v_line.value->>'type'='product' AND t.product_id=(v_line.value->>'id')::uuid)
              OR (v_line.value->>'type'='package' AND t.package_id=(v_line.value->>'id')::uuid)
              OR (v_line.value->>'type'='service' AND t.service_id=(v_line.value->>'id')::uuid))
        ) THEN
          v_eligible_subtotal:=v_eligible_subtotal+(v_line.value->>'line_subtotal')::numeric;
          v_eligible_count:=v_eligible_count+1;
        END IF;
      END LOOP;
    END IF;
    IF v_eligible_subtotal<=0 THEN
      RAISE EXCEPTION 'Coupon does not apply to the selected items' USING ERRCODE='22023';
    END IF;

    IF v_campaign_discount_type='percentage' THEN
      v_discount:=round(v_eligible_subtotal*v_campaign_discount_value/100,4);
    ELSE
      v_discount:=least(v_campaign_discount_value,v_eligible_subtotal);
    END IF;
    IF v_maximum_discount IS NOT NULL THEN v_discount:=least(v_discount,v_maximum_discount); END IF;
    v_discount:=least(v_discount,v_eligible_subtotal);
  END IF;

  v_order_number := 'ORD-' || to_char(current_date,'YYYY') || '-' ||
    lpad(nextval('app_private.order_number_seq'::regclass)::text,8,'0');

  INSERT INTO public.orders(
    order_number,user_id,organization_id,status,currency_code,coupon_id,
    subtotal,discount_total,tax_total,total_amount,idempotency_key,
    request_fingerprint,stock_reserved,reservation_expires_at,created_by
  )
  VALUES (
    v_order_number,v_user_id,p_organization_id,'pending_payment',p_currency_code,v_coupon_id,
    v_subtotal,v_discount,0,v_subtotal-v_discount,p_idempotency_key,
    v_fingerprint,v_stock_reserved,CASE WHEN v_stock_reserved THEN now()+interval '30 minutes' ELSE NULL END,
    v_user_id
  )
  RETURNING id INTO v_order_id;

  v_applied_discount:=0;
  v_eligible_seen:=0;
  FOR v_line IN SELECT value FROM jsonb_array_elements(v_lines)
  LOOP
    v_line_discount:=0;
    IF v_discount>0 THEN
      IF v_target_count=0 OR EXISTS (
        SELECT 1 FROM public.discount_campaign_targets t
        WHERE t.campaign_id=v_campaign_id
          AND ((v_line.value->>'type'='product' AND t.product_id=(v_line.value->>'id')::uuid)
            OR (v_line.value->>'type'='package' AND t.package_id=(v_line.value->>'id')::uuid)
            OR (v_line.value->>'type'='service' AND t.service_id=(v_line.value->>'id')::uuid))
      ) THEN
        v_eligible_seen:=v_eligible_seen+1;
        IF v_eligible_seen=v_eligible_count THEN
          v_line_discount:=v_discount-v_applied_discount;
        ELSE
          v_line_discount:=round(v_discount*(v_line.value->>'line_subtotal')::numeric/v_eligible_subtotal,4);
        END IF;
        v_line_discount:=least(v_line_discount,(v_line.value->>'line_subtotal')::numeric);
        v_applied_discount:=v_applied_discount+v_line_discount;
      END IF;
    END IF;

    INSERT INTO public.order_items(
      order_id,item_type,service_id,product_id,package_id,source_price_id,
      item_name_snapshot,item_code_snapshot,price_type_snapshot,billing_period_snapshot,
      quantity,unit_price,line_subtotal,discount_amount,tax_amount,line_total,
      reserved_quantity,item_snapshot,sort_order
    )
    VALUES (
      v_order_id,v_line.value->>'type',
      CASE WHEN v_line.value->>'type'='service' THEN (v_line.value->>'id')::uuid END,
      CASE WHEN v_line.value->>'type'='product' THEN (v_line.value->>'id')::uuid END,
      CASE WHEN v_line.value->>'type'='package' THEN (v_line.value->>'id')::uuid END,
      (v_line.value->>'source_price_id')::uuid,
      v_line.value->>'name',v_line.value->>'code',v_line.value->>'price_type',
      v_line.value->>'billing_period',(v_line.value->>'quantity')::numeric,
      (v_line.value->>'unit_price')::numeric,(v_line.value->>'line_subtotal')::numeric,
      v_line_discount,0,(v_line.value->>'line_subtotal')::numeric-v_line_discount,
      coalesce((v_line.value->>'reserved_quantity')::numeric,0),v_line.value,
      jsonb_array_length((SELECT coalesce(jsonb_agg(x),'[]'::jsonb) FROM jsonb_array_elements(v_lines) x))
    );
  END LOOP;

  -- A draft invoice is created from the immutable item snapshots; staff must issue it before payment.
  INSERT INTO public.invoices(
    order_id,customer_user_id,organization_id,status,invoice_date,currency_code,
    subtotal,discount_total,tax_total,total_amount,amount_paid,balance_due,created_by
  )
  VALUES (
    v_order_id,v_user_id,p_organization_id,'draft',current_date,p_currency_code,
    v_subtotal,v_discount,0,v_subtotal-v_discount,0,v_subtotal-v_discount,v_user_id
  )
  RETURNING id,invoice_number INTO v_invoice_id,v_invoice_number;

  INSERT INTO public.invoice_items(
    invoice_id,service_id,item_code,description,quantity,unit_label,unit_price,
    discount_amount,tax_amount,gross_amount,line_total,sort_order
  )
  SELECT
    v_invoice_id,oi.service_id,oi.item_code_snapshot,oi.item_name_snapshot,
    oi.quantity,CASE WHEN oi.item_type='product' THEN 'unit' ELSE 'item' END,
    oi.unit_price,oi.discount_amount,oi.tax_amount,oi.line_subtotal,oi.line_total,oi.sort_order
  FROM public.order_items oi WHERE oi.order_id=v_order_id
  ORDER BY oi.sort_order;

  IF v_coupon_id IS NOT NULL THEN
    INSERT INTO public.coupon_redemptions(coupon_id,campaign_id,order_id,user_id,discount_amount,currency_code)
    VALUES(v_coupon_id,v_campaign_id,v_order_id,v_user_id,v_discount,p_currency_code);
  END IF;

  INSERT INTO public.notifications(user_id,channel,category,title,body,resource_type,resource_id,payload)
  VALUES (
    v_user_id,'in_app','operational','تم استلام طلبك',
    'تم إنشاء طلبك بنجاح، وسيتم إشعارك عند تحديث حالته.',
    'order',v_order_id,
    jsonb_build_object('order_number',v_order_number,'invoice_id',v_invoice_id)
  );

  RETURN jsonb_build_object(
    'ok',true,'reused',false,'order_id',v_order_id,'order_number',v_order_number,
    'status','pending_payment','invoice_id',v_invoice_id,'invoice_number',v_invoice_number,
    'invoice_status','draft','currency_code',p_currency_code,'subtotal',v_subtotal,
    'discount_total',v_discount,'tax_total',0,'total_amount',v_subtotal-v_discount
  );
END;
$function$;

REVOKE ALL ON FUNCTION app_private.create_order_internal(text,jsonb,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION app_private.create_order_internal(text,jsonb,uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_order(
  p_currency_code text,
  p_items jsonb,
  p_organization_id uuid DEFAULT NULL,
  p_coupon_code text DEFAULT NULL,
  p_idempotency_key text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE sql
SECURITY INVOKER
SET search_path TO ''
AS $function$
  SELECT app_private.create_order_internal(
    p_currency_code,p_items,p_organization_id,p_coupon_code,p_idempotency_key
  );
$function$;
REVOKE ALL ON FUNCTION public.create_order(text,jsonb,uuid,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_order(text,jsonb,uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION app_private.cancel_customer_order(p_order_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_changed integer;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication is required' USING ERRCODE='28000'; END IF;
  UPDATE public.orders SET status='cancelled'
  WHERE id=p_order_id AND user_id=auth.uid() AND status='pending_payment';
  GET DIAGNOSTICS v_changed = ROW_COUNT;
  IF v_changed=0 THEN RAISE EXCEPTION 'Order not found or no longer cancellable' USING ERRCODE='42501'; END IF;
  RETURN true;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.cancel_customer_order(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION app_private.cancel_customer_order(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.cancel_order(p_order_id uuid)
RETURNS boolean
LANGUAGE sql
SECURITY INVOKER
SET search_path TO ''
AS $function$
  SELECT app_private.cancel_customer_order(p_order_id);
$function$;
REVOKE ALL ON FUNCTION public.cancel_order(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.cancel_order(uuid) TO authenticated;

-- Subscription and contract timestamps.
CREATE TRIGGER set_contracts_updated_at BEFORE UPDATE ON public.contracts
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
CREATE TRIGGER set_subscriptions_updated_at BEFORE UPDATE ON public.subscriptions
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();
CREATE TRIGGER audit_orders AFTER INSERT OR UPDATE OR DELETE ON public.orders
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
CREATE TRIGGER audit_order_items AFTER INSERT OR UPDATE OR DELETE ON public.order_items
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
CREATE TRIGGER audit_contracts AFTER INSERT OR UPDATE OR DELETE ON public.contracts
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();
CREATE TRIGGER audit_subscriptions AFTER INSERT OR UPDATE OR DELETE ON public.subscriptions
FOR EACH ROW EXECUTE FUNCTION app_private.write_audit_log();

-- RLS on all newly exposed tables; customers can only see their own records.
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.coupon_redemptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.contracts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.contract_documents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.subscriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.subscription_cycles ENABLE ROW LEVEL SECURITY;

CREATE POLICY orders_customer_or_staff_read ON public.orders
FOR SELECT TO authenticated USING (
  user_id=(SELECT auth.uid())
  OR (organization_id IS NOT NULL AND app_private.is_organization_member(organization_id))
  OR app_private.has_permission('sales.quotes.read')
  OR app_private.has_permission('finance.read')
);
CREATE POLICY orders_staff_update ON public.orders
FOR UPDATE TO authenticated
USING (app_private.has_permission('sales.quotes.manage') OR app_private.has_permission('finance.manage'))
WITH CHECK (app_private.has_permission('sales.quotes.manage') OR app_private.has_permission('finance.manage'));

CREATE POLICY order_items_parent_read ON public.order_items
FOR SELECT TO authenticated USING (
  EXISTS (
    SELECT 1 FROM public.orders o
    WHERE o.id=order_id AND (
      o.user_id=(SELECT auth.uid())
      OR (o.organization_id IS NOT NULL AND app_private.is_organization_member(o.organization_id))
      OR app_private.has_permission('sales.quotes.read')
      OR app_private.has_permission('finance.read')
    )
  )
);
CREATE POLICY order_status_history_parent_read ON public.order_status_history
FOR SELECT TO authenticated USING (
  EXISTS (
    SELECT 1 FROM public.orders o
    WHERE o.id=order_id AND (
      o.user_id=(SELECT auth.uid())
      OR (o.organization_id IS NOT NULL AND app_private.is_organization_member(o.organization_id))
      OR app_private.has_permission('sales.quotes.read')
      OR app_private.has_permission('finance.read')
    )
  )
);

CREATE POLICY contracts_customer_or_staff_read ON public.contracts
FOR SELECT TO authenticated USING (
  (customer_user_id=(SELECT auth.uid()))
  OR (organization_id IS NOT NULL AND app_private.is_organization_member(organization_id))
  OR app_private.has_permission('support.contracts.read')
  OR app_private.has_permission('support.contracts.manage')
);
CREATE POLICY contracts_staff_insert ON public.contracts
FOR INSERT TO authenticated WITH CHECK (
  app_private.has_permission('support.contracts.manage')
  AND created_by=(SELECT auth.uid())
);
CREATE POLICY contracts_staff_update ON public.contracts
FOR UPDATE TO authenticated
USING (app_private.has_permission('support.contracts.manage'))
WITH CHECK (app_private.has_permission('support.contracts.manage'));
CREATE POLICY contracts_staff_delete ON public.contracts
FOR DELETE TO authenticated USING (app_private.has_permission('support.contracts.manage'));

CREATE POLICY contract_documents_customer_or_staff_read ON public.contract_documents
FOR SELECT TO authenticated USING (
  EXISTS (
    SELECT 1 FROM public.contracts c
    WHERE c.id=contract_id AND (
      c.customer_user_id=(SELECT auth.uid())
      OR (c.organization_id IS NOT NULL AND app_private.is_organization_member(c.organization_id))
      OR app_private.has_permission('support.contracts.read')
      OR app_private.has_permission('support.contracts.manage')
    )
  )
);
CREATE POLICY contract_documents_staff_insert ON public.contract_documents
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('support.contracts.manage'));
CREATE POLICY contract_documents_staff_delete ON public.contract_documents
FOR DELETE TO authenticated USING (app_private.has_permission('support.contracts.manage'));

CREATE POLICY subscriptions_customer_or_staff_read ON public.subscriptions
FOR SELECT TO authenticated USING (
  customer_user_id=(SELECT auth.uid())
  OR (organization_id IS NOT NULL AND app_private.is_organization_member(organization_id))
  OR app_private.has_permission('finance.read')
);
CREATE POLICY subscriptions_staff_insert ON public.subscriptions
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('finance.manage'));
CREATE POLICY subscriptions_staff_update ON public.subscriptions
FOR UPDATE TO authenticated
USING (app_private.has_permission('finance.manage'))
WITH CHECK (app_private.has_permission('finance.manage'));
CREATE POLICY subscriptions_staff_delete ON public.subscriptions
FOR DELETE TO authenticated USING (app_private.has_permission('finance.manage'));

CREATE POLICY subscription_cycles_customer_or_staff_read ON public.subscription_cycles
FOR SELECT TO authenticated USING (
  EXISTS (
    SELECT 1 FROM public.subscriptions s
    WHERE s.id=subscription_id AND (
      s.customer_user_id=(SELECT auth.uid())
      OR (s.organization_id IS NOT NULL AND app_private.is_organization_member(s.organization_id))
      OR app_private.has_permission('finance.read')
    )
  )
);
CREATE POLICY subscription_cycles_staff_manage ON public.subscription_cycles
FOR ALL TO authenticated
USING (app_private.has_permission('finance.manage'))
WITH CHECK (app_private.has_permission('finance.manage'));

-- Expose only the operations the web/mobile clients need; RLS controls the rows.
GRANT SELECT,UPDATE ON public.orders TO authenticated;
GRANT SELECT ON public.order_items,public.order_status_history TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.contracts,public.contract_documents,
  public.subscriptions,public.subscription_cycles TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.orders,public.order_items,
  public.order_status_history,public.coupon_redemptions,public.contracts,
  public.contract_documents,public.subscriptions,public.subscription_cycles TO service_role;
GRANT SELECT ON public.orders,public.order_items,public.order_status_history,
  public.contracts,public.contract_documents,public.subscriptions,public.subscription_cycles
TO authenticated;

-- Enable Realtime on customer-facing operational records when the standard publication exists.
DO $$
DECLARE
  t text;
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname='supabase_realtime') THEN
    FOREACH t IN ARRAY ARRAY[
      'orders','order_items','order_status_history','contracts','subscriptions','subscription_cycles','notifications'
    ] LOOP
      IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables
        WHERE pubname='supabase_realtime' AND schemaname='public' AND tablename=t
      ) THEN
        EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I',t);
      END IF;
    END LOOP;
  END IF;
END $$;

-- No tax, payment gateway, renewal authorization, products, or customers are fabricated/activated.
