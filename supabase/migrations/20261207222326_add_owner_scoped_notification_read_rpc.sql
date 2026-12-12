CREATE OR REPLACE FUNCTION public.mark_my_notifications_read(p_notification_id uuid DEFAULT NULL)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_updated integer := 0;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication is required' USING ERRCODE = '28000';
  END IF;

  IF p_notification_id IS NULL THEN
    UPDATE public.notifications AS n
       SET read_at = COALESCE(n.read_at, pg_catalog.now())
     WHERE n.user_id = v_user_id
       AND n.read_at IS NULL;
  ELSE
    UPDATE public.notifications AS n
       SET read_at = COALESCE(n.read_at, pg_catalog.now())
     WHERE n.id = p_notification_id
       AND n.user_id = v_user_id;
  END IF;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated;
END;
$function$;

REVOKE ALL ON FUNCTION public.mark_my_notifications_read(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_my_notifications_read(uuid) TO authenticated;

COMMENT ON FUNCTION public.mark_my_notifications_read(uuid)
IS 'Marks only the authenticated user''s own notification(s) as read; intended for mobile and web clients.';
