-- Keep privileged/public helper routines on a deterministic search path.
alter function public.intake_bucket() set search_path = pg_catalog, public, pg_temp;
alter function public.intake_reference(text) set search_path = pg_catalog, public, pg_temp;
alter function public.intake_allow(text, integer) set search_path = pg_catalog, public, pg_temp;
alter function public.submit_contact_message(jsonb) set search_path = pg_catalog, public, pg_temp;
alter function public.submit_quote_request(jsonb) set search_path = pg_catalog, public, pg_temp;
alter function public.pipeline_drain_stale_outbox(interval, integer) set search_path = pg_catalog, public, pg_temp;
alter function public.pipeline_pause_outbox(text, boolean) set search_path = pg_catalog, public, pg_temp;

-- Remove exact duplicate indexes that have no constraint dependency.
-- Retain constraint-backed unique indexes and indexes with observed scans.
drop index if exists public.ix_analytics_events_occurred;
drop index if exists public.ix_articles_status_pub;
drop index if exists public.ix_contact_messages_status_created;
drop index if exists public.ux_contact_messages_reference;
drop index if exists public.ix_faqs_status_sort;
drop index if exists public.ix_orders_user_created;
drop index if exists public.ix_payments_invoice_status;
drop index if exists public.ix_quote_requests_status_created;
drop index if exists public.ux_quote_requests_reference;
drop index if exists public.ix_tickets_requester_created;
