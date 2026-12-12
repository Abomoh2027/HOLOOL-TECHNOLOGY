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

For functions with `verify_jwt = false`, the gateway does not validate user JWTs. Their handlers must validate the applicable webhook signature, worker secret, or public-form controls themselves. Review those protections before changing deployment settings.

## Secrets and deployment

No function secrets or key values are stored in this repository. Function source reads credentials from Supabase environment variables (such as `SUPABASE_SECRET_KEYS`, `TWILIO_AUTH_TOKEN`, or worker-secret variables). Configure these values separately in the Supabase project's Edge Function secrets before deployment.

This source snapshot is not a secrets backup. Never add `.env` files, service-role keys, Twilio auth tokens, provider API keys, or database passwords to Git.

## Database migrations

The live project reports 70 applied migration entries. Their version identifiers and names are indexed in [MIGRATION_HISTORY.md](./MIGRATION_HISTORY.md).

The migration-list API returns identifiers and names, not the original SQL bodies. This repository does **not** yet contain a reproducible SQL migration chain or full database schema dump. Do not use this source snapshot alone to recreate a new database. Export and review the actual SQL migrations and schema (including RLS policies, functions, triggers, grants, extensions, and storage policies) before attempting a fresh-project restore.

## Project identity

- Supabase project ref: `uuazlovjwocemtbdmfzb`
- PostgreSQL major version: 17
- Edge Function source snapshot only; deployed secrets and database data are not included.
