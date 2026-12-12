CREATE OR REPLACE FUNCTION public.register_push_device(
  p_token text,
  p_platform text DEFAULT 'android',
  p_device_label text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_existing_user_id uuid;
  v_device public.device_tokens%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required' USING ERRCODE='28000';
  END IF;
  IF p_token IS NULL OR length(p_token)>512
     OR p_token !~ '^(Expo|Exponent)PushToken\[[A-Za-z0-9_-]{8,200}\]$' THEN
    RAISE EXCEPTION 'Invalid Expo push token' USING ERRCODE='22023';
  END IF;
  IF p_platform IS NULL OR p_platform NOT IN ('android','ios','web') THEN
    RAISE EXCEPTION 'Unsupported device platform' USING ERRCODE='22023';
  END IF;

  SELECT user_id INTO v_existing_user_id
  FROM public.device_tokens
  WHERE token=p_token
  FOR UPDATE;

  IF v_existing_user_id IS NOT NULL AND v_existing_user_id<>v_user_id THEN
    RAISE EXCEPTION 'This push token is already registered to a different account' USING ERRCODE='42501';
  END IF;

  INSERT INTO public.device_tokens(
    user_id,platform,provider,token,device_label,is_active,last_seen_at
  )
  VALUES(
    v_user_id,p_platform,'expo',p_token,left(p_device_label,120),true,now()
  )
  ON CONFLICT(token) DO UPDATE
    SET platform=EXCLUDED.platform,
        device_label=EXCLUDED.device_label,
        is_active=true,
        last_seen_at=now(),
        updated_at=now()
    WHERE public.device_tokens.user_id=v_user_id
  RETURNING * INTO v_device;

  IF v_device.id IS NULL THEN
    RAISE EXCEPTION 'Could not register this push token' USING ERRCODE='42501';
  END IF;

  RETURN jsonb_build_object(
    'id',v_device.id,
    'platform',v_device.platform,
    'provider',v_device.provider,
    'is_active',v_device.is_active,
    'last_seen_at',v_device.last_seen_at
  );
END;
$function$;
