ALTER TABLE public.notifications
  ADD COLUMN IF NOT EXISTS delivery_claimed_at timestamptz,
  ADD COLUMN IF NOT EXISTS delivery_retry_after timestamptz NOT NULL DEFAULT now();

CREATE INDEX IF NOT EXISTS idx_notifications_push_retry
  ON public.notifications(delivery_retry_after,created_at)
  WHERE channel='push' AND delivery_status IN ('pending','failed');

CREATE OR REPLACE FUNCTION public.claim_pending_push_notifications(p_limit integer DEFAULT 50)
RETURNS TABLE(
  notification_id uuid,
  user_id uuid,
  title text,
  body text,
  action_url text,
  payload jsonb,
  device_token_id uuid,
  push_token text,
  platform text,
  attempt_number integer
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role'
     AND current_user<>'postgres' THEN
    RAISE EXCEPTION 'Service role required' USING ERRCODE='42501';
  END IF;

  -- Recover claims abandoned by an interrupted Edge Function invocation.
  UPDATE public.notifications n
  SET delivery_status='failed',
      delivery_claimed_at=NULL,
      delivery_retry_after=now()+interval '1 minute',
      delivery_error='Previous push dispatch did not finish; retry scheduled.'
  WHERE n.channel='push' AND n.delivery_status='sending'
    AND n.delivery_claimed_at IS NOT NULL
    AND n.delivery_claimed_at<now()-interval '10 minutes';

  -- Skip notifications that have no currently registered Expo device.
  UPDATE public.notifications n
  SET delivery_status='skipped',
      delivery_claimed_at=NULL,
      delivery_error='No active Expo push token is registered for this recipient.'
  WHERE n.channel='push'
    AND n.delivery_status IN ('pending','failed')
    AND n.delivery_attempts<5
    AND n.delivery_retry_after<=now()
    AND NOT EXISTS(
      SELECT 1 FROM public.device_tokens d
      WHERE d.user_id=n.user_id AND d.provider='expo' AND d.is_active
    );

  RETURN QUERY
  WITH candidates AS (
    SELECT n.id
    FROM public.notifications n
    WHERE n.channel='push'
      AND n.delivery_status IN ('pending','failed')
      AND n.delivery_attempts<5
      AND n.delivery_retry_after<=now()
      AND EXISTS(
        SELECT 1 FROM public.device_tokens d
        WHERE d.user_id=n.user_id AND d.provider='expo' AND d.is_active
      )
    ORDER BY n.created_at,n.id
    FOR UPDATE SKIP LOCKED
    LIMIT greatest(1,least(coalesce(p_limit,50),100))
  ),
  claimed AS (
    UPDATE public.notifications n
    SET delivery_status='sending',
        delivery_attempts=n.delivery_attempts+1,
        delivery_claimed_at=now(),
        delivery_error=NULL
    FROM candidates c
    WHERE n.id=c.id
    RETURNING n.*
  )
  SELECT c.id,c.user_id,c.title,c.body,c.action_url,c.payload,
         d.id,d.token,d.platform,c.delivery_attempts
  FROM claimed c
  JOIN public.device_tokens d ON d.user_id=c.user_id
  WHERE d.provider='expo' AND d.is_active
  ORDER BY c.created_at,d.created_at;
END;
$function$;
REVOKE ALL ON FUNCTION public.claim_pending_push_notifications(integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.claim_pending_push_notifications(integer) TO service_role;

CREATE OR REPLACE FUNCTION public.record_push_notification_ticket(
  p_notification_id uuid,
  p_device_token_id uuid,
  p_attempt_number integer,
  p_ticket_id text,
  p_ticket_status text,
  p_error_code text DEFAULT NULL,
  p_error_message text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_attempt_id uuid;
BEGIN
  IF coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role'
     AND current_user<>'postgres' THEN
    RAISE EXCEPTION 'Service role required' USING ERRCODE='42501';
  END IF;
  IF p_ticket_status NOT IN ('accepted','failed') THEN
    RAISE EXCEPTION 'Invalid push ticket status' USING ERRCODE='22023';
  END IF;

  INSERT INTO app_private.notification_delivery_attempts(
    notification_id,device_token_id,attempt_number,provider_ticket_id,status,
    error_code,error_message,sent_at
  )
  VALUES(
    p_notification_id,p_device_token_id,p_attempt_number,p_ticket_id,p_ticket_status,
    left(p_error_code,120),left(p_error_message,1000),now()
  )
  ON CONFLICT(notification_id,device_token_id,attempt_number)
  DO UPDATE SET provider_ticket_id=EXCLUDED.provider_ticket_id,status=EXCLUDED.status,
    error_code=EXCLUDED.error_code,error_message=EXCLUDED.error_message,sent_at=now()
  RETURNING id INTO v_attempt_id;

  IF p_error_code='DeviceNotRegistered' THEN
    UPDATE public.device_tokens SET is_active=false,updated_at=now()
    WHERE id=p_device_token_id;
  END IF;

  IF p_ticket_status='accepted' THEN
    UPDATE public.notifications
    SET delivery_status='sent',
        sent_at=now(),
        provider_message_id=left(p_ticket_id,200),
        delivery_claimed_at=NULL,
        delivery_retry_after=now(),
        delivery_error=NULL
    WHERE id=p_notification_id AND channel='push';
  ELSE
    UPDATE public.notifications
    SET delivery_status=CASE WHEN delivery_status IN ('sent','delivered') THEN delivery_status ELSE 'failed' END,
        delivery_claimed_at=NULL,
        delivery_retry_after=now()+make_interval(
          secs=>least(3600,60*power(2,greatest(delivery_attempts-1,0))::integer)
        ),
        delivery_error=left(coalesce(p_error_message,p_error_code,'Push delivery failed'),1000)
    WHERE id=p_notification_id AND channel='push';
  END IF;

  RETURN v_attempt_id IS NOT NULL;
END;
$function$;
REVOKE ALL ON FUNCTION public.record_push_notification_ticket(uuid,uuid,integer,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.record_push_notification_ticket(uuid,uuid,integer,text,text,text,text) TO service_role;
