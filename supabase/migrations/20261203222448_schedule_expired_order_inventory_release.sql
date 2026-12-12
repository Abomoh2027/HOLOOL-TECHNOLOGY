CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog;

GRANT USAGE ON SCHEMA cron TO postgres;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA cron TO postgres;

CREATE OR REPLACE FUNCTION app_private.expire_pending_order_reservations()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_expired integer;
BEGIN
  -- Scheduled maintenance is an internal trusted service operation.
  PERFORM set_config('request.jwt.claim.role','service_role',true);

  UPDATE public.orders
  SET status='cancelled',
      internal_note=coalesce(internal_note || E'\n','') || 'Automatically cancelled after payment reservation timeout.'
  WHERE status='pending_payment'
    AND stock_reserved
    AND reservation_expires_at IS NOT NULL
    AND reservation_expires_at <= now();

  GET DIAGNOSTICS v_expired = ROW_COUNT;
  RETURN v_expired;
END;
$function$;

REVOKE ALL ON FUNCTION app_private.expire_pending_order_reservations() FROM PUBLIC,anon,authenticated;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM cron.job WHERE jobname='holool-expire-order-reservations'
  ) THEN
    PERFORM cron.unschedule(jobid)
    FROM cron.job
    WHERE jobname='holool-expire-order-reservations';
  END IF;

  PERFORM cron.schedule(
    'holool-expire-order-reservations',
    '*/5 * * * *',
    'select app_private.expire_pending_order_reservations();'
  );
END $$;
