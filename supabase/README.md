# Supabase backend source

Source snapshot exported from the active Supabase project `uuazlovjwocemtbdmfzb` on 2026-12-13.

## Edge Functions

The `functions/` directory contains the currently deployed entrypoint source for all 11 active Edge Functions.

| Function | Deployed version | Gateway JWT |
|---|---:|---|
| `create-support-ticket` | 2 | Required |
| `holool-whatsapp-contact` | 3 | Required |
| `holool-whatsapp-inbound` | 3 | Disabled; handler must validate |
| `holool-whatsapp-send` | 5 | Required |
| `ai-knowledge-indexer` | 3 | Disabled; handler must validate |
| `dispatch-push-notifications` | 2 | Required |
| `submit-contact-message` | 5 | Disabled; handler must validate |
| `submit-quote-request` | 5 | Disabled; handler must validate |
| `holool-whatsapp-status` | 2 | Disabled; handler must validate |
| `check-push-notification-receipts` | 2 | Required |
| `ai-assistant-chat` | 4 | Required |
| `process-account-deletion` | new | Required (staff with `users.manage`) |

For functions with `verify_jwt = false`, the gateway does not validate user JWTs. Their handlers must validate the applicable webhook signature, worker secret, or public-form controls themselves. Review those protections before changing deployment settings.

## Secrets and deployment

No function secrets or key values are stored in this repository. Function source reads credentials from Supabase environment variables (such as `SUPABASE_SECRET_KEYS`, `TWILIO_AUTH_TOKEN`, or worker-secret variables). Configure these values separately in the Supabase project's Edge Function secrets before deployment.

This source snapshot is not a secrets backup. Never add `.env` files, service-role keys, Twilio auth tokens, provider API keys, or database passwords to Git.

## Database migrations

The source repository now contains all 70 SQL migration files under `migrations/`, exported from the live project's `supabase_migrations.schema_migrations.statements` records and named by their original version and migration name. The [MIGRATION_HISTORY.md](./MIGRATION_HISTORY.md) file is a reference index.

These files represent the migration chain reported by the live project as applied. Review them before using them against a different project. Do not replay them on this already-migrated production database. The exported chain includes schema objects, access policies, functions, triggers, grants, extensions, and seed statements as recorded in each migration.


## Project identity

- Supabase project ref: `uuazlovjwocemtbdmfzb`
- PostgreSQL major version: 17
- Edge Function source snapshot only; deployed secrets and database data are not included.

## Customer account deletion (anonymization)

Customers request deletion from the mobile app (it sends a contact message titled «طلب حذف الحساب» with the account id). Staff then run, after verifying identity:

```bash
curl -X POST "$SUPABASE_URL/functions/v1/process-account-deletion" \
  -H "Authorization: Bearer $STAFF_ACCESS_TOKEN" -H "apikey: $PUBLISHABLE_KEY" \
  -H "Content-Type: application/json" \
  -d '{"user_id":"<customer uuid>","confirm":true}'
```

- Requires the `users.manage` permission; refuses staff accounts and the caller's own account.
- Erases profile data, device tokens, notifications, contact details and quote-request identity, resets notification preferences, then disables the login (random password, permanent ban, placeholder email).
- Orders, invoices, quotes and tickets are kept without identity for accounting. The `auth.users` row is intentionally kept because `orders` and `support_tickets` reference it with `ON DELETE RESTRICT`.
- Not covered automatically: free text a customer typed into descriptions or messages, and `contact_messages` (no user link). Review those manually if the customer asks.
- Irreversible. Run it first on a Supabase branch/test project.
