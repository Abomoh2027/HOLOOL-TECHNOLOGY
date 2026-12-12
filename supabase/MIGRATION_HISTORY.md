# Applied migration history

Project: `uuazlovjwocemtbdmfzb`

This index mirrors the 70 applied migration entries reported by the live Supabase project. Each entry has a corresponding SQL file in `supabase/migrations/` named `<version>_<name>.sql`.

The SQL files were exported from the migration statement records retained in the project's `supabase_migrations.schema_migrations` table. Preserve their lexical order by version when recreating a fresh database. Review the SQL and configure secrets separately before running migrations against any other project.

| `20261203195130` | `restrict_rls_auto_enable_execution` |
| `20261203195324` | `holool_foundation_identity_catalog_sales` |
| `20261203195433` | `tighten_policies_and_index_foreign_keys` |
| `20261203195507` | `secure_quote_reference_trigger` |
| `20261203200422` | `storage_buckets_and_private_file_access` |
| `20261203200435` | `correct_storage_policy_scope` |
| `20261203200635` | `cms_sectors_portfolio_articles_contact` |
| `20261203200654` | `seed_sectors_page_shells_and_article_categories` |
| `20261203200726` | `cms_foreign_key_indexes_and_contact_audit` |
| `20261203200934` | `quotation_versions_customer_responses` |
| `20261203201049` | `project_management_tasks_and_progress` |
| `20261203201122` | `project_file_metadata_access` |
| `20261203201200` | `protect_internal_quote_notes_and_task_updates` |
| `20261203201242` | `index_sales_and_project_foreign_keys` |
| `20261203201356` | `index_quote_status_history_actor` |
| `20261203201437` | `support_tickets_sla_and_maintenance` |
| `20261203201513` | `ticket_file_privacy_and_support_indexes` |
| `20261203201559` | `split_maintenance_rls_policies_and_support_fk_indexes` |
| `20261203201806` | `invoices_payments_receipts_and_expenses` |
| `20261203201905` | `finance_policy_separation_and_integrity` |
| `20261203201954` | `invoice_from_accepted_quote_and_proof_validation` |
| `20261203204415` | `add_profile_address` |
| `20261203205346` | `global_messaging_permissions_and_rls` |
| `20261203210500` | `admin_dashboard_summary_view` |
| `20261203212459` | `protect_super_admin_role_assignments` |
| `20261203221129` | `complete_catalog_crm_notifications_foundation` |
| `20261203221237` | `refine_catalog_rls_and_foreign_key_indexes` |
| `20261203222212` | `transactional_orders_contracts_subscriptions` |
| `20261203222246` | `harden_order_permissions_and_subscription_numbers` |
| `20261203222327` | `fix_order_invoice_generated_balance` |
| `20261203222346` | `fix_order_invoice_item_generated_amounts` |
| `20261203222448` | `schedule_expired_order_inventory_release` |
| `20261203222531` | `restrict_commerce_access_and_finish_foreign_key_indexes` |
| `20261203222554` | `finalize_private_coupon_ledger_and_subscription_indexes` |
| `20261203222741` | `refine_checkout_stock_and_line_order` |
| `20261203222835` | `notification_center_events_and_read_receipts` |
| `20261203223007` | `staff_customer_contacts_market_intelligence_integrations` |
| `20261203223035` | `refine_staff_market_rls_and_foreign_key_indexes` |
| `20261203223203` | `expo_push_delivery_queue_and_receipt_tracking` |
| `20261203223225` | `harden_expo_push_receipt_tracking` |
| `20261203223329` | `add_push_delivery_retries_and_stale_claim_recovery` |
| `20261203223442` | `index_notification_delivery_device_fk` |
| `20261203223522` | `create_draft_invoice_after_quote_acceptance` |
| `20261203224033` | `protect_internal_notes_and_rate_limit_public_forms` |
| `20261203224134` | `remove_table_level_reads_for_internal_note_tables` |
| `20261203224159` | `index_internal_note_authors` |
| `20261203224237` | `add_secure_push_device_registration` |
| `20261203224254` | `fix_expo_token_validation_pattern` |
| `20261203224349` | `use_invoker_security_for_push_device_rpcs` |
| `20261204181322` | `create_holool_whatsapp_communication_hub` |
| `20261204210411` | `remove_redundant_messaging_select_policies` |
| `20261207214719` | `index_foreign_keys_and_harden_public_lead_forms` |
| `20261207214812` | `revoke_anonymous_public_schema_mutations` |
| `20261207214922` | `move_citext_extension_to_extensions_schema` |
| `20261207215522` | `enable_ai_fts_rate_limits_and_source_sync` |
| `20261207215541` | `fix_ai_fts_sync_generated_search_vector` |
| `20261207215757` | `add_secure_ai_embedding_worker_rpcs` |
| `20261207215852` | `fix_ai_embedding_completion_source_status` |
| `20261207220045` | `secure_ai_knowledge_worker_secret_and_http_extension` |
| `20261207220139` | `install_pg_net_in_extensions_schema` |
| `20261207220244` | `add_whatsapp_send_rate_limit_bucket` |
| `20261207222326` | `add_owner_scoped_notification_read_rpc` |
| `20261207222634` | `add_mobile_order_customer_details_rpc` |
| `20261207222804` | `harden_mobile_rpcs_and_add_public_coupon_lookups` |
| `20261207222826` | `preserve_signup_phone_in_profile` |
| `20261207222835` | `fix_signup_profile_coalesce_expression` |
| `20261207223243` | `restrict_private_coupon_helpers_to_public_wrappers` |
| `20261207223431` | `require_auth_for_coupon_lookup_and_remove_public_definer_offer_rpcs` |
| `20261208130750` | `deduplicate_active_service_categories_and_enforce_contact_channels` |
| `20261208130951` | `add_rls_safe_catalog_and_contact_read_models` |
