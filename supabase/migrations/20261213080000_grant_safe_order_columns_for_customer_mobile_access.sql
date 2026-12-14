-- Permit customer order history in the Android app through the existing
-- security-invoker orders_api view.
--
-- Row-level security remains the authorization boundary: customers can only
-- read orders they own or orders belonging to an organization they belong to.
-- Column privileges intentionally exclude internal_note and staff-only fields.

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'orders'
      AND c.relrowsecurity = true
  ) THEN
    RAISE EXCEPTION 'RLS must remain enabled on public.orders before granting customer reads';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'orders'
      AND policyname = 'orders_customer_or_staff_read'
      AND cmd = 'SELECT'
  ) THEN
    RAISE EXCEPTION 'Expected customer/staff order SELECT policy is missing';
  END IF;
END;
$$;

GRANT SELECT (
  id,
  order_number,
  user_id,
  organization_id,
  status,
  currency_code,
  coupon_id,
  subtotal,
  discount_total,
  tax_total,
  total_amount,
  customer_note,
  created_at,
  updated_at
) ON TABLE public.orders TO authenticated;

COMMENT ON VIEW public.orders_api IS
  'Security-invoker customer-safe order projection. Internal notes and staff-only fields are omitted; underlying orders RLS still applies.';
