DROP POLICY IF EXISTS sla_policies_manage ON public.sla_policies;
CREATE POLICY sla_policies_insert_manage ON public.sla_policies
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('support.manage'));
CREATE POLICY sla_policies_update_manage ON public.sla_policies
FOR UPDATE TO authenticated
USING (app_private.has_permission('support.manage'))
WITH CHECK (app_private.has_permission('support.manage'));
CREATE POLICY sla_policies_delete_manage ON public.sla_policies
FOR DELETE TO authenticated USING (app_private.has_permission('support.manage'));

DROP POLICY IF EXISTS maintenance_assets_manage_staff ON public.maintenance_assets;
CREATE POLICY maintenance_assets_insert_staff ON public.maintenance_assets
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('support.contracts.manage'));
CREATE POLICY maintenance_assets_update_staff ON public.maintenance_assets
FOR UPDATE TO authenticated
USING (app_private.has_permission('support.contracts.manage'))
WITH CHECK (app_private.has_permission('support.contracts.manage'));
CREATE POLICY maintenance_assets_delete_staff ON public.maintenance_assets
FOR DELETE TO authenticated USING (app_private.has_permission('support.contracts.manage'));

DROP POLICY IF EXISTS maintenance_visits_manage_staff ON public.maintenance_visits;
CREATE POLICY maintenance_visits_insert_staff ON public.maintenance_visits
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('support.contracts.manage'));
CREATE POLICY maintenance_visits_update_staff ON public.maintenance_visits
FOR UPDATE TO authenticated
USING (app_private.has_permission('support.contracts.manage'))
WITH CHECK (app_private.has_permission('support.contracts.manage'));
CREATE POLICY maintenance_visits_delete_staff ON public.maintenance_visits
FOR DELETE TO authenticated USING (app_private.has_permission('support.contracts.manage'));

DROP POLICY IF EXISTS maintenance_reports_manage_staff ON public.maintenance_reports;
CREATE POLICY maintenance_reports_insert_staff ON public.maintenance_reports
FOR INSERT TO authenticated WITH CHECK (app_private.has_permission('support.contracts.manage'));
CREATE POLICY maintenance_reports_update_staff ON public.maintenance_reports
FOR UPDATE TO authenticated
USING (app_private.has_permission('support.contracts.manage'))
WITH CHECK (app_private.has_permission('support.contracts.manage'));
CREATE POLICY maintenance_reports_delete_staff ON public.maintenance_reports
FOR DELETE TO authenticated USING (app_private.has_permission('support.contracts.manage'));

CREATE INDEX IF NOT EXISTS idx_maintenance_contracts_created_by ON public.maintenance_contracts(created_by);
CREATE INDEX IF NOT EXISTS idx_maintenance_contracts_currency_code ON public.maintenance_contracts(currency_code);
CREATE INDEX IF NOT EXISTS idx_maintenance_reports_performed_by ON public.maintenance_reports(performed_by);
CREATE INDEX IF NOT EXISTS idx_maintenance_visits_asset_id ON public.maintenance_visits(asset_id);
CREATE INDEX IF NOT EXISTS idx_maintenance_visits_created_by ON public.maintenance_visits(created_by);
CREATE INDEX IF NOT EXISTS idx_quote_status_changed_by ON public.quote_status_history(changed_by);
CREATE INDEX IF NOT EXISTS idx_sla_policies_created_by ON public.sla_policies(created_by);
CREATE INDEX IF NOT EXISTS idx_support_tickets_created_by ON public.support_tickets(created_by);
CREATE INDEX IF NOT EXISTS idx_support_tickets_sla_policy_id ON public.support_tickets(sla_policy_id);
CREATE INDEX IF NOT EXISTS idx_ticket_attachments_uploaded_by ON public.ticket_attachments(uploaded_by);
CREATE INDEX IF NOT EXISTS idx_ticket_messages_sender_user_id ON public.ticket_messages(sender_user_id);
CREATE INDEX IF NOT EXISTS idx_ticket_ratings_customer_user_id ON public.ticket_ratings(customer_user_id);
CREATE INDEX IF NOT EXISTS idx_ticket_status_history_changed_by ON public.ticket_status_history(changed_by);
