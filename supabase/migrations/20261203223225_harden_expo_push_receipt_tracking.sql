ALTER TABLE app_private.notification_delivery_attempts
  ADD COLUMN IF NOT EXISTS receipt_claimed_at timestamptz;

CREATE OR REPLACE FUNCTION public.claim_pending_push_receipts(p_limit integer DEFAULT 100)
RETURNS TABLE(attempt_id uuid,provider_ticket_id text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role'
     AND current_user<>'postgres' THEN
    RAISE EXCEPTION 'Service role required' USING ERRCODE='42501';
  END IF;

  RETURN QUERY
  WITH candidates AS (
    SELECT a.id
    FROM app_private.notification_delivery_attempts a
    WHERE a.status='accepted'
      AND a.provider_ticket_id IS NOT NULL
      AND a.receipt_checked_at IS NULL
      AND (a.receipt_claimed_at IS NULL OR a.receipt_claimed_at<now()-interval '10 minutes')
      AND a.sent_at<=now()-interval '15 minutes'
    ORDER BY a.sent_at
    FOR UPDATE SKIP LOCKED
    LIMIT greatest(1,least(coalesce(p_limit,100),100))
  ),
  claimed AS (
    UPDATE app_private.notification_delivery_attempts a
    SET receipt_claimed_at=now()
    FROM candidates c
    WHERE a.id=c.id
    RETURNING a.id,a.provider_ticket_id
  )
  SELECT c.id,c.provider_ticket_id FROM claimed c;
END;
$function$;
REVOKE ALL ON FUNCTION public.claim_pending_push_receipts(integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.claim_pending_push_receipts(integer) TO service_role;

CREATE OR REPLACE FUNCTION public.record_push_notification_receipt(
  p_attempt_id uuid,
  p_receipt_status text,
  p_error_code text DEFAULT NULL,
  p_error_message text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_notification_id uuid;
  v_device_token_id uuid;
  v_accepted integer;
  v_failed integer;
  v_delivered integer;
  v_status text;
BEGIN
  IF coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role'
     AND current_user<>'postgres' THEN
    RAISE EXCEPTION 'Service role required' USING ERRCODE='42501';
  END IF;

  IF p_receipt_status NOT IN ('delivered','failed') THEN
    RAISE EXCEPTION 'Invalid receipt status' USING ERRCODE='22023';
  END IF;

  v_status:=CASE WHEN p_error_code='DeviceNotRegistered' THEN 'device_not_registered' ELSE p_receipt_status END;

  UPDATE app_private.notification_delivery_attempts
  SET status=v_status,
      error_code=left(p_error_code,120),
      error_message=left(p_error_message,1000),
      receipt_checked_at=now(),
      receipt_claimed_at=NULL,
      updated_at=now()
  WHERE id=p_attempt_id
  RETURNING notification_id,device_token_id INTO v_notification_id,v_device_token_id;

  IF v_notification_id IS NULL THEN RETURN false; END IF;

  IF p_error_code='DeviceNotRegistered' THEN
    UPDATE public.device_tokens SET is_active=false,updated_at=now()
    WHERE id=v_device_token_id;
  END IF;

  SELECT
    count(*) FILTER (WHERE status='accepted'),
    count(*) FILTER (WHERE status IN ('failed','device_not_registered')),
    count(*) FILTER (WHERE status='delivered')
  INTO v_accepted,v_failed,v_delivered
  FROM app_private.notification_delivery_attempts
  WHERE notification_id=v_notification_id;

  IF v_accepted=0 AND v_delivered>0 THEN
    UPDATE public.notifications SET delivery_status='delivered',delivery_error=NULL
    WHERE id=v_notification_id;
  ELSIF v_accepted=0 AND v_failed>0 AND v_delivered=0 THEN
    UPDATE public.notifications SET delivery_status='failed'
    WHERE id=v_notification_id AND delivery_status<>'delivered';
  END IF;

  RETURN true;
END;
$function$;
REVOKE ALL ON FUNCTION public.record_push_notification_receipt(uuid,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.record_push_notification_receipt(uuid,text,text,text) TO service_role;

CREATE OR REPLACE FUNCTION public.release_push_receipt_claim(p_attempt_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_count integer;
BEGIN
  IF coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role'
     AND current_user<>'postgres' THEN
    RAISE EXCEPTION 'Service role required' USING ERRCODE='42501';
  END IF;
  UPDATE app_private.notification_delivery_attempts
  SET receipt_claimed_at=NULL,updated_at=now()
  WHERE id=p_attempt_id AND receipt_checked_at IS NULL;
  GET DIAGNOSTICS v_count=ROW_COUNT;
  RETURN v_count=1;
END;
$function$;
REVOKE ALL ON FUNCTION public.release_push_receipt_claim(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.release_push_receipt_claim(uuid) TO service_role;
