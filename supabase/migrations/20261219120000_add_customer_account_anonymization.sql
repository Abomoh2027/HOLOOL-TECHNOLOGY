-- Customer account anonymization (used by the process-account-deletion Edge Function).
--
-- Policy: when a customer asks for account deletion and staff approve it, the login is disabled and
-- personal data is erased, while orders, invoices, quotes and tickets are kept (without identity)
-- for accounting. The auth.users row is intentionally NOT deleted: orders and support_tickets
-- reference it with ON DELETE RESTRICT, and other tables cascade.
--
-- The function is SECURITY DEFINER and executable only by service_role (the Edge Function).
-- It is idempotent and runs in a single transaction.

CREATE OR REPLACE FUNCTION public.anonymize_customer_account(p_user_id uuid, p_actor uuid DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_placeholder constant text := 'عميل محذوف';
  v_counts jsonb := '{}'::jsonb;
  v_rows integer;
BEGIN
  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'user id is required' USING ERRCODE = '22023';
  END IF;

  IF p_user_id = p_actor THEN
    RAISE EXCEPTION 'cannot anonymize the acting account' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = p_user_id) THEN
    RAISE EXCEPTION 'user not found' USING ERRCODE = 'P0002';
  END IF;

  -- Never anonymize staff or anyone holding an active role.
  IF EXISTS (SELECT 1 FROM public.staff_members s WHERE s.user_id = p_user_id)
     OR EXISTS (SELECT 1 FROM public.user_role_assignments r WHERE r.user_id = p_user_id AND r.is_active) THEN
    RAISE EXCEPTION 'staff accounts cannot be anonymized' USING ERRCODE = '42501';
  END IF;

  UPDATE public.profiles
     SET display_name = v_placeholder, phone = NULL, avatar_path = NULL, updated_at = now()
   WHERE id = p_user_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  v_counts := v_counts || jsonb_build_object('profiles', v_rows);

  DELETE FROM public.device_tokens WHERE user_id = p_user_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  v_counts := v_counts || jsonb_build_object('device_tokens', v_rows);

  DELETE FROM public.notifications WHERE user_id = p_user_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  v_counts := v_counts || jsonb_build_object('notifications', v_rows);

  UPDATE public.user_notification_preferences
     SET in_app_enabled = false, push_enabled = false, email_enabled = false,
         whatsapp_enabled = false, sms_enabled = false, marketing_email_opt_in = false,
         marketing_push_opt_in = false, marketing_whatsapp_opt_in = false, updated_at = now()
   WHERE user_id = p_user_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  v_counts := v_counts || jsonb_build_object('notification_preferences', v_rows);

  UPDATE public.customer_contacts
     SET full_name = v_placeholder, job_title = NULL, email = NULL, phone = NULL,
         whatsapp = NULL, notes = NULL, preferred_contact_method = 'phone', updated_at = now()
   WHERE user_id = p_user_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  v_counts := v_counts || jsonb_build_object('customer_contacts', v_rows);

  -- quote_requests_preferred_contact_present requires the chosen channel to have a value,
  -- so the preferred channel is reset to 'phone' with a placeholder.
  UPDATE public.quote_requests
     SET requester_name = v_placeholder, organization_name = NULL, email = NULL,
         phone = 'محذوف', whatsapp = NULL, preferred_contact_method = 'phone', updated_at = now()
   WHERE customer_user_id = p_user_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  v_counts := v_counts || jsonb_build_object('quote_requests', v_rows);

  INSERT INTO public.audit_logs (actor_user_id, entity_type, entity_id, action, changed_fields, source)
  VALUES (p_actor, 'customer_account', p_user_id, 'UPDATE',
          ARRAY['anonymized'], 'account_anonymization');

  RETURN v_counts;
END;
$function$;

REVOKE ALL ON FUNCTION public.anonymize_customer_account(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.anonymize_customer_account(uuid, uuid) TO service_role;
