GRANT USAGE ON SCHEMA app_private TO authenticated, anon;

CREATE OR REPLACE FUNCTION app_private.mark_my_notifications_read_internal(p_notification_id uuid DEFAULT NULL)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_updated integer := 0;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required' USING ERRCODE = '28000';
  END IF;

  IF p_notification_id IS NULL THEN
    UPDATE public.notifications AS n
       SET read_at = COALESCE(n.read_at, pg_catalog.now())
     WHERE n.user_id = v_user_id
       AND n.read_at IS NULL;
  ELSE
    UPDATE public.notifications AS n
       SET read_at = COALESCE(n.read_at, pg_catalog.now())
     WHERE n.id = p_notification_id
       AND n.user_id = v_user_id;
  END IF;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.mark_my_notifications_read_internal(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION app_private.mark_my_notifications_read_internal(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.mark_my_notifications_read(p_notification_id uuid DEFAULT NULL)
RETURNS integer
LANGUAGE sql
SET search_path = ''
AS $function$
  SELECT app_private.mark_my_notifications_read_internal(p_notification_id);
$function$;
REVOKE ALL ON FUNCTION public.mark_my_notifications_read(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_my_notifications_read(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION app_private.create_mobile_order_internal(
  p_currency_code text,
  p_items jsonb,
  p_organization_id uuid,
  p_coupon_code text,
  p_idempotency_key text,
  p_customer_note text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_result jsonb;
  v_order_id uuid;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required' USING ERRCODE = '28000';
  END IF;

  IF p_customer_note IS NOT NULL AND pg_catalog.octet_length(p_customer_note) > 4000 THEN
    RAISE EXCEPTION 'Customer order details are too long' USING ERRCODE = '22023';
  END IF;

  v_result := app_private.create_order_internal(
    p_currency_code,
    p_items,
    p_organization_id,
    p_coupon_code,
    p_idempotency_key
  );

  v_order_id := NULLIF(v_result->>'order_id', '')::uuid;
  IF v_order_id IS NULL THEN
    RAISE EXCEPTION 'Order creation did not return an order identifier' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.orders AS o
     SET customer_note = NULLIF(pg_catalog.btrim(p_customer_note), '')
   WHERE o.id = v_order_id
     AND o.user_id = v_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Order ownership verification failed' USING ERRCODE = '42501';
  END IF;

  RETURN v_result;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.create_mobile_order_internal(text,jsonb,uuid,text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION app_private.create_mobile_order_internal(text,jsonb,uuid,text,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_mobile_order(
  p_currency_code text,
  p_items jsonb,
  p_organization_id uuid DEFAULT NULL,
  p_coupon_code text DEFAULT NULL,
  p_idempotency_key text DEFAULT NULL,
  p_customer_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE sql
SET search_path = ''
AS $function$
  SELECT app_private.create_mobile_order_internal(
    p_currency_code,p_items,p_organization_id,p_coupon_code,p_idempotency_key,p_customer_note
  );
$function$;
REVOKE ALL ON FUNCTION public.create_mobile_order(text,jsonb,uuid,text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_mobile_order(text,jsonb,uuid,text,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION app_private.list_public_offers_internal()
RETURNS TABLE(
  id uuid,
  name text,
  description text,
  discount_type text,
  discount_value numeric,
  currency_code text,
  starts_at timestamptz,
  ends_at timestamptz,
  status text,
  coupon_code text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT
    d.id,
    d.name,
    d.description,
    d.discount_type,
    d.discount_value,
    d.currency_code,
    d.starts_at,
    d.ends_at,
    d.status,
    c.code AS coupon_code
  FROM public.discount_campaigns AS d
  LEFT JOIN LATERAL (
    SELECT cp.code
    FROM public.coupons AS cp
    WHERE cp.campaign_id = d.id
      AND cp.is_active
      AND (cp.starts_at IS NULL OR cp.starts_at <= pg_catalog.now())
      AND (cp.ends_at IS NULL OR cp.ends_at > pg_catalog.now())
    ORDER BY cp.created_at DESC
    LIMIT 1
  ) AS c ON true
  WHERE d.status = 'active'
    AND (d.starts_at IS NULL OR d.starts_at <= pg_catalog.now())
    AND (d.ends_at IS NULL OR d.ends_at > pg_catalog.now())
  ORDER BY d.created_at DESC
  LIMIT 100;
$function$;
REVOKE ALL ON FUNCTION app_private.list_public_offers_internal() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION app_private.list_public_offers_internal() TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.list_public_offers()
RETURNS TABLE(
  id uuid,
  name text,
  description text,
  discount_type text,
  discount_value numeric,
  currency_code text,
  starts_at timestamptz,
  ends_at timestamptz,
  status text,
  coupon_code text
)
LANGUAGE sql
STABLE
SET search_path = ''
AS $function$
  SELECT * FROM app_private.list_public_offers_internal();
$function$;
REVOKE ALL ON FUNCTION public.list_public_offers() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.list_public_offers() TO anon, authenticated;

CREATE OR REPLACE FUNCTION app_private.lookup_public_coupon_internal(p_code text)
RETURNS TABLE(
  id uuid,
  name text,
  description text,
  discount_type text,
  discount_value numeric,
  currency_code text,
  starts_at timestamptz,
  ends_at timestamptz,
  status text,
  coupon_code text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT
    d.id,
    d.name,
    d.description,
    d.discount_type,
    d.discount_value,
    d.currency_code,
    d.starts_at,
    d.ends_at,
    d.status,
    c.code AS coupon_code
  FROM public.coupons AS c
  JOIN public.discount_campaigns AS d ON d.id = c.campaign_id
  WHERE pg_catalog.upper(c.code) = pg_catalog.upper(pg_catalog.btrim(p_code))
    AND c.is_active
    AND d.status = 'active'
    AND (c.starts_at IS NULL OR c.starts_at <= pg_catalog.now())
    AND (c.ends_at IS NULL OR c.ends_at > pg_catalog.now())
    AND (d.starts_at IS NULL OR d.starts_at <= pg_catalog.now())
    AND (d.ends_at IS NULL OR d.ends_at > pg_catalog.now())
    AND p_code IS NOT NULL
    AND pg_catalog.length(p_code) BETWEEN 1 AND 64
  LIMIT 1;
$function$;
REVOKE ALL ON FUNCTION app_private.lookup_public_coupon_internal(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION app_private.lookup_public_coupon_internal(text) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.lookup_public_coupon(p_code text)
RETURNS TABLE(
  id uuid,
  name text,
  description text,
  discount_type text,
  discount_value numeric,
  currency_code text,
  starts_at timestamptz,
  ends_at timestamptz,
  status text,
  coupon_code text
)
LANGUAGE sql
STABLE
SET search_path = ''
AS $function$
  SELECT * FROM app_private.lookup_public_coupon_internal(p_code);
$function$;
REVOKE ALL ON FUNCTION public.lookup_public_coupon(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.lookup_public_coupon(text) TO anon, authenticated;
