DROP FUNCTION IF EXISTS public.list_public_offers();
DROP FUNCTION IF EXISTS app_private.list_public_offers_internal();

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
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication is required' USING ERRCODE = '28000';
  END IF;

  RETURN QUERY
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
END;
$function$;

REVOKE ALL ON FUNCTION app_private.lookup_public_coupon_internal(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION app_private.lookup_public_coupon_internal(text) TO authenticated;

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
REVOKE ALL ON FUNCTION public.lookup_public_coupon(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.lookup_public_coupon(text) TO authenticated;
