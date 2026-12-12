ALTER TABLE public.notifications
  ADD COLUMN IF NOT EXISTS delivery_status text NOT NULL DEFAULT 'pending'
    CHECK (delivery_status IN ('pending','sending','sent','failed','skipped','delivered')),
  ADD COLUMN IF NOT EXISTS delivery_attempts integer NOT NULL DEFAULT 0 CHECK (delivery_attempts>=0),
  ADD COLUMN IF NOT EXISTS delivery_error text,
  ADD COLUMN IF NOT EXISTS provider_message_id text;

UPDATE public.notifications
SET delivery_status='sent'
WHERE channel='in_app' AND sent_at IS NOT NULL AND delivery_status='pending';

CREATE INDEX IF NOT EXISTS idx_notifications_push_pending
  ON public.notifications(created_at) WHERE channel='push' AND delivery_status='pending';

CREATE TABLE IF NOT EXISTS app_private.notification_delivery_attempts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  notification_id uuid NOT NULL REFERENCES public.notifications(id) ON DELETE CASCADE,
  device_token_id uuid NOT NULL REFERENCES public.device_tokens(id) ON DELETE RESTRICT,
  attempt_number integer NOT NULL CHECK (attempt_number>0),
  provider_ticket_id text,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','accepted','delivered','failed','device_not_registered')),
  error_code text,
  error_message text,
  sent_at timestamptz,
  receipt_checked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(notification_id,device_token_id,attempt_number)
);
CREATE INDEX IF NOT EXISTS idx_notification_delivery_receipts
  ON app_private.notification_delivery_attempts(status,sent_at)
  WHERE provider_ticket_id IS NOT NULL AND receipt_checked_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_notification_delivery_notification
  ON app_private.notification_delivery_attempts(notification_id,status);
ALTER TABLE app_private.notification_delivery_attempts ENABLE ROW LEVEL SECURITY;
CREATE POLICY notification_delivery_service_only
ON app_private.notification_delivery_attempts
FOR ALL TO service_role USING (true) WITH CHECK (true);
REVOKE ALL ON app_private.notification_delivery_attempts FROM PUBLIC,anon,authenticated;
GRANT ALL ON app_private.notification_delivery_attempts TO service_role;

CREATE TRIGGER set_notification_delivery_attempts_updated_at
BEFORE UPDATE ON app_private.notification_delivery_attempts
FOR EACH ROW EXECUTE FUNCTION app_private.set_updated_at();

