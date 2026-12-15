-- Require tenant scope on NOC checks and their resulting events.
-- The composite foreign keys already bind these rows to their CMDB item and
-- monitoring check; NOT NULL prevents MATCH SIMPLE from skipping that check.

alter table public.monitoring_checks
  alter column organization_id set not null;

alter table public.monitoring_events
  alter column organization_id set not null;

comment on column public.monitoring_checks.organization_id is
  'Required tenant scope; must match the linked CMDB configuration item organization.';

comment on column public.monitoring_events.organization_id is
  'Required tenant scope inherited from the linked monitoring check and CMDB item.';
