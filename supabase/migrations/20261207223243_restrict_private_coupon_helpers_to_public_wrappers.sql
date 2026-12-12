REVOKE USAGE ON SCHEMA app_private FROM anon;

REVOKE ALL ON FUNCTION app_private.list_public_offers_internal() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION app_private.lookup_public_coupon_internal(text) FROM PUBLIC, anon, authenticated;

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
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT * FROM app_private.list_public_offers_internal();
$function$;
REVOKE ALL ON FUNCTION public.list_public_offers() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.list_public_offers() TO anon, authenticated;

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
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT * FROM app_private.lookup_public_coupon_internal(p_code);
$function$;
REVOKE ALL ON FUNCTION public.lookup_public_coupon(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.lookup_public_coupon(text) TO anon, authenticated;