-- In-app notifications are stored once. A separate push row is queued only for opted-in users
-- who currently have an active Expo push token.
CREATE OR REPLACE FUNCTION app_private.notify_user(
  p_user_id uuid,
  p_organization_id uuid,
  p_title text,
  p_body text,
  p_resource_type text,
  p_resource_id uuid,
  p_action_url text DEFAULT NULL,
  p_payload jsonb DEFAULT '{}'::jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_in_app_enabled boolean;
  v_push_enabled boolean;
  v_has_expo_token boolean;
  v_notification_id uuid;
BEGIN
  IF p_user_id IS NULL OR p_title IS NULL OR p_body IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT in_app_enabled,push_enabled
  INTO v_in_app_enabled,v_push_enabled
  FROM public.user_notification_preferences
  WHERE user_id=p_user_id;

  IF coalesce(v_in_app_enabled,true) IS TRUE THEN
    INSERT INTO public.notifications(
      user_id,organization_id,channel,category,title,body,action_url,
      resource_type,resource_id,payload,is_marketing,sent_at,delivery_status,created_by
    )
    VALUES(
      p_user_id,p_organization_id,'in_app','operational',left(p_title,180),left(p_body,2000),
      p_action_url,p_resource_type,p_resource_id,coalesce(p_payload,'{}'::jsonb),
      false,now(),'sent',auth.uid()
    )
    RETURNING id INTO v_notification_id;
  END IF;

  IF coalesce(v_push_enabled,true) IS TRUE THEN
    SELECT EXISTS(
      SELECT 1 FROM public.device_tokens d
      WHERE d.user_id=p_user_id AND d.provider='expo' AND d.is_active
    ) INTO v_has_expo_token;

    IF v_has_expo_token THEN
      INSERT INTO public.notifications(
        user_id,organization_id,channel,category,title,body,action_url,
        resource_type,resource_id,payload,is_marketing,delivery_status,created_by
      )
      VALUES(
        p_user_id,p_organization_id,'push','operational',left(p_title,180),left(p_body,2000),
        p_action_url,p_resource_type,p_resource_id,coalesce(p_payload,'{}'::jsonb),
        false,'pending',auth.uid()
      );
    END IF;
  END IF;

  RETURN v_notification_id;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_user(uuid,uuid,text,text,text,uuid,text,jsonb) FROM PUBLIC,anon,authenticated;

-- Claim a batch once using row locks; only service_role can call this RPC.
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

  UPDATE public.notifications n
  SET delivery_status='skipped',
      delivery_error='No active Expo push token is registered for this recipient.'
  WHERE n.channel='push' AND n.delivery_status='pending'
    AND NOT EXISTS(
      SELECT 1 FROM public.device_tokens d
      WHERE d.user_id=n.user_id AND d.provider='expo' AND d.is_active
    );

  RETURN QUERY
  WITH candidates AS (
    SELECT n.id
    FROM public.notifications n
    WHERE n.channel='push' AND n.delivery_status='pending'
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
  v_notification_status text;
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
    SET delivery_status='sent',sent_at=now(),provider_message_id=left(p_ticket_id,200),
        delivery_error=NULL
    WHERE id=p_notification_id AND channel='push';
  ELSE
    UPDATE public.notifications
    SET delivery_status=CASE WHEN delivery_status='sent' THEN 'sent' ELSE 'failed' END,
        delivery_error=left(coalesce(p_error_message,p_error_code,'Push delivery failed'),1000)
    WHERE id=p_notification_id AND channel='push';
  END IF;

  RETURN v_attempt_id IS NOT NULL;
END;
$function$;
REVOKE ALL ON FUNCTION public.record_push_notification_ticket(uuid,uuid,integer,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.record_push_notification_ticket(uuid,uuid,integer,text,text,text,text) TO service_role;

-- Claim receipts only after Expo's recommended 15-minute processing window.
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
      AND a.sent_at<=now()-interval '15 minutes'
    ORDER BY a.sent_at
    FOR UPDATE SKIP LOCKED
    LIMIT greatest(1,least(coalesce(p_limit,100),100))
  ),
  claimed AS (
    UPDATE app_private.notification_delivery_attempts a
    SET receipt_checked_at=now()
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
  v_status text;
  v_remaining integer;
  v_failed integer;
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
      receipt_checked_at=coalesce(receipt_checked_at,now()),
      updated_at=now()
  WHERE id=p_attempt_id
  RETURNING notification_id,device_token_id INTO v_notification_id,v_device_token_id;

  IF v_notification_id IS NULL THEN RETURN false; END IF;

  IF p_error_code='DeviceNotRegistered' THEN
    UPDATE public.device_tokens SET is_active=false,updated_at=now()
    WHERE id=v_device_token_id;
  END IF;

  SELECT count(*) FILTER (WHERE status='accepted'),
         count(*) FILTER (WHERE status IN ('failed','device_not_registered')),
         count(*) FILTER (WHERE status='delivered')
  INTO v_remaining,v_failed,v_status
  FROM app_private.notification_delivery_attempts
  WHERE notification_id=v_notification_id;

  IF v_remaining=0 AND v_failed=0 THEN
    UPDATE public.notifications SET delivery_status='delivered',delivery_error=NULL
    WHERE id=v_notification_id;
  ELSIF v_remaining=0 AND v_failed>0 AND v_status=0 THEN
    UPDATE public.notifications SET delivery_status='failed'
    WHERE id=v_notification_id AND delivery_status<>'delivered';
  END IF;

  RETURN true;
END;
$function$;
REVOKE ALL ON FUNCTION public.record_push_notification_receipt(uuid,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.record_push_notification_receipt(uuid,text,text,text) TO service_role;
