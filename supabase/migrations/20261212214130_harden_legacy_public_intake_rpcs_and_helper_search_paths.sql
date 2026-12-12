-- Tighten the legacy public intake RPC surface and pin helper search paths.
--
-- The current website submits forms through the submit-contact-message and
-- submit-quote-request Edge Functions. Those functions validate the request,
-- apply server-side rate limiting, and write through a server-side service_role
-- client. They do not call these legacy database RPCs directly.
--
-- Keep service_role and postgres access for trusted backend maintenance, but
-- prevent direct execution by anonymous and authenticated API clients.

REVOKE EXECUTE ON FUNCTION public.submit_contact_message(jsonb)
  FROM PUBLIC, anon, authenticated;

REVOKE EXECUTE ON FUNCTION public.submit_quote_request(jsonb)
  FROM PUBLIC, anon, authenticated;

-- These helpers use only PostgreSQL built-ins and/or schema-qualified objects.
-- An empty search_path prevents caller-controlled object shadowing.
ALTER FUNCTION public.intake_bucket()
  SET search_path = '';

ALTER FUNCTION public.intake_reference(text)
  SET search_path = '';

ALTER FUNCTION public.tg_set_updated_at()
  SET search_path = '';
