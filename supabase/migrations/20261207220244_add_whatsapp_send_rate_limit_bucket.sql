CREATE OR REPLACE FUNCTION public.check_public_form_rate_limit(
  p_form_key text,
  p_bucket_hash text,
  p_limit integer DEFAULT 8,
  p_window_seconds integer DEFAULT 900
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_count integer;
BEGIN
  IF coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role'
     AND current_user <> 'postgres' THEN
    RAISE EXCEPTION 'Service role required' USING ERRCODE='42501';
  END IF;

  IF p_form_key NOT IN ('contact','quote','ai','whatsapp')
     OR p_bucket_hash !~ '^[a-f0-9]{64}$'
     OR p_limit NOT BETWEEN 1 AND 100
     OR p_window_seconds NOT BETWEEN 60 AND 86400 THEN
    RAISE EXCEPTION 'Invalid rate limit parameters' USING ERRCODE='22023';
  END IF;

  INSERT INTO app_private.public_form_rate_limits(
    form_key,bucket_hash,request_count,window_started_at,updated_at
  )
  VALUES(p_form_key,p_bucket_hash,1,now(),now())
  ON CONFLICT(form_key,bucket_hash) DO UPDATE
  SET request_count = CASE
        WHEN app_private.public_form_rate_limits.window_started_at <= now()-make_interval(secs=>p_window_seconds)
          THEN 1
        ELSE app_private.public_form_rate_limits.request_count+1
      END,
      window_started_at = CASE
        WHEN app_private.public_form_rate_limits.window_started_at <= now()-make_interval(secs=>p_window_seconds)
          THEN now()
        ELSE app_private.public_form_rate_limits.window_started_at
      END,
      updated_at = now()
  WHERE app_private.public_form_rate_limits.window_started_at <= now()-make_interval(secs=>p_window_seconds)
     OR app_private.public_form_rate_limits.request_count < p_limit
  RETURNING request_count INTO v_count;

  RETURN v_count IS NOT NULL;
END;
$function$;

REVOKE ALL ON FUNCTION public.check_public_form_rate_limit(text,text,integer,integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.check_public_form_rate_limit(text,text,integer,integer) FROM anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_public_form_rate_limit(text,text,integer,integer) TO service_role;
