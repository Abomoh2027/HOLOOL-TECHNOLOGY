-- One consistent, RLS-respecting read model for the bilingual active service catalog.
CREATE OR REPLACE VIEW public.v_service_categories
WITH (security_invoker = true)
AS
SELECT
  c.id,
  c.parent_id,
  c.slug,
  c.sort_order,
  c.is_active,
  c.icon,
  COALESCE(ar.name, ''::text) AS name_ar,
  COALESCE(en.name, ''::text) AS name_en,
  ar.description AS description_ar,
  en.description AS description_en,
  c.created_at,
  c.updated_at
FROM public.service_categories AS c
LEFT JOIN public.service_category_translations AS ar
  ON ar.category_id = c.id AND ar.locale = 'ar'
LEFT JOIN public.service_category_translations AS en
  ON en.category_id = c.id AND en.locale = 'en'
WHERE c.is_active = true;

REVOKE ALL ON public.v_service_categories FROM PUBLIC;
GRANT SELECT ON public.v_service_categories TO anon, authenticated, service_role;

COMMENT ON VIEW public.v_service_categories IS
  'Bilingual active service-category read model. Uses security_invoker so base-table grants and RLS remain enforced.';

-- A single, permission-gated admin read model containing the full message body.
CREATE OR REPLACE VIEW public.contact_messages_api
WITH (security_invoker = true)
AS
SELECT
  id,
  reference_code,
  sender_name,
  email,
  phone,
  subject,
  message,
  preferred_contact_method,
  status,
  assigned_to,
  source,
  created_at,
  updated_at
FROM public.contact_messages;

REVOKE ALL ON public.contact_messages_api FROM PUBLIC, anon;
GRANT SELECT ON public.contact_messages_api TO authenticated, service_role;

COMMENT ON VIEW public.contact_messages_api IS
  'CRM inbox read model. Includes message text while relying on contact_messages RLS for permission checks.';
