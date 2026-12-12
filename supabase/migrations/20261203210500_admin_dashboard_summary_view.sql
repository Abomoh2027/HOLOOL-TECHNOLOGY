create or replace view public.admin_dashboard_summary
with (security_invoker = true)
as
 SELECT now() AS generated_at,
        CASE
            WHEN app_private.has_permission('users.read'::text) THEN ( SELECT count(*) AS count
               FROM profiles)
            ELSE NULL::bigint
        END AS users_with_profiles,
        CASE
            WHEN app_private.has_permission('crm.organizations.read'::text) THEN ( SELECT count(*) AS count
               FROM customer_organizations
              WHERE customer_organizations.archived_at IS NULL)
            ELSE NULL::bigint
        END AS active_customer_organizations,
        CASE
            WHEN app_private.has_permission('sales.quotes.read'::text) THEN ( SELECT count(*) AS count
               FROM quote_requests)
            ELSE NULL::bigint
        END AS quote_requests_total,
        CASE
            WHEN app_private.has_permission('sales.quotes.read'::text) THEN ( SELECT count(*) AS count
               FROM quote_requests
              WHERE quote_requests.status = 'new'::text)
            ELSE NULL::bigint
        END AS quote_requests_new,
        CASE
            WHEN app_private.has_permission('sales.quotes.read'::text) THEN COALESCE(( SELECT jsonb_object_agg(s.status, s.total) AS jsonb_object_agg
               FROM ( SELECT quote_requests.status,
                        count(*) AS total
                       FROM quote_requests
                      GROUP BY quote_requests.status) s), '{}'::jsonb)
            ELSE NULL::jsonb
        END AS quote_requests_by_status,
        CASE
            WHEN app_private.has_permission('sales.quotes.read'::text) THEN ( SELECT count(*) AS count
               FROM quotes)
            ELSE NULL::bigint
        END AS quotes_total,
        CASE
            WHEN app_private.has_permission('sales.quotes.read'::text) THEN COALESCE(( SELECT jsonb_object_agg(s.status, s.total) AS jsonb_object_agg
               FROM ( SELECT quotes.status,
                        count(*) AS total
                       FROM quotes
                      GROUP BY quotes.status) s), '{}'::jsonb)
            ELSE NULL::jsonb
        END AS quotes_by_status,
        CASE
            WHEN app_private.has_permission('projects.read'::text) THEN ( SELECT count(*) AS count
               FROM projects
              WHERE projects.archived_at IS NULL)
            ELSE NULL::bigint
        END AS projects_total,
        CASE
            WHEN app_private.has_permission('projects.read'::text) THEN ( SELECT count(*) AS count
               FROM projects
              WHERE projects.archived_at IS NULL AND (projects.status <> ALL (ARRAY['completed'::text, 'cancelled'::text])))
            ELSE NULL::bigint
        END AS projects_active,
        CASE
            WHEN app_private.has_permission('projects.read'::text) THEN COALESCE(( SELECT jsonb_object_agg(s.status, s.total) AS jsonb_object_agg
               FROM ( SELECT projects.status,
                        count(*) AS total
                       FROM projects
                      WHERE projects.archived_at IS NULL
                      GROUP BY projects.status) s), '{}'::jsonb)
            ELSE NULL::jsonb
        END AS projects_by_status,
        CASE
            WHEN app_private.has_permission('support.read'::text) THEN ( SELECT count(*) AS count
               FROM support_tickets
              WHERE support_tickets.archived_at IS NULL)
            ELSE NULL::bigint
        END AS support_tickets_total,
        CASE
            WHEN app_private.has_permission('support.read'::text) THEN ( SELECT count(*) AS count
               FROM support_tickets
              WHERE support_tickets.archived_at IS NULL AND (support_tickets.status <> ALL (ARRAY['resolved'::text, 'closed'::text])))
            ELSE NULL::bigint
        END AS support_tickets_open,
        CASE
            WHEN app_private.has_permission('support.read'::text) THEN COALESCE(( SELECT jsonb_object_agg(s.status, s.total) AS jsonb_object_agg
               FROM ( SELECT support_tickets.status,
                        count(*) AS total
                       FROM support_tickets
                      WHERE support_tickets.archived_at IS NULL
                      GROUP BY support_tickets.status) s), '{}'::jsonb)
            ELSE NULL::jsonb
        END AS support_tickets_by_status,
        CASE
            WHEN app_private.has_permission('finance.read'::text) THEN ( SELECT count(*) AS count
               FROM invoices
              WHERE invoices.archived_at IS NULL)
            ELSE NULL::bigint
        END AS invoices_total,
        CASE
            WHEN app_private.has_permission('finance.read'::text) THEN COALESCE(( SELECT jsonb_object_agg(s.currency_code, s.balance_total) AS jsonb_object_agg
               FROM ( SELECT invoices.currency_code,
                        sum(invoices.balance_due) AS balance_total
                       FROM invoices
                      WHERE invoices.archived_at IS NULL AND invoices.balance_due > 0::numeric
                      GROUP BY invoices.currency_code) s), '{}'::jsonb)
            ELSE NULL::jsonb
        END AS invoice_balances_by_currency,
        CASE
            WHEN app_private.has_permission('finance.read'::text) THEN COALESCE(( SELECT jsonb_object_agg(s.status, s.total) AS jsonb_object_agg
               FROM ( SELECT invoices.status,
                        count(*) AS total
                       FROM invoices
                      WHERE invoices.archived_at IS NULL
                      GROUP BY invoices.status) s), '{}'::jsonb)
            ELSE NULL::jsonb
        END AS invoices_by_status,
        CASE
            WHEN app_private.has_permission('finance.read'::text) THEN ( SELECT count(*) AS count
               FROM payments)
            ELSE NULL::bigint
        END AS payments_total,
        CASE
            WHEN app_private.has_permission('finance.read'::text) THEN COALESCE(( SELECT jsonb_object_agg(s.status, s.total) AS jsonb_object_agg
               FROM ( SELECT payments.status,
                        count(*) AS total
                       FROM payments
                      GROUP BY payments.status) s), '{}'::jsonb)
            ELSE NULL::jsonb
        END AS payments_by_status,
        CASE
            WHEN app_private.has_permission('finance.read'::text) THEN ( SELECT count(*) AS count
               FROM expenses)
            ELSE NULL::bigint
        END AS expenses_total,
        CASE
            WHEN app_private.has_permission('finance.read'::text) THEN COALESCE(( SELECT jsonb_object_agg(s.status, s.total) AS jsonb_object_agg
               FROM ( SELECT expenses.status,
                        count(*) AS total
                       FROM expenses
                      GROUP BY expenses.status) s), '{}'::jsonb)
            ELSE NULL::jsonb
        END AS expenses_by_status,
        CASE
            WHEN app_private.has_permission('finance.read'::text) THEN COALESCE(( SELECT jsonb_object_agg(s.currency_code, s.amount_total) AS jsonb_object_agg
               FROM ( SELECT expenses.currency_code,
                        sum(expenses.amount) AS amount_total
                       FROM expenses
                      GROUP BY expenses.currency_code) s), '{}'::jsonb)
            ELSE NULL::jsonb
        END AS expenses_by_currency,
        CASE
            WHEN app_private.has_permission('crm.contacts.read'::text) THEN ( SELECT count(*) AS count
               FROM contact_messages)
            ELSE NULL::bigint
        END AS contact_messages_total,
        CASE
            WHEN app_private.has_permission('crm.contacts.read'::text) THEN ( SELECT count(*) AS count
               FROM contact_messages
              WHERE contact_messages.status = 'new'::text)
            ELSE NULL::bigint
        END AS contact_messages_new,
        CASE
            WHEN app_private.has_permission('content.manage'::text) THEN ( SELECT count(*) AS count
               FROM articles)
            ELSE NULL::bigint
        END AS articles_total,
        CASE
            WHEN app_private.has_permission('content.manage'::text) THEN ( SELECT count(*) AS count
               FROM articles
              WHERE articles.status = 'published'::text)
            ELSE NULL::bigint
        END AS articles_published,
        CASE
            WHEN app_private.has_permission('content.manage'::text) THEN ( SELECT count(*) AS count
               FROM cms_pages)
            ELSE NULL::bigint
        END AS cms_pages_total,
        CASE
            WHEN app_private.has_permission('content.manage'::text) THEN ( SELECT count(*) AS count
               FROM cms_pages
              WHERE cms_pages.status = 'published'::text)
            ELSE NULL::bigint
        END AS cms_pages_published,
        CASE
            WHEN app_private.has_permission('messaging.read'::text) THEN ( SELECT count(*) AS count
               FROM communication_contacts)
            ELSE NULL::bigint
        END AS messaging_contacts_total,
        CASE
            WHEN app_private.has_permission('messaging.read'::text) THEN ( SELECT count(*) AS count
               FROM communication_contacts
              WHERE communication_contacts.whatsapp_opt_in AND communication_contacts.opted_out_at IS NULL)
            ELSE NULL::bigint
        END AS messaging_contacts_opted_in,
        CASE
            WHEN app_private.has_permission('messaging.read'::text) THEN ( SELECT count(*) AS count
               FROM communication_channels
              WHERE communication_channels.is_active)
            ELSE NULL::bigint
        END AS messaging_channels_active,
        CASE
            WHEN app_private.has_permission('messaging.read'::text) THEN ( SELECT count(*) AS count
               FROM communication_campaigns)
            ELSE NULL::bigint
        END AS messaging_campaigns_total,
        CASE
            WHEN app_private.has_permission('messaging.read'::text) THEN COALESCE(( SELECT jsonb_object_agg(s.status, s.total) AS jsonb_object_agg
               FROM ( SELECT communication_campaigns.status,
                        count(*) AS total
                       FROM communication_campaigns
                      GROUP BY communication_campaigns.status) s), '{}'::jsonb)
            ELSE NULL::jsonb
        END AS messaging_campaigns_by_status,
        CASE
            WHEN app_private.has_permission('messaging.read'::text) THEN ( SELECT count(*) AS count
               FROM communication_messages)
            ELSE NULL::bigint
        END AS messaging_messages_total,
        CASE
            WHEN app_private.has_permission('messaging.read'::text) THEN COALESCE(( SELECT jsonb_object_agg(s.status, s.total) AS jsonb_object_agg
               FROM ( SELECT communication_messages.status,
                        count(*) AS total
                       FROM communication_messages
                      GROUP BY communication_messages.status) s), '{}'::jsonb)
            ELSE NULL::jsonb
        END AS messaging_messages_by_status
  WHERE app_private.has_permission('dashboard.view'::text) IS TRUE;;

comment on view public.admin_dashboard_summary is
'Permission-aware, RLS-respecting KPI summary for authenticated dashboard users. Includes sales, operations, finance, support, content and messaging.';

revoke all on public.admin_dashboard_summary from public, anon;
grant select on public.admin_dashboard_summary to authenticated;
