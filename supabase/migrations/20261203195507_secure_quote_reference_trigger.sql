CREATE OR REPLACE FUNCTION app_private.assign_quote_reference()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  NEW.reference_code := 'QR-' || to_char(now(), 'YYYYMMDD') || '-' ||
    lpad(nextval('public.quote_request_reference_seq')::text, 6, '0');
  NEW.created_at := now();
  NEW.updated_at := now();
  NEW.status := 'new';
  NEW.priority := 'normal';
  NEW.assigned_to := NULL;
  NEW.internal_notes := NULL;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.assign_quote_reference() FROM PUBLIC, anon, authenticated, service_role;
DROP FUNCTION IF EXISTS app_private.reject_audit_log_mutation();
