REVOKE SELECT ON public.quote_requests FROM PUBLIC,anon,authenticated;
GRANT SELECT (
  id,reference_code,customer_user_id,organization_id,requester_name,organization_name,
  sector,phone,whatsapp,email,country_code,city,service_id,description,estimated_budget,
  budget_currency,expected_timeline,preferred_contact_method,dynamic_answers,source,
  status,priority,assigned_to,created_at,updated_at
) ON public.quote_requests TO authenticated;

REVOKE SELECT ON public.contact_messages FROM PUBLIC,anon;
REVOKE SELECT ON public.quote_versions FROM PUBLIC,anon;
