REVOKE UPDATE ON public.orders FROM authenticated;
GRANT UPDATE (status,internal_note,updated_by) ON public.orders TO authenticated;

CREATE SEQUENCE IF NOT EXISTS app_private.subscription_number_seq;

CREATE OR REPLACE FUNCTION app_private.assign_subscription_number()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.subscription_number IS NULL OR NEW.subscription_number='' THEN
    NEW.subscription_number := 'SUB-' || to_char(current_date,'YYYY') || '-' ||
      lpad(nextval('app_private.subscription_number_seq'::regclass)::text,7,'0');
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.assign_subscription_number() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS assign_subscription_number_before_insert ON public.subscriptions;
CREATE TRIGGER assign_subscription_number_before_insert
BEFORE INSERT ON public.subscriptions
FOR EACH ROW EXECUTE FUNCTION app_private.assign_subscription_number();

-- Make cancellation the only direct customer-side order status transition.
DO $$
DECLARE
  fn text;
BEGIN
  SELECT pg_get_functiondef('app_private.guard_order_status_update()'::regprocedure) INTO fn;
  IF position('OLD.status = ''pending_payment''' in fn)=0 THEN
    RAISE EXCEPTION 'Expected order status guard definition was not found; stopping hardening migration';
  END IF;
END $$;
