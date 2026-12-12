CREATE OR REPLACE FUNCTION public.create_mobile_order(
  p_currency_code text,
  p_items jsonb,
  p_organization_id uuid DEFAULT NULL,
  p_coupon_code text DEFAULT NULL,
  p_idempotency_key text DEFAULT NULL,
  p_customer_note text DEFAULT NULL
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

REVOKE ALL ON FUNCTION public.create_mobile_order(text,jsonb,uuid,text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_mobile_order(text,jsonb,uuid,text,text,text) TO authenticated;

COMMENT ON FUNCTION public.create_mobile_order(text,jsonb,uuid,text,text,text)
IS 'Creates an order using the existing secure order pipeline and stores customer contact and preferred payment details in the owner-visible customer_note field.';
